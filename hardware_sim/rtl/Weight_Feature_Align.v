`timescale 1ns / 1ps

// 对齐模块：把 ROM 权重、特征总线和控制脉冲统一到同一拍，
// 以匹配 Parallel_Mult_32 + MAC 的固定流水延迟（当前为 3 拍）。
module Weight_Feature_Align (
    input  wire         clk,
    input  wire         rst_n,
    input  wire [255:0] weights_from_rom,
    input  wire [255:0] conv_features,
    input  wire [255:0] fc_features,
    input  wire         conv_mac_en,
    input  wire         fc_mac_en,
    input  wire         conv_last,
    input  wire         fc_last,
    input  wire         sel_fc,
    input  wire         clear_pipe,
    output reg  [255:0] weights_reg,
    output reg  [255:0] features_reg,
    output wire         calc_en_aligned,
    output wire         last_calc_aligned
);
    reg [2:0] mac_en_delay;
    reg [2:0] last_calc_delay;

    // 在进入乘法器+MAC 前，对齐 ROM 与特征通路的固定延迟。
    assign calc_en_aligned   = mac_en_delay[2];
    assign last_calc_aligned = last_calc_delay[2];

    wire         mac_in   = sel_fc ? fc_mac_en   : conv_mac_en;
    wire         last_in  = sel_fc ? fc_last     : conv_last;
    wire [255:0] feat_in = sel_fc ? fc_features : conv_features;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n || clear_pipe) begin
            // 复位或切层时清空残留，避免跨层污染。
            weights_reg     <= 256'd0;
            features_reg    <= 256'd0;
            mac_en_delay    <= 3'd0;
            last_calc_delay <= 3'd0;
        end else begin
            weights_reg  <= weights_from_rom;
            features_reg <= feat_in;
            mac_en_delay    <= {mac_en_delay[1:0], mac_in};
            last_calc_delay <= {last_calc_delay[1:0], last_in};
        end
    end
endmodule
