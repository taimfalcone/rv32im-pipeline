`timescale 1ns / 1ps

module ALUController (
    input  [1:0] ALUOp,
    input  [6:0] Funct7,
    input  [2:0] Funct3,
    output reg [4:0] Operation
);
    always @(*) begin
        case (ALUOp)
            2'b00: begin // I-type ALU
                case (Funct3)
                    3'b000: Operation = 5'b00010; // ADDI
                    3'b010: Operation = 5'b00111; // SLTI
                    3'b011: Operation = 5'b01001; // SLTIU
                    3'b100: Operation = 5'b01000; // XORI
                    3'b110: Operation = 5'b00001; // ORI
                    3'b111: Operation = 5'b00000; // ANDI
                    3'b001: Operation = 5'b00011; // SLLI
                    3'b101: Operation = (Funct7[5]) ? 5'b00101 : 5'b00100; // SRAI : SRLI
                    default: Operation = 5'b00010;
                endcase
            end
            2'b01: begin // Load/Store (address calc = ADD)
                Operation = 5'b00010;
            end
            2'b10: begin // R-type
                if (Funct7 == 7'b0000001) begin // M extension (MUL family)
                    case (Funct3)
                        3'b000: Operation = 5'b01010; // MUL
                        3'b001: Operation = 5'b01011; // MULH
                        3'b010: Operation = 5'b01100; // MULHSU
                        3'b011: Operation = 5'b01101; // MULHU
                        default: Operation = 5'b00010;
                    endcase
                end else begin // standard R-type
                    case (Funct3)
                        3'b000: Operation = (Funct7[5]) ? 5'b00110 : 5'b00010; // SUB : ADD
                        3'b001: Operation = 5'b00011; // SLL
                        3'b010: Operation = 5'b00111; // SLT
                        3'b011: Operation = 5'b01001; // SLTU
                        3'b100: Operation = 5'b01000; // XOR
                        3'b101: Operation = (Funct7[5]) ? 5'b00101 : 5'b00100; // SRA : SRL
                        3'b110: Operation = 5'b00001; // OR
                        3'b111: Operation = 5'b00000; // AND
                        default: Operation = 5'b00010;
                    endcase
                end
            end
            default: Operation = 5'b00010;
        endcase
    end
endmodule
