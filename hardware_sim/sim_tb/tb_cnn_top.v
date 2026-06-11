`timescale 1ns / 1ps
`include "cnn_constants.vh"

module tb_cnn_top();
    localparam integer EXP_ENGV_C1     = 16 * 28 * 28;
    localparam integer EXP_ENGV_C2     = 32 * 14 * 14;
    localparam integer EXP_ENGV_F1     = 128;
    localparam integer EXP_ENGV_F2     = 10;
    localparam integer EXP_FC1_WE      = 128;
    localparam integer EXP_FC2_LOGITS  = 10;

    // 信号定义
    reg         clk;
    reg         rst_n;
    reg         start;
    reg         img_write_en;
    reg [9:0]   img_write_addr;
    reg [7:0]   img_write_data;
    
    wire        all_done;
    wire [3:0]  prediction;

    // 实例化顶层 DUT
    hsc_cnn_top uut (
        .clk(clk),
        .rst_n(rst_n),
        .start(start),
        .img_write_en(img_write_en),
        .img_write_addr(img_write_addr),
        .img_write_data(img_write_data),
        .all_done(all_done),
        .prediction(prediction)
    );

    // 1) 生成 150MHz 时钟（周期约 6.666ns）
    initial clk = 0;
    always #3.333 clk = ~clk; 

    // 2) 图像缓存
    reg [7:0] test_image [0:783];
    integer i;
    
    integer f_report;
    integer engv_c1, engv_c2, engv_f1, engv_f2;
    integer x_eng_c1, x_eng_c2, x_eng_f1, x_eng_f2;
    integer x_pool1_writes, x_pool2_writes, fc1_we_count;
    integer fail_count;
    integer expected_pred;
    reg check_expected_pred;
    reg [3:0] fc2_logit_idx;

    function is_x8;
        input [7:0] v;
        begin
            is_x8 = (^v === 1'bx);
        end
    endfunction

    // 3) 主测试流程
    initial begin
        // 初始化信号
        rst_n = 0;
        start = 0;
        img_write_en = 0;
        img_write_addr = 0;
        img_write_data = 0;
        engv_c1 = 0; engv_c2 = 0; engv_f1 = 0; engv_f2 = 0;
        x_eng_c1 = 0; x_eng_c2 = 0; x_eng_f1 = 0; x_eng_f2 = 0;
        x_pool1_writes = 0; x_pool2_writes = 0; fc1_we_count = 0;
        fail_count = 0;
        expected_pred = -1;
        check_expected_pred = 1'b0;
        fc2_logit_idx = 0;
        f_report = $fopen("tb_key_report.txt", "w");
        if ($value$plusargs("EXPECTED_PRED=%d", expected_pred)) begin
            check_expected_pred = 1'b1;
        end

        // 读取 Python 导出的测试图像
        $readmemh("test_img.mem", test_image);

        // 释放复位
        #100;
        rst_n = 1;
        #100;

        // 模拟上位机将图像写入 RAM_IMAGE
        for (i = 0; i < 784; i = i + 1) begin
            @(posedge clk);
            #1; 
            img_write_en = 1;
            img_write_addr = i;
            img_write_data = test_image[i];
        end
        
        @(posedge clk);
        #1;
        img_write_en = 0;
        // 拉起 start，触发一次推理
        #50;
        @(posedge clk);
        #1;         // 延后 1ns，确保 start 脉冲稳定被 DUT 采样
        start = 1;
        
        @(posedge clk);
        #1;
        start = 0;
        // 等待推理完成
        wait (all_done == 1'b1);

        $display("[FINISH] Inference completed successfully!");
        $display("[RESULT] Predicted Digit: %0d", prediction);
        $fdisplay(f_report, "prediction=%0d", prediction);
        $fdisplay(
            f_report,
            "shifts: conv1=%0d conv2=%0d fc1=%0d fc2=%0d",
            `CNN_MAC_SHIFT_CONV1, `CNN_MAC_SHIFT_CONV2, `CNN_MAC_SHIFT_FC1, `CNN_MAC_SHIFT_FC2
        );
        $fdisplay(f_report, "engv_counts: conv1=%0d conv2=%0d fc1=%0d fc2=%0d", engv_c1, engv_c2, engv_f1, engv_f2);
        $fdisplay(f_report, "engine_x_counts: conv1=%0d conv2=%0d fc1=%0d fc2=%0d", x_eng_c1, x_eng_c2, x_eng_f1, x_eng_f2);
        $fdisplay(f_report, "pool_x_writes: pool1=%0d pool2=%0d", x_pool1_writes, x_pool2_writes);
        $fdisplay(f_report, "fc1_we_count=%0d", fc1_we_count);

        // 6) 单图功能自检：覆盖计数、X 传播与预测一致性
        if (engv_c1 !== EXP_ENGV_C1) begin
            fail_count = fail_count + 1;
            $display("[CHECK][FAIL] conv1 engine_out_valid count=%0d expected=%0d", engv_c1, EXP_ENGV_C1);
        end
        if (engv_c2 !== EXP_ENGV_C2) begin
            fail_count = fail_count + 1;
            $display("[CHECK][FAIL] conv2 engine_out_valid count=%0d expected=%0d", engv_c2, EXP_ENGV_C2);
        end
        if (engv_f1 !== EXP_ENGV_F1) begin
            fail_count = fail_count + 1;
            $display("[CHECK][FAIL] fc1 engine_out_valid count=%0d expected=%0d", engv_f1, EXP_ENGV_F1);
        end
        if (engv_f2 !== EXP_ENGV_F2) begin
            fail_count = fail_count + 1;
            $display("[CHECK][FAIL] fc2 engine_out_valid count=%0d expected=%0d", engv_f2, EXP_ENGV_F2);
        end
        if (fc1_we_count !== EXP_FC1_WE) begin
            fail_count = fail_count + 1;
            $display("[CHECK][FAIL] fc1_we_count=%0d expected=%0d", fc1_we_count, EXP_FC1_WE);
        end
        if (fc2_logit_idx !== EXP_FC2_LOGITS) begin
            fail_count = fail_count + 1;
            $display("[CHECK][FAIL] fc2_logit_idx=%0d expected=%0d", fc2_logit_idx, EXP_FC2_LOGITS);
        end
        if ((x_eng_c1 | x_eng_c2 | x_eng_f1 | x_eng_f2) != 0) begin
            fail_count = fail_count + 1;
            $display("[CHECK][FAIL] engine_out contains X: c1=%0d c2=%0d f1=%0d f2=%0d", x_eng_c1, x_eng_c2, x_eng_f1, x_eng_f2);
        end
        if ((x_pool1_writes | x_pool2_writes) != 0) begin
            fail_count = fail_count + 1;
            $display("[CHECK][FAIL] pool write contains X: pool1=%0d pool2=%0d", x_pool1_writes, x_pool2_writes);
        end
        if (check_expected_pred && (prediction !== expected_pred[3:0])) begin
            fail_count = fail_count + 1;
            $display("[CHECK][FAIL] prediction=%0d expected_pred=%0d", prediction, expected_pred);
        end

        $fdisplay(f_report, "check_fail_count=%0d", fail_count);
        if (check_expected_pred) $fdisplay(f_report, "expected_pred=%0d", expected_pred);
        if (fail_count == 0) begin
            $display("[CHECK][PASS] all single-image checks passed.");
            $fdisplay(f_report, "check_status=PASS");
        end else begin
            $display("[CHECK][FAIL] total failed checks = %0d", fail_count);
            $fdisplay(f_report, "check_status=FAIL");
        end
        $fclose(f_report);

        #200;
        if (fail_count != 0) $fatal(1, "[TB] single-image functional checks failed.");
        $finish;
    end

    // 4) 关键计数器：聚焦验证主链路行为
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            engv_c1 <= 0; engv_c2 <= 0; engv_f1 <= 0; engv_f2 <= 0;
            x_eng_c1 <= 0; x_eng_c2 <= 0; x_eng_f1 <= 0; x_eng_f2 <= 0;
            x_pool1_writes <= 0; x_pool2_writes <= 0; fc1_we_count <= 0;
            fc2_logit_idx <= 0;
        end else begin
            if (uut.state == `CNN_S_FC1 && uut.fc_done) fc2_logit_idx <= 0;
            if (uut.engine_out_valid) begin
                case (uut.state)
                    `CNN_S_CONV1: begin
                        engv_c1 <= engv_c1 + 1;
                        if (is_x8(uut.engine_out)) x_eng_c1 <= x_eng_c1 + 1;
                    end
                    `CNN_S_CONV2: begin
                        engv_c2 <= engv_c2 + 1;
                        if (is_x8(uut.engine_out)) x_eng_c2 <= x_eng_c2 + 1;
                    end
                    `CNN_S_FC1: begin
                        engv_f1 <= engv_f1 + 1;
                        if (is_x8(uut.engine_out)) x_eng_f1 <= x_eng_f1 + 1;
                    end
                    `CNN_S_FC2: begin
                        engv_f2 <= engv_f2 + 1;
                        if (is_x8(uut.engine_out)) x_eng_f2 <= x_eng_f2 + 1;
                        if (fc2_logit_idx < 10) begin
                            fc2_logit_idx <= fc2_logit_idx + 1'b1;
                        end
                    end
                    default: begin end
                endcase
            end
            if (uut.ram_a_we && is_x8(uut.pool1_out_data)) x_pool1_writes <= x_pool1_writes + 1;
            if (uut.ram_b_we && is_x8(uut.pool2_out_data)) x_pool2_writes <= x_pool2_writes + 1;
            if (uut.fc_ram_we) fc1_we_count <= fc1_we_count + 1;
        end
    end

    // 5) 超时看门狗
    // 适度放宽超时，避免长路径仿真被过早中断。
    initial begin
        #100_000_000;
        if (!all_done) begin
            $display("[FATAL ERROR] Simulation Timeout (100ms reached)!");
            $display("[DIAGNOSIS] Current Top State: %0d", uut.state);
            $fdisplay(f_report, "timeout=1 state=%0d", uut.state);
            $fdisplay(
                f_report,
                "shifts: conv1=%0d conv2=%0d fc1=%0d fc2=%0d",
                `CNN_MAC_SHIFT_CONV1, `CNN_MAC_SHIFT_CONV2, `CNN_MAC_SHIFT_FC1, `CNN_MAC_SHIFT_FC2
            );
            $fdisplay(f_report, "engv_counts: conv1=%0d conv2=%0d fc1=%0d fc2=%0d", engv_c1, engv_c2, engv_f1, engv_f2);
            $fdisplay(f_report, "engine_x_counts: conv1=%0d conv2=%0d fc1=%0d fc2=%0d", x_eng_c1, x_eng_c2, x_eng_f1, x_eng_f2);
            $fdisplay(f_report, "pool_x_writes: pool1=%0d pool2=%0d", x_pool1_writes, x_pool2_writes);
            $fdisplay(f_report, "fc1_we_count=%0d", fc1_we_count);
            $fclose(f_report);
            $finish;
        end
    end

endmodule
