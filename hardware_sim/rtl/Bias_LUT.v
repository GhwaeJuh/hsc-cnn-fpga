`timescale 1ns / 1ps
`include "cnn_constants.vh"

// 偏置查找表：
// - 卷积层按输出通道索引
// - 全连接层按神经元索引
// 参数由离线量化结果导出。
module Bias_LUT (
    input  wire [2:0] state,
    input  wire [7:0] conv_ch,
    input  wire [7:0] fc_neuron,
    output reg signed [7:0] bias_out
);

    always @(*) begin
        bias_out = 8'sd0;
        // 依据当前层选择对应偏置表，避免跨层索引混用。
        case (state)
            `CNN_S_CONV1: begin
                case (conv_ch)
                    8'd0:  bias_out = -8'sd27;
                    8'd1: bias_out = -8'sd65;
                    8'd2: bias_out = -8'sd3;
                    8'd3: bias_out = 8'sd35;
                    8'd4: bias_out = -8'sd42;
                    8'd5: bias_out = 8'sd96;
                    8'd6: bias_out = -8'sd34;
                    8'd7: bias_out = -8'sd42;
                    8'd8: bias_out = 8'sd65;
                    8'd9: bias_out = 8'sd30;
                    8'd10: bias_out = 8'sd37;
                    8'd11: bias_out = -8'sd25;
                    8'd12: bias_out = 8'sd29;
                    8'd13: bias_out = 8'sd22;
                    8'd14: bias_out = 8'sd127;
                    8'd15: bias_out = -8'sd32;

                    default: bias_out = 8'sd0;
                endcase
            end
            `CNN_S_CONV2: begin
                case (conv_ch)
                    8'd0:  bias_out = -8'sd127;
                    8'd1: bias_out = -8'sd76;
                    8'd2: bias_out = 8'sd6;
                    8'd3: bias_out = -8'sd23;
                    8'd4: bias_out = 8'sd19;
                    8'd5: bias_out = 8'sd72;
                    8'd6: bias_out = 8'sd32;
                    8'd7: bias_out = -8'sd21;
                    8'd8: bias_out = -8'sd84;
                    8'd9: bias_out = 8'sd10;
                    8'd10: bias_out = -8'sd4;
                    8'd11: bias_out = -8'sd105;
                    8'd12: bias_out = -8'sd33;
                    8'd13: bias_out = 8'sd14;
                    8'd14: bias_out = -8'sd61;
                    8'd15: bias_out = -8'sd55;
                    8'd16: bias_out = -8'sd37;
                    8'd17: bias_out = -8'sd52;
                    8'd18: bias_out = 8'sd22;
                    8'd19: bias_out = 8'sd68;
                    8'd20: bias_out = 8'sd75;
                    8'd21: bias_out = 8'sd39;
                    8'd22: bias_out = -8'sd60;
                    8'd23: bias_out = -8'sd40;
                    8'd24: bias_out = 8'sd56;
                    8'd25: bias_out = 8'sd22;
                    8'd26: bias_out = -8'sd20;
                    8'd27: bias_out = -8'sd76;
                    8'd28: bias_out = -8'sd119;
                    8'd29: bias_out = -8'sd113;
                    8'd30: bias_out = -8'sd65;
                    8'd31: bias_out = 8'sd59;

                    default: bias_out = 8'sd0;
                endcase
            end
            `CNN_S_FC1: begin
                case (fc_neuron)
                    8'd0: bias_out = -8'sd9;
                    8'd1: bias_out = -8'sd89;
                    8'd2: bias_out = 8'sd27;
                    8'd3: bias_out = -8'sd71;
                    8'd4: bias_out = 8'sd14;
                    8'd5: bias_out = 8'sd24;
                    8'd6: bias_out = -8'sd76;
                    8'd7: bias_out = -8'sd66;
                    8'd8: bias_out = -8'sd56;
                    8'd9: bias_out = 8'sd110;
                    8'd10: bias_out = 8'sd49;
                    8'd11: bias_out = -8'sd16;
                    8'd12: bias_out = 8'sd13;
                    8'd13: bias_out = -8'sd27;
                    8'd14: bias_out = -8'sd51;
                    8'd15: bias_out = 8'sd18;
                    8'd16: bias_out = 8'sd42;
                    8'd17: bias_out = 8'sd6;
                    8'd18: bias_out = -8'sd36;
                    8'd19: bias_out = -8'sd82;
                    8'd20: bias_out = -8'sd16;
                    8'd21: bias_out = -8'sd6;
                    8'd22: bias_out = -8'sd69;
                    8'd23: bias_out = -8'sd84;
                    8'd24: bias_out = -8'sd61;
                    8'd25: bias_out = 8'sd20;
                    8'd26: bias_out = -8'sd14;
                    8'd27: bias_out = -8'sd59;
                    8'd28: bias_out = 8'sd29;
                    8'd29: bias_out = 8'sd31;
                    8'd30: bias_out = 8'sd15;
                    8'd31: bias_out = -8'sd24;
                    8'd32: bias_out = 8'sd33;
                    8'd33: bias_out = -8'sd23;
                    8'd34: bias_out = -8'sd46;
                    8'd35: bias_out = 8'sd67;
                    8'd36: bias_out = -8'sd30;
                    8'd37: bias_out = -8'sd33;
                    8'd38: bias_out = 8'sd12;
                    8'd39: bias_out = -8'sd46;
                    8'd40: bias_out = 8'sd74;
                    8'd41: bias_out = 8'sd36;
                    8'd42: bias_out = 8'sd16;
                    8'd43: bias_out = -8'sd5;
                    8'd44: bias_out = 8'sd22;
                    8'd45: bias_out = 8'sd25;
                    8'd46: bias_out = -8'sd68;
                    8'd47: bias_out = 8'sd32;
                    8'd48: bias_out = 8'sd58;
                    8'd49: bias_out = 8'sd85;
                    8'd50: bias_out = 8'sd35;
                    8'd51: bias_out = 8'sd58;
                    8'd52: bias_out = -8'sd45;
                    8'd53: bias_out = -8'sd22;
                    8'd54: bias_out = 8'sd32;
                    8'd55: bias_out = 8'sd7;
                    8'd56: bias_out = 8'sd13;
                    8'd57: bias_out = -8'sd27;
                    8'd58: bias_out = -8'sd12;
                    8'd59: bias_out = 8'sd63;
                    8'd60: bias_out = 8'sd13;
                    8'd61: bias_out = -8'sd44;
                    8'd62: bias_out = -8'sd8;
                    8'd63: bias_out = 8'sd124;
                    8'd64: bias_out = -8'sd31;
                    8'd65: bias_out = -8'sd21;
                    8'd66: bias_out = 8'sd1;
                    8'd67: bias_out = -8'sd46;
                    8'd68: bias_out = 8'sd127;
                    8'd69: bias_out = 8'sd15;
                    8'd70: bias_out = 8'sd66;
                    8'd71: bias_out = 8'sd19;
                    8'd72: bias_out = -8'sd14;
                    8'd73: bias_out = 8'sd34;
                    8'd74: bias_out = -8'sd2;
                    8'd75: bias_out = -8'sd70;
                    8'd76: bias_out = -8'sd34;
                    8'd77: bias_out = -8'sd112;
                    8'd78: bias_out = -8'sd4;
                    8'd79: bias_out = -8'sd72;
                    8'd80: bias_out = -8'sd95;
                    8'd81: bias_out = -8'sd12;
                    8'd82: bias_out = -8'sd50;
                    8'd83: bias_out = -8'sd13;
                    8'd84: bias_out = -8'sd47;
                    8'd85: bias_out = -8'sd70;
                    8'd86: bias_out = -8'sd39;
                    8'd87: bias_out = 8'sd88;
                    8'd88: bias_out = 8'sd34;
                    8'd89: bias_out = 8'sd21;
                    8'd90: bias_out = -8'sd76;
                    8'd91: bias_out = -8'sd76;
                    8'd92: bias_out = -8'sd10;
                    8'd93: bias_out = -8'sd68;
                    8'd94: bias_out = -8'sd42;
                    8'd95: bias_out = 8'sd60;
                    8'd96: bias_out = 8'sd29;
                    8'd97: bias_out = 8'sd112;
                    8'd98: bias_out = 8'sd65;
                    8'd99: bias_out = 8'sd0;
                    8'd100: bias_out = 8'sd69;
                    8'd101: bias_out = -8'sd34;
                    8'd102: bias_out = 8'sd60;
                    8'd103: bias_out = 8'sd21;
                    8'd104: bias_out = -8'sd48;
                    8'd105: bias_out = -8'sd21;
                    8'd106: bias_out = 8'sd27;
                    8'd107: bias_out = -8'sd20;
                    8'd108: bias_out = 8'sd8;
                    8'd109: bias_out = 8'sd26;
                    8'd110: bias_out = 8'sd44;
                    8'd111: bias_out = 8'sd59;
                    8'd112: bias_out = -8'sd12;
                    8'd113: bias_out = 8'sd53;
                    8'd114: bias_out = -8'sd67;
                    8'd115: bias_out = 8'sd101;
                    8'd116: bias_out = 8'sd3;
                    8'd117: bias_out = 8'sd89;
                    8'd118: bias_out = 8'sd89;
                    8'd119: bias_out = -8'sd39;
                    8'd120: bias_out = -8'sd66;
                    8'd121: bias_out = -8'sd49;
                    8'd122: bias_out = -8'sd23;
                    8'd123: bias_out = 8'sd56;
                    8'd124: bias_out = -8'sd38;
                    8'd125: bias_out = -8'sd50;
                    8'd126: bias_out = -8'sd45;
                    8'd127: bias_out = 8'sd34;
                    default: bias_out = 8'sd0;
                endcase
            end
            `CNN_S_FC2: begin
                case (fc_neuron)
                    8'd0: bias_out = -8'sd127;
                    8'd1: bias_out = 8'sd14;
                    8'd2: bias_out = 8'sd14;
                    8'd3: bias_out = -8'sd59;
                    8'd4: bias_out = -8'sd29;
                    8'd5: bias_out = 8'sd103;
                    8'd6: bias_out = -8'sd114;
                    8'd7: bias_out = -8'sd9;
                    8'd8: bias_out = 8'sd119;
                    8'd9: bias_out = -8'sd37;

                    default: bias_out = 8'sd0;
                endcase
            end
            default: bias_out = 8'sd0;
        endcase
    end
endmodule