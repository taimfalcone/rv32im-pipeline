`timescale 1ns / 1ps

module ALU #(
    parameter DATA_W   = 32,
    parameter ALU_CC_W = 5
)(
    input  [DATA_W-1:0]   A,
    input  [DATA_W-1:0]   B,
    input  [ALU_CC_W-1:0] alu_cc,
    output reg [DATA_W-1:0] alu_result,
    output zero
);
    assign zero = (alu_result == 0);

    // Treat A as signed for MULH (01011) and MULHSU (01100)
    wire a_is_signed = (alu_cc == 5'b01011) || (alu_cc == 5'b01100);
    // Treat B as signed only for MULH (01011)
    wire b_is_signed = (alu_cc == 5'b01011);

    // Sign-extend to 33 bits, then one signed multiply covers all four cases
    wire signed [32:0] a_ext = {a_is_signed & A[31], A};
    wire signed [32:0] b_ext = {b_is_signed & B[31], B};
    wire signed [65:0] product = a_ext * b_ext;

    always @(*) begin
        case (alu_cc)
            5'b00000: alu_result = A & B;                                     // AND
            5'b00001: alu_result = A | B;                                     // OR
            5'b00010: alu_result = A + B;                                     // ADD
            5'b00011: alu_result = A << B[4:0];                               // SLL
            5'b00100: alu_result = A >> B[4:0];                               // SRL
            5'b00101: alu_result = $signed(A) >>> B[4:0];                     // SRA
            5'b00110: alu_result = A - B;                                     // SUB
            5'b00111: alu_result = ($signed(A) < $signed(B)) ? 32'd1 : 32'd0; // SLT
            5'b01000: alu_result = A ^ B;                                     // XOR
            5'b01001: alu_result = (A < B) ? 32'd1 : 32'd0;                   // SLTU
            5'b01010: alu_result = product[31:0];                             // MUL
            5'b01011: alu_result = product[63:32];                            // MULH
            5'b01100: alu_result = product[63:32];                            // MULHSU
            5'b01101: alu_result = product[63:32];                            // MULHU
            default:  alu_result = 32'b0;
        endcase
    end
endmodule
