`timescale 1ns / 1ps
`include "cnn_constants.vh"

// CNN 顶层：负责层间状态调度、片上 RAM 读写编排、ROM 权重读取，
// 并串接「对齐 -> 乘法 -> MAC -> 池化」数据通路。
module hsc_cnn_top (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        start,
    input  wire        img_write_en,
    input  wire [9:0]  img_write_addr,
    input  wire [7:0]  img_write_data,
    output reg         all_done,
    output reg  [3:0]  prediction
);
    // 顶层推理调度：
    // CONV1 -> CONV2 -> FC1 -> FC2 -> RESULT
    reg [2:0] state;

    // 共享数据通路与控制信号
    wire [7:0]  ram_img_rdata, ram_a_rdata, ram_b_rdata, fc_ram_rdata;
    wire [15:0] conv_ram_raddr, fc_ram_raddr;
    wire        conv_ram_re, fc_ram_re;
    reg [11:0]  ram_a_waddr;
    reg [10:0]  ram_b_waddr;
    reg [7:0]   fc_ram_waddr;
    wire        conv_mac_en, fc_mac_en, conv_last, fc_last, conv_done, fc_done;
    wire [15:0] conv_rom_addr, fc_rom_addr, current_rom_addr;
    reg         start_conv_layer, start_fc_layer;
    wire [255:0]  w_bus, conv_f_bus, fc_f_bus;
    wire [511:0] mult_out;
    wire         mult_valid, engine_out_valid;
    wire [7:0]   engine_out, conv_ch, fc_neuron;
    wire signed [7:0] active_bias;
    wire [7:0]   pool1_out_data, pool2_out_data;
    wire         pool1_out_valid, pool2_out_valid;
    reg signed [7:0]  max_score;

    wire sel_fc = (state >= `CNN_S_FC1);
    wire [255:0] w_bus_reg, f_bus_reg;
    wire         calc_en_aligned, last_calc_aligned;
    // 将 engine_out_valid 与层状态做门控：
    // 1) 防止复用 MAC 链时误把非本层的 out_valid 反馈给对应控制器；
    // 2) 显式表达“valid 归属层”的语义，便于调试与波形阅读。
    wire          conv_engine_out_valid = engine_out_valid & ((state == `CNN_S_CONV1) || (state == `CNN_S_CONV2));
    wire          fc_engine_out_valid   = engine_out_valid & ((state == `CNN_S_FC1) || (state == `CNN_S_FC2));
    reg  [2:0]   prev_state;
    // 保留中间别名而不内联：这里是层切换边界的关键条件，
    // 用可读信号名能减少误改风险，也方便后续做断言/覆盖。
    wire          is_compute_state = (state == `CNN_S_CONV1) || (state == `CNN_S_CONV2) || (state == `CNN_S_FC1) || (state == `CNN_S_FC2);
    // 层切换时清空对齐流水，避免上一层残留的 valid/权重/特征进入下一层首拍。
    wire          align_clear_pipe = is_compute_state && (state != prev_state);
    reg           fc2_pending_valid;
    reg signed [7:0] fc2_pending_score;
    reg [7:0]    fc2_pending_id;
    reg [3:0]    fc2_emit_idx;
    // fc2_pending_* 用于暂存 FC2 单拍输出，保证 argmax 更新时序确定。

    function [4:0] mac_shift_for_state;
        input [2:0] st;
        begin
            // 各层量化缩放位数集中映射，避免在主状态机里分散硬编码。
            case (st)
                `CNN_S_CONV1: mac_shift_for_state = `CNN_MAC_SHIFT_CONV1;
                `CNN_S_CONV2: mac_shift_for_state = `CNN_MAC_SHIFT_CONV2;
                `CNN_S_FC1:   mac_shift_for_state = `CNN_MAC_SHIFT_FC1;
                `CNN_S_FC2:   mac_shift_for_state = `CNN_MAC_SHIFT_FC2;
                default:      mac_shift_for_state = `CNN_MAC_SHIFT_FC2;
            endcase
        end
    endfunction

    wire [4:0] mac_shift_bits = mac_shift_for_state(state);

    // 写使能须在使用前声明（Synth 8-6901）
    wire ram_a_we = (state == `CNN_S_CONV1) & pool1_out_valid;
    wire ram_b_we = (state == `CNN_S_CONV2) & pool2_out_valid;
    wire fc_ram_we = (state == `CNN_S_FC1) & engine_out_valid;

    // 写地址管理
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            ram_a_waddr <= 0;
            ram_b_waddr <= 0;
            fc_ram_waddr <= 0;
        end else if (state == `CNN_S_IDLE || start) begin
            ram_a_waddr <= 0;
            ram_b_waddr <= 0;
            fc_ram_waddr <= 0;
        end else begin
            if (ram_a_we) ram_a_waddr <= ram_a_waddr + 1;
            if (ram_b_we) ram_b_waddr <= ram_b_waddr + 1;
            if (fc_ram_we) fc_ram_waddr <= fc_ram_waddr + 1;
        end
    end

    // 存储器
    Simple_DualPort_RAM #(.DEPTH(`CNN_RAM_IMG_DEPTH), .ADDR_W(10))
        RAM_IMAGE (.clk(clk), .we(img_write_en), .waddr(img_write_addr), .wdata(img_write_data),
                   .re(state == `CNN_S_CONV1 ? conv_ram_re : 1'b0), .raddr(conv_ram_raddr[9:0]), .rdata(ram_img_rdata));

    Simple_DualPort_RAM #(.DEPTH(`CNN_RAM_A_DEPTH), .ADDR_W(12))
        RAM_A (.clk(clk), .we(ram_a_we), .waddr(ram_a_waddr), .wdata(pool1_out_data),
               .re(state == `CNN_S_CONV2 ? conv_ram_re : 1'b0), .raddr(conv_ram_raddr[11:0]), .rdata(ram_a_rdata));

    Simple_DualPort_RAM #(.DEPTH(`CNN_RAM_B_DEPTH), .ADDR_W(11))
        RAM_B (.clk(clk), .we(ram_b_we), .waddr(ram_b_waddr), .wdata(pool2_out_data),
               .re(state == `CNN_S_FC1 ? fc_ram_re : 1'b0), .raddr(fc_ram_raddr[10:0]), .rdata(ram_b_rdata));

    Simple_DualPort_RAM #(.DEPTH(`CNN_RAM_FC1_DEPTH), .ADDR_W(8))
        RAM_FC1 (.clk(clk), .we(fc_ram_we), .waddr(fc_ram_waddr), .wdata(engine_out),
                 .re(state == `CNN_S_FC2 ? fc_ram_re : 1'b0), .raddr(fc_ram_raddr[7:0]), .rdata(fc_ram_rdata));

    Conv_Engine_Ctrl u_conv_ctrl (
        .clk(clk), .rst_n(rst_n), .start_conv(start_conv_layer), .layer_idx(state),
        .weight_base_addr(state == `CNN_S_CONV1 ? `CNN_WROM_C1_BASE : `CNN_WROM_C2_BASE),
        .ram_data_in(state == `CNN_S_CONV1 ? ram_img_rdata : ram_a_rdata),
        .current_ch(conv_ch), .rom_addr(conv_rom_addr), .ram_addr(conv_ram_raddr), .ram_re(conv_ram_re),
        .f_bus_out(conv_f_bus), .mac_calc_en(conv_mac_en), .mac_data_valid(mult_valid), .mac_last_calc(conv_last),
        .mac_out_valid(conv_engine_out_valid),
        .layer_done(conv_done)
    );

    FC_Engine_Ctrl u_fc_ctrl (
        .clk(clk), .rst_n(rst_n), .start_fc(start_fc_layer), .layer_idx(state),
        .weight_base_addr(state == `CNN_S_FC1 ? `CNN_WROM_FC1_BASE : `CNN_WROM_FC2_BASE),
        .ram_data_in(state == `CNN_S_FC1 ? ram_b_rdata : fc_ram_rdata),
        .current_neuron(fc_neuron), .rom_addr(fc_rom_addr), .ram_addr(fc_ram_raddr), .ram_re(fc_ram_re),
        .f_bus_out(fc_f_bus), .mac_calc_en(fc_mac_en), .mac_data_valid(mult_valid), .mac_last_calc(fc_last),
        .mac_out_valid(fc_engine_out_valid),
        .fc_done(fc_done)
    );

    Bias_LUT u_bias_lut (.state(state), .conv_ch(conv_ch), .fc_neuron(fc_neuron), .bias_out(active_bias));

    Weight_Feature_Align u_align (
        .clk(clk), .rst_n(rst_n), .weights_from_rom(w_bus), .conv_features(conv_f_bus), .fc_features(fc_f_bus),
        .conv_mac_en(conv_mac_en), .fc_mac_en(fc_mac_en), .conv_last(conv_last), .fc_last(fc_last),
        .sel_fc(sel_fc), .clear_pipe(align_clear_pipe), .weights_reg(w_bus_reg), .features_reg(f_bus_reg),
        .calc_en_aligned(calc_en_aligned), .last_calc_aligned(last_calc_aligned)
    );

    Parallel_Mult_32 u_mult_core (
        .clk(clk), .rst_n(rst_n), .calc_en(calc_en_aligned), .WEIGHTS_IN(w_bus_reg), .FEATURES_IN(f_bus_reg),
        .RESULTS_OUT(mult_out), .DATA_VALID(mult_valid)
    );

    MAC_RELU u_mac_unit (
        .clk(clk), .rst_n(rst_n), .mult_valid(mult_valid), .mult_results(mult_out), .last_calc(last_calc_aligned),
        .bias_in(active_bias),
        .shift_bits(mac_shift_bits),
        .relu_en(state != `CNN_S_FC2),
        .out_valid(engine_out_valid),
        .out_feature(engine_out)
    );

    assign current_rom_addr = sel_fc ? fc_rom_addr : conv_rom_addr;
    ROM_Weight_Reader u_weight_rom (
        .clk(clk),
        .addr_in(current_rom_addr[12:0]),
        .weights_out(w_bus)
    );

    // Pool 仅在对应卷积态工作；其余态保持复位，清掉 col_cnt/row_flag 等，避免层间残留导致
    // 首个 dout_valid 伴随 x 写进 RAM_A/RAM_B 并向下游感染。
    wire pool1_rst_n = rst_n & (state == `CNN_S_CONV1);
    wire pool2_rst_n = rst_n & (state == `CNN_S_CONV2);

    MaxPool_2x2 #(.IMG_W(28)) pool1 (
        .clk(clk), .rst_n(pool1_rst_n), .din_valid(state == `CNN_S_CONV1 & engine_out_valid),
        .din(engine_out), .dout_valid(pool1_out_valid), .dout(pool1_out_data)
    );
    MaxPool_2x2 #(.IMG_W(14)) pool2 (
        .clk(clk), .rst_n(pool2_rst_n), .din_valid(state == `CNN_S_CONV2 & engine_out_valid),
        .din(engine_out), .dout_valid(pool2_out_valid), .dout(pool2_out_data)
    );

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state <= `CNN_S_IDLE;
            prev_state <= `CNN_S_IDLE;
            all_done <= 0;
            prediction <= 0;
            max_score <= -8'sd128;
            start_conv_layer <= 0;
            start_fc_layer <= 0;
            fc2_pending_valid <= 1'b0;
            fc2_pending_score <= -8'sd128;
            fc2_pending_id <= 8'd0;
            fc2_emit_idx <= 4'd0;
        end else begin
            prev_state <= state;
            if (fc2_pending_valid) begin
                if (fc2_pending_id == 0 || fc2_pending_score > max_score) begin
                    max_score <= fc2_pending_score;
                    prediction <= fc2_pending_id[3:0];
                end
                fc2_pending_valid <= 1'b0;
            end
            case (state)
                `CNN_S_IDLE: begin
                    all_done <= 0;
                    max_score <= -8'sd128;
                    fc2_pending_valid <= 1'b0;
                    fc2_emit_idx <= 4'd0;
                    if (start) state <= `CNN_S_CONV1;
                end
                `CNN_S_CONV1: begin
                    start_conv_layer <= 1;
                    if (conv_done) begin
                        start_conv_layer <= 0;
                        state <= `CNN_S_CONV2;
                    end
                end
                `CNN_S_CONV2: begin
                    start_conv_layer <= 1;
                    if (conv_done) begin
                        start_conv_layer <= 0;
                        state <= `CNN_S_FC1;
                    end
                end
                `CNN_S_FC1: begin
                    start_fc_layer <= 1;
                    if (fc_done) begin
                        start_fc_layer <= 0;
                        fc2_emit_idx <= 4'd0;
                        state <= `CNN_S_FC2;
                    end
                end
                `CNN_S_FC2: begin
                    start_fc_layer <= 1;
                    if (engine_out_valid) begin
                        fc2_pending_valid <= 1'b1;
                        fc2_pending_score <= $signed(engine_out);
                        fc2_pending_id <= {4'd0, fc2_emit_idx};
                        fc2_emit_idx <= fc2_emit_idx + 1'b1;
                    end
                    if (fc_done && !fc2_pending_valid && !(engine_out_valid) && (fc2_emit_idx == 4'd10)) begin
                        // 10 个 logit 全部参与 argmax 后再退出 FC2。
                        start_fc_layer <= 0;
                        state <= `CNN_S_RESULT;
                    end
                end
                `CNN_S_RESULT: begin
                    all_done <= 1'b1;
                    state <= `CNN_S_IDLE;
                end
                default: state <= `CNN_S_IDLE;
            endcase
        end
    end
endmodule
