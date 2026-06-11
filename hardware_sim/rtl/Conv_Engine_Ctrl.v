`timescale 1ns / 1ps

// 卷积层调度控制器：
// 负责输入特征读取、3x3 窗口展开、32 路分块触发与输出像素遍历。
module Conv_Engine_Ctrl (
    input  wire         clk,
    input  wire         rst_n,
    input  wire         start_conv,
    input  wire [2:0]   layer_idx,
    input  wire [15:0]  weight_base_addr,
    input  wire [7:0]   ram_data_in,
    output reg  [7:0]   current_ch,
    output reg  [15:0]  rom_addr,
    output reg  [15:0]  ram_addr,
    output reg          ram_re,
    output reg  [255:0] f_bus_out,
    output reg          mac_calc_en,
    input  wire         mac_data_valid,
    input  wire         mac_out_valid,
    output reg          mac_last_calc,
    output reg          layer_done
);
    // 卷积控制器：
    // - 按输出像素逐点扫描
    // - 每次打包最多 32 个特征到 f_bus_out
    // - 分块触发 MAC，直到一个输出点完成

    localparam IDLE       = 0;
    localparam SETUP      = 1;
    localparam FETCH_ADDR = 2;
    localparam FETCH_WAIT = 3;
    localparam FETCH_NEXT = 4;
    localparam MAC_RUN    = 5;
    localparam WAIT_OUT   = 6;
    localparam NEXT_PIXEL = 7;

    reg [2:0] state;

    reg [7:0]  c_out_channels;
    reg [4:0]  in_width, out_width;
    reg [15:0] total_items;

    reg [4:0]  out_x, out_y;
    reg [7:0]  c_in;
    reg [1:0]  kx, ky;
    reg [15:0] item_cnt;
    reg [4:0]  buf_idx;
    reg [3:0]  batch_cnt;
    reg        fetch_from_ram;

    reg [7:0] f_buf [0:31];
    integer i;

    always @(*) begin
        for (i = 0; i < 32; i = i + 1) begin
            f_bus_out[i * 8 +: 8] = f_buf[i];
        end
    end

    wire signed [5:0] img_x = $signed({1'b0, out_x}) - 1 + $signed({4'b0, kx});
    wire signed [5:0] img_y = $signed({1'b0, out_y}) - 1 + $signed({4'b0, ky});
    wire is_pad = (img_x < 0) || (img_x >= in_width) || (img_y < 0) || (img_y >= in_width);

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state         <= IDLE;
            layer_done    <= 0;
            ram_re        <= 0;
            mac_calc_en   <= 0;
            mac_last_calc <= 0;

            current_ch <= 0;
            out_x      <= 0;
            out_y      <= 0;
            c_in       <= 0;
            kx         <= 0;
            ky         <= 0;
            item_cnt   <= 0;
            buf_idx    <= 0;
            batch_cnt  <= 0;
            fetch_from_ram <= 1'b0;

            rom_addr       <= 0;
            ram_addr       <= 0;
            c_out_channels <= 0;
            in_width       <= 0;
            out_width      <= 0;
            total_items    <= 0;

            for (i = 0; i < 32; i = i + 1) begin
                f_buf[i] <= 0;
            end
        end else begin
            case (state)
                IDLE: begin
                    layer_done <= 0;
                    if (start_conv) begin
                        state <= SETUP;
                    end
                end

                SETUP: begin
                    c_out_channels <= (layer_idx == 1) ? 16 : 32;
                    out_width      <= (layer_idx == 1) ? 28 : 14;
                    in_width       <= (layer_idx == 1) ? 28 : 14;
                    total_items    <= (layer_idx == 1) ? 9 : 144;

                    out_x      <= 0;
                    out_y      <= 0;
                    current_ch <= 0;
                    c_in       <= 0;
                    kx         <= 0;
                    ky         <= 0;
                    item_cnt   <= 0;
                    buf_idx    <= 0;
                    batch_cnt  <= 0;
                    fetch_from_ram <= 1'b0;
                    state <= FETCH_ADDR;
                end

                FETCH_ADDR: begin
                    if (is_pad) begin
                        f_buf[buf_idx] <= 8'd0;
                        fetch_from_ram <= 1'b0;
                        ram_re <= 0;
                        state <= FETCH_NEXT;
                    end else begin
                        ram_addr <= (layer_idx == 1)
                            ? (img_y * 28 + img_x)
                            : (c_in * 196 + img_y * 14 + img_x);
                        fetch_from_ram <= 1'b1;
                        ram_re <= 1;
                        state <= FETCH_WAIT;
                    end
                end

                FETCH_WAIT: begin
                    // RAM 为同步读，数据在 FETCH_NEXT 采样。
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

                    if (kx == 2) begin
                        kx <= 0;
                        if (ky == 2) begin
                            ky <= 0;
                            c_in <= c_in + 1;
                        end else begin
                            ky <= ky + 1;
                        end
                    end else begin
                        kx <= kx + 1;
                    end

                    if (buf_idx == 31 || item_cnt == total_items - 1) begin
                        // 到达分块边界或最后一段尾块。
                        mac_calc_en <= 1;
                        rom_addr <= weight_base_addr
                            + (current_ch * ((total_items + 31) / 32) + batch_cnt);
                        mac_last_calc <= (item_cnt == total_items - 1);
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
                    // 等待最终 MAC 流水输出后再推进到下一个像素。
                    mac_calc_en <= 0;
                    if (mac_out_valid) begin
                        state <= NEXT_PIXEL;
                    end
                end

                NEXT_PIXEL: begin
                    mac_last_calc <= 0;
                    item_cnt <= 0;
                    buf_idx <= 0;
                    batch_cnt <= 0;
                    fetch_from_ram <= 1'b0;
                    c_in <= 0;
                    kx <= 0;
                    ky <= 0;
                    for (i = 0; i < 32; i = i + 1) begin
                        f_buf[i] <= 0;
                    end

                    if (out_x == out_width - 1) begin
                        out_x <= 0;
                        if (out_y == out_width - 1) begin
                            out_y <= 0;
                            if (current_ch == c_out_channels - 1) begin
                                current_ch <= 0;
                                layer_done <= 1;
                                state <= IDLE;
                            end else begin
                                current_ch <= current_ch + 1;
                                state <= FETCH_ADDR;
                            end
                        end else begin
                            out_y <= out_y + 1;
                            state <= FETCH_ADDR;
                        end
                    end else begin
                        out_x <= out_x + 1;
                        state <= FETCH_ADDR;
                    end
                end
            endcase
        end
    end
endmodule
