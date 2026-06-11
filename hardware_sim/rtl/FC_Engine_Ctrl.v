`timescale 1ns / 1ps

// 全连接层调度控制器：
// 负责向量线性读取、32 路分块计算以及神经元级输出推进。
module FC_Engine_Ctrl (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         start_fc,
    input  wire [2:0]   layer_idx,
    input  wire [15:0]  weight_base_addr,
    input  wire [7:0]   ram_data_in,
    output reg  [7:0]   current_neuron,
    output reg  [15:0]  rom_addr,
    output reg  [15:0]  ram_addr,
    output reg          ram_re,
    output reg  [255:0] f_bus_out,
    output reg          mac_calc_en,
    input  wire         mac_data_valid,
    input  wire         mac_out_valid,
    output reg          mac_last_calc,
    output reg          fc_done
);
    // 全连接控制器：
    // - 从 RAM 线性读取特征向量
    // - 按 32 路分块驱动共享乘法阵列
    // - 某神经元最后一块经 MAC 归约后视为完成

    localparam IDLE        = 0;
    localparam SETUP       = 1;
    localparam FETCH_ADDR  = 2;
    localparam FETCH_WAIT  = 3;
    localparam FETCH_NEXT  = 4;
    localparam MAC_RUN     = 5;
    localparam WAIT_OUT    = 6;
    localparam NEXT_NEURON = 7;

    reg [2:0] state;

    reg [7:0]  total_neurons;
    reg [15:0] total_inputs;

    reg [15:0] item_cnt;
    reg [4:0]  buf_idx;
    reg [5:0]  batch_cnt;
    reg        fetch_from_ram;

    reg [7:0] f_buf [0:31];
    integer i;

    always @(*) begin
        for (i = 0; i < 32; i = i + 1) begin
            f_bus_out[i * 8 +: 8] = f_buf[i];
        end
    end

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state         <= IDLE;
            fc_done       <= 0;
            ram_re        <= 0;
            mac_calc_en   <= 0;
            mac_last_calc <= 0;

            current_neuron <= 0;
            item_cnt <= 0;
            buf_idx <= 0;
            batch_cnt <= 0;
            fetch_from_ram <= 1'b0;

            rom_addr      <= 0;
            ram_addr      <= 0;
            total_neurons <= 0;
            total_inputs  <= 0;

            for (i = 0; i < 32; i = i + 1) begin
                f_buf[i] <= 0;
            end
        end else begin
            case (state)
                IDLE: begin
                    fc_done <= 0;
                    if (start_fc) begin
                        state <= SETUP;
                    end
                end

                SETUP: begin
                    total_neurons <= (layer_idx == 3) ? 128 : 10;
                    total_inputs  <= (layer_idx == 3) ? 1568 : 128;
                    current_neuron <= 0;
                    item_cnt <= 0;
                    buf_idx <= 0;
                    batch_cnt <= 0;
                    fetch_from_ram <= 1'b0;
                    state <= FETCH_ADDR;
                end

                FETCH_ADDR: begin
                    ram_addr <= item_cnt;
                    fetch_from_ram <= 1'b1;
                    ram_re <= 1;
                    state <= FETCH_WAIT;
                end

                FETCH_WAIT: begin
                    // RAM 同步读存在 1 拍延迟，下一拍再取数据。
                    ram_re <= 0;
                    state <= FETCH_NEXT;
                end

                FETCH_NEXT: begin
                    if (fetch_from_ram) begin
                        f_buf[buf_idx] <= ram_data_in;
                        fetch_from_ram <= 1'b0;
                    end
                    buf_idx <= buf_idx + 1;
                    item_cnt <= item_cnt + 1;
                    if (buf_idx == 31 || item_cnt == total_inputs - 1) begin
                        // 满块或尾块都触发一次 MAC。
                        mac_calc_en <= 1;
                        rom_addr <= weight_base_addr
                            + (current_neuron * ((total_inputs + 31) / 32) + batch_cnt);
                        mac_last_calc <= (item_cnt == total_inputs - 1);
                        state <= MAC_RUN;
                    end else begin
                        state <= FETCH_ADDR;
                    end
                end

                MAC_RUN: begin
                    if (mac_data_valid) begin
                        mac_calc_en <= 0;
                        if (mac_last_calc) begin
                            state <= WAIT_OUT;
                        end else begin
                            batch_cnt <= batch_cnt + 1;
                            buf_idx <= 0;
                            fetch_from_ram <= 1'b0;
                            for (i = 0; i < 32; i = i + 1) begin
                                f_buf[i] <= 0;
                            end
                            state <= FETCH_ADDR;
                        end
                    end else begin
                        mac_calc_en <= 1;
                    end
                end

                WAIT_OUT: begin
                    // 等最终 MAC 输出有效后再推进神经元索引。
                    mac_calc_en <= 0;
                    if (mac_out_valid) begin
                        state <= NEXT_NEURON;
                    end
                end

                NEXT_NEURON: begin
                    mac_last_calc <= 0;
                    item_cnt <= 0;
                    buf_idx <= 0;
                    batch_cnt <= 0;
                    fetch_from_ram <= 1'b0;
                    for (i = 0; i < 32; i = i + 1) begin
                        f_buf[i] <= 0;
                    end
                    if (current_neuron == total_neurons - 1) begin
                        current_neuron <= 0;
                        fc_done <= 1;
                        state <= IDLE;
                    end else begin
                        current_neuron <= current_neuron + 1;
                        state <= FETCH_ADDR;
                    end
                end
            endcase
        end
    end
endmodule
