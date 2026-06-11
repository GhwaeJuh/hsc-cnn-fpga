`timescale 1ns / 1ps

// PE（处理单元）：
// 对单路权重与随机特征比特做 16 拍累加，窗口末输出该路部分和。
module PE (
    input  wire              clk,
    input  wire              rst_n,
    input  wire              calc_en,
    input  wire [3:0]        cycle_cnt,
    input  wire              s_hi,
    input  wire              s_lo,
    input  wire              sign_f,
    input  wire signed [7:0] weight_in,
    output reg signed [15:0] pe_res_out
);
    wire signed [8:0] w_ext = {weight_in[7], weight_in};
    wire signed [8:0] op_w = sign_f ? -w_ext : w_ext;
    wire signed [15:0] term_hi = s_hi ? (op_w <<< 4) : 16'sd0;
    wire signed [15:0] term_lo = s_lo ? {{7{op_w[8]}}, op_w} : 16'sd0;
    wire signed [15:0] step = term_hi + term_lo;

    reg signed [15:0] acc;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            acc <= 16'sd0;
            pe_res_out <= 16'sd0;
        end else if (calc_en) begin
            if (cycle_cnt == 4'd0) begin
                acc <= step;
            end else begin
                acc <= acc + step;
            end

            if (cycle_cnt == 4'd15) begin
                pe_res_out <= acc + step;
            end
        end
    end
endmodule
