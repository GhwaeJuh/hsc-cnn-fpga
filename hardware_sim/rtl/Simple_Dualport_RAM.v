`timescale 1ns / 1ps

// 简单双口 RAM：
// - 同一时钟域下独立读写端口
// - 读口为同步读（re 有效后一拍更新 rdata）
module Simple_DualPort_RAM #(
    parameter DEPTH = 4096,
    parameter ADDR_W = 12
)(
    input  wire              clk,
    input  wire              we,
    input  wire [ADDR_W-1:0] waddr,
    input  wire [7:0]        wdata,
    input  wire              re,
    input  wire [ADDR_W-1:0] raddr,
    output reg  [7:0]        rdata
);
    (* ram_style = "block" *) reg [7:0] memory [0:DEPTH-1];

    integer ri;
    initial begin
        rdata = 8'd0;
        for (ri = 0; ri < DEPTH; ri = ri + 1)
            memory[ri] = 8'd0;
    end

    always @(posedge clk) begin
        if (we) begin
            memory[waddr] <= wdata;
        end
        if (re) begin
            rdata <= memory[raddr];
        end
    end
endmodule