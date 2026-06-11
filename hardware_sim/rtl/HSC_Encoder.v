module HSC_Encoder (
    input  wire [7:0] data_in,
    input  wire [3:0] rng_in,
    output wire       s_hi,
    output wire       s_lo,
    output wire       sign_out
);
    // 输入特征按无符号 8bit 处理：
    // 图像像素及 ReLU 后中间特征均为非负，因此 sign_out 固定为 0。
    assign sign_out = 1'b0;
    wire [7:0] abs_f = data_in;

    // 高 4 位和低 4 位并行与随机数比较，生成双通道随机比特。
    assign s_hi = abs_f[7:4] > rng_in;
    assign s_lo = abs_f[3:0] > rng_in;
endmodule