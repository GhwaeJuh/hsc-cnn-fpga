`timescale 1ns / 1ps
// 用于 Icarus/cocotb 仿真的行为级 ROM；端口与 blk_mem_gen_0 一致（13 位地址、256 位数据、1 拍读延迟）。
// 不要把该文件加入 Vivado 综合流程；Vivado 侧应使用 IP。本文件仅用于开源仿真替代 stub/sim_netlist。

module blk_mem_gen_0 (
    input  wire         clka,
    input  wire         ena,
    input  wire [12:0]  addra,
    output reg  [255:0] douta
);

    (* ram_style = "block" *) reg [255:0] mem[0:8191];

    initial begin
        $readmemh("weights_rom256.mem", mem);
    end

    always @(posedge clka) begin
        if (ena) douta <= mem[addra];
    end

endmodule
