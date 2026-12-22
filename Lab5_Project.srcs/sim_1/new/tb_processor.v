`timescale 1ns / 1ps

module tb_processor();
    reg clk, rst;
    wire [31:0] tb_Result;
    integer pass = 0;
    integer fail = 0;

    processor processor_inst(
        .clk    (clk),
        .reset  (rst),
        .Result (tb_Result)
    );

    initial begin
        clk = 0;
        forever #10 clk = ~clk;
    end

    initial begin
        rst = 1;
        repeat (2) @(negedge clk);
        rst = 0;
    end

    task check_reg;
        input [4:0]  reg_num;
        input [31:0] expected;
        input [255:0] label;
        begin
            if (processor_inst.u_data_path.rf.registers[reg_num] === expected) begin
                $display("PASS  x%0d = 0x%08x  [%0s]", reg_num, expected, label);
                pass = pass + 1;
            end else begin
                $display("FAIL  x%0d = 0x%08x  expected 0x%08x  [%0s]",
                         reg_num, processor_inst.u_data_path.rf.registers[reg_num],
                         expected, label);
                fail = fail + 1;
            end
        end
    endtask

    initial begin
        @(negedge rst);
        repeat (120) @(posedge clk);

        $display("");
        $display("=====================================================");
        $display("  RV32IM pipeline - functional regression            ");
        $display("=====================================================");

        // --- RV32I: ALU and forwarding ---
        check_reg(1,  32'h00000006, "ADDI setup");
        check_reg(2,  32'h00000007, "ADDI setup");
        check_reg(3,  32'h0000000D, "ADD with EX/MEM forwarding");
        check_reg(4,  32'h00000007, "SUB with EX/MEM forwarding");
        check_reg(5,  32'h00000006, "AND");

        // --- RV32I: memory and load-use hazard ---
        check_reg(6,  32'h0000000D, "LW from mem[0]");
        check_reg(7,  32'h0000001A, "ADD after load-use stall");

        // --- RV32I: dependent ALU cascade ---
        check_reg(8,  32'h00000034, "ADD cascade");
        check_reg(9,  32'h00000068, "ADD cascade");
        check_reg(10, 32'h000000D0, "ADD cascade");
        check_reg(11, 32'h000001A0, "ADD cascade");
        check_reg(12, 32'h00000340, "ADD cascade");
        check_reg(13, 32'h00000680, "ADD cascade");
        check_reg(14, 32'h00000D00, "ADD cascade");
        check_reg(15, 32'h00001A00, "ADD cascade");

        // --- RV32I: control flow ---
        check_reg(16, 32'h0000002A, "BEQ taken, shadow instrs flushed");
        check_reg(17, 32'h00000058, "JAL link register (PC+4)");
        check_reg(18, 32'h00000055, "JAL target reached, shadow flushed");

        // --- RV32I: upper immediate ---
        check_reg(19, 32'h12345678, "LUI + ADDI");
        check_reg(20, 32'h00000068, "AUIPC");

        // --- M extension: MUL family ---
        check_reg(21, 32'h00000006, "MUL setup");
        check_reg(22, 32'h00000007, "MUL setup");
        check_reg(23, 32'h0000002A, "MUL 6 * 7 = 42");
        check_reg(24, 32'hFFFFFFFD, "MUL setup (-3)");
        check_reg(25, 32'h00000005, "MUL setup");
        check_reg(26, 32'hFFFFFFF1, "MUL -3 * 5 = -15");
        check_reg(27, 32'hFFFFFFFF, "MULH setup (-1)");
        check_reg(28, 32'hFFFFFFFF, "MULH setup (-1)");
        check_reg(29, 32'hFFFFFFFE, "MULHU  unsigned high word");
        check_reg(30, 32'h00000000, "MULH   signed high word");
        check_reg(31, 32'hFFFFFFFF, "MULHSU mixed-sign high word");

        $display("=====================================================");
        $display("  Results: %0d passed, %0d failed  (of %0d checks)",
                 pass, fail, pass + fail);
        $display("=====================================================");
        $finish;
    end

    initial begin #3500; $finish; end
endmodule