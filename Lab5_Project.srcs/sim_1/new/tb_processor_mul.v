`timescale 1ns / 1ps

module tb_processor_mul();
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
        $display("  M extension - MUL family test                      ");
        $display("=====================================================");

        check_reg(21, 32'h00000006, "setup: x21 = 6");
        check_reg(22, 32'h00000007, "setup: x22 = 7");
        check_reg(23, 32'h0000002A, "MUL 6 * 7 = 42");
        check_reg(26, 32'hFFFFFFF1, "MUL -3 * 5 = -15");
        check_reg(27, 32'hFFFFFFFF, "setup: x27 = -1");
        check_reg(28, 32'hFFFFFFFF, "setup: x28 = -1");
        check_reg(29, 32'hFFFFFFFE, "MULHU  0xFFFFFFFF * 0xFFFFFFFF");
        check_reg(30, 32'h00000000, "MULH   -1 * -1");
        check_reg(31, 32'hFFFFFFFF, "MULHSU -1 * 0xFFFFFFFF");

        $display("=====================================================");
        $display("  Results: %0d passed, %0d failed  (of %0d checks)",
                 pass, fail, pass + fail);
        $display("=====================================================");
        $finish;
    end

    initial begin #3500; $finish; end
endmodule