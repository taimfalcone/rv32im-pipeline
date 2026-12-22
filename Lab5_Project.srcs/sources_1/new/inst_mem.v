module inst_mem(
    input [7:0] addr,
    output wire [31:0] instruction
);
    reg [31:0] memory [255:0];
    assign instruction = memory[addr[7:2]];

    integer i;
    initial begin
        for (i = 0; i < 256; i = i + 1) memory[i] = 32'h00000013;

        // ============================================================
        //  Combined RV32I + M extension test program
        // ============================================================

        // --- ALU basics with forwarding pressure ---
        memory[0]  = 32'h00600093; // addi x1, x0, 6
        memory[1]  = 32'h00700113; // addi x2, x0, 7
        memory[2]  = 32'h002081B3; // add  x3, x1, x2
        memory[3]  = 32'h40118233; // sub  x4, x3, x1
        memory[4]  = 32'h0020F2B3; // and  x5, x1, x2

        // --- Memory + load-use hazard ---
        memory[5]  = 32'h00302023; // sw   x3, 0(x0)
        memory[6]  = 32'h00000013; // nop
        memory[7]  = 32'h00002303; // lw   x6, 0(x0)
        memory[8]  = 32'h006303B3; // add  x7, x6, x6     (load-use stall)

        // --- ALU cascade (CPI pressure, dependent chain) ---
        memory[9]  = 32'h00738433; // add  x8,  x7,  x7
        memory[10] = 32'h008404B3; // add  x9,  x8,  x8
        memory[11] = 32'h00948533; // add  x10, x9,  x9
        memory[12] = 32'h00A505B3; // add  x11, x10, x10
        memory[13] = 32'h00B58633; // add  x12, x11, x11
        memory[14] = 32'h00C606B3; // add  x13, x12, x12
        memory[15] = 32'h00D68733; // add  x14, x13, x13
        memory[16] = 32'h00E707B3; // add  x15, x14, x14

        // --- Branch flush test ---
        memory[17] = 32'h00108663; // beq  x1, x1, +12    TAKEN
        memory[18] = 32'h06300813; // addi x16, x0, 99    SKIPPED
        memory[19] = 32'h06300813; // addi x16, x0, 99    SKIPPED
        memory[20] = 32'h02A00813; // addi x16, x0, 42    x16 = 42

        // --- JAL flush + link ---
        memory[21] = 32'h008008EF; // jal  x17, +8        x17 = PC+4
        memory[22] = 32'h06300913; // addi x18, x0, 99    SKIPPED
        memory[23] = 32'h05500913; // addi x18, x0, 85    x18 = 85

        // --- LUI + AUIPC ---
        memory[24] = 32'h123459B7; // lui  x19, 0x12345
        memory[25] = 32'h67898993; // addi x19, x19, 0x678  x19 = 0x12345678
        memory[26] = 32'h00000A17; // auipc x20, 0          x20 = 0x68

        // --- M extension: MUL family ---
        memory[27] = 32'h00600A93; // addi x21, x0, 6
        memory[28] = 32'h00700B13; // addi x22, x0, 7
        memory[29] = 32'h036A8BB3; // mul  x23, x21, x22    x23 = 42

        memory[30] = 32'hFFD00C13; // addi x24, x0, -3
        memory[31] = 32'h00500C93; // addi x25, x0, 5
        memory[32] = 32'h039C0D33; // mul  x26, x24, x25    x26 = -15

        memory[33] = 32'hFFF00D93; // addi x27, x0, -1
        memory[34] = 32'hFFF00E13; // addi x28, x0, -1
        memory[35] = 32'h03CDBEB3; // mulhu   x29, x27, x28  x29 = 0xFFFFFFFE
        memory[36] = 32'h03CD9F33; // mulh    x30, x27, x28  x30 = 0x00000000
        memory[37] = 32'h03CDAFB3; // mulhsu  x31, x27, x28  x31 = 0xFFFFFFFF

        // --- Drain ---
        memory[38] = 32'h00000013; // nop
        memory[39] = 32'h00000013; // nop
        memory[40] = 32'h00000013; // nop
        memory[41] = 32'h00000013; // nop
    end
endmodule