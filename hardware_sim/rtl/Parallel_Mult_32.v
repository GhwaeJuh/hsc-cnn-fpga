`timescale 1ns / 1ps

// 32 路随机乘法阵列：
// 每路由 HSC 编码 + PE 累加组成，16 拍完成一次窗口计算并拉高 DATA_VALID。
module Parallel_Mult_32 #(
    parameter PE_COUNT = 32
)(
    input  wire         clk,
    input  wire         rst_n,
    input  wire         calc_en,
    input  wire [255:0] WEIGHTS_IN,
    input  wire [255:0] FEATURES_IN,
    output wire [511:0] RESULTS_OUT,
    output reg          DATA_VALID
);

    // 一段 calc_en 脉冲对应一个 16 拍随机累加窗口。
    reg [3:0] cycle_cnt;
    reg       done_window;

    // 窗口完成后忽略继续拉高的 calc_en，防止重复出数。
    wire calc_en_eff = calc_en && !done_window;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            cycle_cnt   <= 4'd0;
            DATA_VALID  <= 1'b0;
            done_window <= 1'b0;
        end else if (!calc_en) begin
            cycle_cnt   <= 4'd0;
            DATA_VALID  <= 1'b0;
            done_window <= 1'b0;
        end else if (calc_en_eff) begin
            cycle_cnt  <= cycle_cnt + 4'd1;
            // DATA_VALID 表示一个 16 拍 PE 窗口完成。
            DATA_VALID <= (cycle_cnt == 4'd15);
            if (cycle_cnt == 4'd15) begin
                done_window <= 1'b1;
            end
        end else begin
            DATA_VALID <= 1'b0;
        end
    end

    wire [3:0] random_val;
    lfsr_4bit u_rng (
        .clk(clk),
        .rst_n(rst_n),
        .en(calc_en_eff),
        .rng_out(random_val)
    );

    genvar i;
    generate
        for (i = 0; i < PE_COUNT; i = i + 1) begin : gen_pe_array
            wire s_hi, s_lo, sign_f;
            HSC_Encoder u_enc (
                .data_in(FEATURES_IN[i * 8 +: 8]),
                .rng_in(random_val),
                .s_hi(s_hi),
                .s_lo(s_lo),
                .sign_out(sign_f)
            );

            PE u_pe (
                .clk(clk),
                .rst_n(rst_n),
                .calc_en(calc_en_eff),
                .cycle_cnt(cycle_cnt),
                .s_hi(s_hi),
                .s_lo(s_lo),
                .sign_f(sign_f),
                .weight_in(WEIGHTS_IN[i * 8 +: 8]),
                .pe_res_out(RESULTS_OUT[i * 16 +: 16])
            );
        end
    endgenerate
endmodule
