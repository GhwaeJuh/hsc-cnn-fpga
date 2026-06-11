`timescale 1ns / 1ps

// ROM 读取封装
module ROM_Weight_Reader (
    input  wire         clk,
    input  wire [12:0]  addr_in,
    output wire [255:0] weights_out
);
    // 仅封装 IP 端口，行为由 ROM IP 本身定义。
    blk_mem_gen_0 u_rom_ip (
        .clka(clk),
        .ena(1'b1),
        .addra(addr_in),
        .douta(weights_out)
    );

endmodule