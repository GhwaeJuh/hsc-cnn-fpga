`timescale 1ns / 1ps

// MAC 核心（多拍归约 + 偏置 + 缩放 + 激活）：
// 对 32 路乘法结果做树形归约，并跨分块累加得到单个输出点。
module MAC_RELU (
    input  wire              clk,
    input  wire              rst_n,
    input  wire              mult_valid,
    input  wire              last_calc,
    input  wire [511:0]      mult_results,
    input  wire signed [7:0] bias_in,
    input  wire [4:0]        shift_bits,
    input  wire              relu_en,
    output reg               out_valid,
    output reg  [7:0]        out_feature
);
    // 32 路部分和先做三级归约，
    // 再跨分块累加，直到 last_calc 到达。
    reg signed [16:0] s1 [0:15];
    reg signed [18:0] s2 [0:3];
    reg signed [21:0] s3;
    reg signed [31:0] acc_reg;

    reg v1, l1;
    reg v2, l2;
    reg v3, l3;
    reg signed [7:0] b1, b2, b3;
    reg [4:0] sh1, sh2, sh3;

    integer i;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            v1 <= 0;
            v2 <= 0;
            v3 <= 0;
            l1 <= 0;
            l2 <= 0;
            l3 <= 0;
            b1 <= 0;
            b2 <= 0;
            b3 <= 0;
            sh1 <= 0;
            sh2 <= 0;
            sh3 <= 0;
            s3 <= 0;
            for (i = 0; i < 16; i = i + 1) begin
                s1[i] <= 17'd0;
            end
            for (i = 0; i < 4; i = i + 1) begin
                s2[i] <= 19'd0;
            end
        end else begin
            v1 <= mult_valid;
            l1 <= last_calc;
            b1 <= bias_in;
            sh1 <= shift_bits;
            if (mult_valid) begin
                for (i = 0; i < 16; i = i + 1) begin
                    s1[i] <= $signed(mult_results[i * 32 +: 16])
                        + $signed(mult_results[i * 32 + 16 +: 16]);
                end
            end

            v2 <= v1;
            l2 <= l1;
            b2 <= b1;
            sh2 <= sh1;
            if (v1) begin
                for (i = 0; i < 4; i = i + 1) begin
                    s2[i] <= s1[i * 4] + s1[i * 4 + 1] + s1[i * 4 + 2] + s1[i * 4 + 3];
                end
            end

            v3 <= v2;
            l3 <= l2;
            b3 <= b2;
            sh3 <= sh2;
            if (v2) begin
                s3 <= s2[0] + s2[1] + s2[2] + s2[3];
            end
        end
    end

    wire signed [31:0] final_sum = acc_reg + s3 + b3;
    wire signed [31:0] scaled_sum = final_sum >>> sh3;
    wire signed [31:0] sat_signed =
        (scaled_sum > 127)  ? 127 :
        (scaled_sum < -128) ? -128 : scaled_sum;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            acc_reg <= 32'd0;
            out_valid <= 1'b0;
            out_feature <= 8'd0;
        end else begin
            out_valid <= 1'b0;
            if (v3) begin
                if (l3) begin
                    // 当前输出点的最后一块：输出结果并清空累加器。
                    out_feature <= relu_en
                        ? ((scaled_sum < 0) ? 8'd0 : (scaled_sum > 127 ? 8'd127 : scaled_sum[7:0]))
                        : sat_signed[7:0];
                    out_valid <= 1'b1;
                    acc_reg <= 32'd0;
                end else begin
                    acc_reg <= acc_reg + s3;
                end
            end
        end
    end
endmodule
