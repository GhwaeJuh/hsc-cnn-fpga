// 共享 CNN 架构常量（供 RTL/TB 引用；需与权重导出保持同步）
`ifndef CNN_CONSTANTS_VH
`define CNN_CONSTANTS_VH

// --- FSM 状态定义（需与 hsc_cnn_top 和 Bias_LUT 保持一致）---
`define CNN_S_IDLE    3'd0
`define CNN_S_CONV1   3'd1
`define CNN_S_CONV2   3'd2
`define CNN_S_FC1     3'd3
`define CNN_S_FC2     3'd4
`define CNN_S_RESULT  3'd5

// --- 权重 ROM 行基址（按 256-bit 行寻址）---
`define CNN_WROM_C1_BASE   16'd0
`define CNN_WROM_C2_BASE   16'd16
`define CNN_WROM_FC1_BASE  16'd176
`define CNN_WROM_FC2_BASE  16'd6448

// --- MAC 输出缩放（算术右移位数）---
`define CNN_MAC_SHIFT_CONV1 5'd10
`define CNN_MAC_SHIFT_CONV2 5'd9
`define CNN_MAC_SHIFT_FC1   5'd10
`define CNN_MAC_SHIFT_FC2   5'd11

// --- 片上 RAM 容量定义 ---
`define CNN_RAM_IMG_DEPTH  1024
`define CNN_RAM_A_DEPTH    4096
`define CNN_RAM_B_DEPTH    2048
`define CNN_RAM_FC1_DEPTH  256

// --- 中间结果转储大小（字节）---
`define CNN_DUMP_POOL1_BYTES 3136
`define CNN_DUMP_POOL2_BYTES 1568
`define CNN_DUMP_FC1_BYTES   128

`endif
