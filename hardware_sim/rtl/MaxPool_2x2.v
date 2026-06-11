`timescale 1ns / 1ps

// 2x2 最大池化（流式输入）：
// 逐像素输入，内部缓存上一行的 2 列最大值，输出降采样结果。
module MaxPool_2x2 #(parameter IMG_W = 28) (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       din_valid,
    input  wire [7:0] din,
    output reg        dout_valid,
    output reg [7:0]  dout
);
    // 行缓存仅承担数据暂存，不需要显式复位。
    (* ram_style = "distributed" *) reg [7:0] line_buf[0:(IMG_W / 2) - 1];
    integer li;
    initial begin
        for (li = 0; li < IMG_W / 2; li = li + 1)
            line_buf[li] = 8'd0;
    end
    reg [7:0] max_in_row;
    reg col_flag, row_flag;
    reg [15:0] col_cnt;
    wire [7:0] max_temp = (din > max_in_row) ? din : max_in_row;

    always @(posedge clk) begin
        if (din_valid && col_flag && !row_flag) begin
            line_buf[col_cnt[15:1]] <= max_temp;
        end
    end

    // 列/行相位控制与输出时序
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            col_flag <= 0;
            row_flag <= 0;
            col_cnt <= 0;
            dout_valid <= 0;
            dout <= 0;
            max_in_row <= 0;
        end else if (din_valid) begin
            col_flag <= ~col_flag;
            if (!col_flag) begin
                max_in_row <= din;
                dout_valid <= 0;
            end else begin
                if (!row_flag) begin
                    dout_valid <= 0;
                end else begin
                    dout <= (max_temp > line_buf[col_cnt[15:1]]) ? max_temp : line_buf[col_cnt[15:1]];
                    dout_valid <= 1'b1;
                end
            end
            if (col_cnt == IMG_W - 1) begin
                col_cnt <= 0;
                row_flag <= ~row_flag;
            end else begin
                col_cnt <= col_cnt + 1;
            end
        end else begin
            dout_valid <= 0;
        end
    end
endmodule