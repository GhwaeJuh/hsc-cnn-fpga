module lfsr_4bit (
    input  wire       clk,
    input  wire       rst_n,
    input  wire       en,
    output wire [3:0] rng_out
);
    // 4-bit LFSR 随机源：
    // 在 en 有效时推进，用于随机乘法中的比较阈值。
    reg [3:0] lfsr_q;
    reg       is_zero;

    wire feedback = lfsr_q[3] ^ lfsr_q[0];

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            lfsr_q <= 4'd1;
            is_zero <= 1'b0;
        end else if (en) begin
            if (lfsr_q == 4'b1000 && !is_zero) begin
                lfsr_q <= 4'd0;
                is_zero <= 1'b1;
            end else begin
                lfsr_q <= {lfsr_q[2:0], feedback ^ is_zero};
                is_zero <= 1'b0;
            end
        end
    end

    assign rng_out = lfsr_q;
endmodule
