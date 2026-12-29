# rv32im-pipeline

A 5-stage pipelined RISC-V processor written in Verilog. Runs the RV32I integer and control-flow instructions with word-granularity memory access, plus the multiply instructions from the M extension, and closes post-synthesis timing at 83.3 MHz on Kintex-7 with +0.798 ns of slack, which implies a maximum frequency of about 89 MHz.

I built this to extend a single-cycle RV32I processor I wrote in EECS 31L at UC Irvine. I wanted to use this as an opportunity for me to learn more about Verilog and pipelined processors. The single-cycle version is tagged `v1.0-single-cycle` if you want to see the starting point.

## Status

- v1.0 Single-cycle RV32I baseline (tagged `v1.0-single-cycle`)
- v2.0 5-stage pipeline with forwarding, hazard detection, and branch flush
- v2.1 Vivado synthesis, timing closure, CPI measurement
- v3.0 (current) M extension multiply: MUL, MULH, MULHU, MULHSU

The divide instructions (DIV, DIVU, REM, REMU) are out of scope. They need a multi-cycle iterative divider and the stall machinery to go with it, which is a project of its own. The repo name reflects the original target, not what shipped.

## Architecture

Standard 5-stage pipeline: Instruction Fetch, Instruction Decode, Execute, Memory Access, Writeback. Four pipeline registers between stages.

**Hazard handling:**

- Data forwarding from EX/MEM and MEM/WB into the ALU inputs in EX. EX/MEM has priority when both stages match, so the newer value wins. This covers a dependency either one or two instructions back.
- Register file write-to-read bypass. A WB write in cycle N is visible to an ID read in the same cycle, which covers a dependency three instructions backwards. The bypass multiplexer lives in data_path.v rather than inside reg_file.v, so the register file itself is a plain synchronous-write, combinational-read array.
- Load-use hazard detection in ID. Stalls PC and IF/ID for one cycle, inserts a bubble into ID/EX. The MEM/WB to EX forwarding path then delivers the loaded value.
- Branch and jump flush. Branches resolve in EX. On a taken branch, JAL, or JALR, the two in-flight instructions in IF and ID get turned into NOPs. 2-cycle penalty per taken control transfer.
- Static predict-not-taken as the branch policy.

**Instructions supported:**

**RV32I base:**

- R-type: ADD, SUB, AND, OR, XOR, SLT, SLTU, SLL, SRL, SRA
- I-type ALU: ADDI, ANDI, ORI, XORI, SLTI, SLTIU, SLLI, SRLI, SRAI
- Memory: LW, SW (word access only)
- Branches: BEQ, BNE, BLT, BGE, BLTU, BGEU
- Jumps: JAL, JALR
- Upper immediate: LUI, AUIPC

**M extension (multiply):**

- MUL, MULH, MULHU, MULHSU

The multiplier is single-cycle and combinational. It is one signed 33x33 multiply where the sign extension on each operand is set by the opcode, so all four variants share a single multiplier instead of building three. MUL takes the low 32 bits of the product and the three MULH variants take the high 32. Because it finishes in one cycle, MUL introduces no new pipeline hazards and forwards like any other R-type instruction.

## Known Limitations
These are deliberate scope cuts, not bugs in the code. I've listed these limitations so the instruction table above is not read as a full RV32I claim.
- **Sub-word memory access.** LB, LH, LBU, LHU, SB, and SH are not implemented. The data memory is word-addressed with no byte enables, and the controller does not decode funct3 for loads and stores, so every load behaves as LW and every store as SW. funct3 is already piped through to the MEM stage, so the remaining work is the byte-enable logic and the load sign-extension mux.
- Program size and no stop instruction. The PC is 8 bits and instruction memory decodes addr[7:2], so only 64-instruction slots are reachable. There is not stop or end-of-program instruction, so the PC wraps from 252 back to 0 and any program runs in an infinite loop. The testbenches work fine because they check register state after a fixed number of cycles, but it also means that the CPI measurement spans more than one pass of the program.
- **System instructions.** FENCE, ECALL, and EBREAK are not implemented. ECALL and EBREAK need CSRs (mtvec, mepc, mcause) and a trap and flush mechanism, which is a larger piece of work than the datapath itself. FENCE would be architecturally a NOP on a single in-order core like this one, since memory operations already complete in program order.
- **No CSRs, no exceptions, no priviledge modes.**
- **M extension divide.** DIV, DIVU, REM, and REMU are out of scope, as described under Status.
- **JALR target alignment.** JALR does not clear bit 0 of the computed target, which the spec requires. 


## Synthesis Results

Target device: Kintex-7 xc7k70tfbv676-1 Clock constraint: 83.3 MHz (12 ns period)

| Metric | Value |
|---|---|
| Fmax | 89 MHz |
| LUTs | 1194 (2.91%) |
| Flip-Flops | 1417 (1.73%) |
| BRAM | 0 |
| DSP | 4 (1.67%) |
| Setup slack (WNS) | +0.798 ns |
| Hold slack (WHS) | +0.056 ns |
| Timing met | Yes |

These are post-synthesis numbers, not post-implementation. Post-synthesis timing uses estimated routing delays and is typically optimistic, so treat the derived Fmax as an upper bound. Only the clock is constrained; there are no input or output delay constraints, so the reported closure covers register-to-register paths and not the I/O paths.

The flip-flop count breaks down as about 992 for the 32x32 register file, with the rest going to the four pipeline registers, the PC, and control state. The register file lands in flip-flops rather than distributed RAM because of the asynchronous reset loop that clears all 32 registers; dropping that reset would let it infer LUT-RAM instead. Data memory is implemented in distributed LUT-RAM. The 4 DSP blocks are the multiplier.

One thing worth knowing about these numbers: instruction memory is synthesized as combinational logic, not BRAM, so LUT count and timing both scale with how big the test program is. A larger program puts more logic on the fetch path and costs you a little Fmax. Most real designs put instruction memory in BRAM for exactly this reason, and that would be the first thing I changed if I took this further.

**What the multiplier cost:** Before the M extension this design closed timing at 150 MHz with no DSPs. Adding a combinational 32x32 multiply made it the critical path and dropped Fmax to 89 MHz. The alternative is a multi-cycle multiplier with stall logic, which keeps the clock speed but spends several cycles per MUL and adds hazard complexity. I went with the single-cycle version because it keeps the pipeline simple. The tradeoff is clock speed for cycle count.

## Performance

CPI: 1.64 at steady state, measured over 64 retired instructions on a mixed workload (dependent ALU chains, memory ops, taken branches, a jump, and the MUL family).

The 64 looks impossible against a 42-instruction program, so it needs explaining. The PC is 8 bits and instruction memory decodes addr[7:2], which gives 64 addressable slots, and there is no stop instruction. the PC wraps from 252 back to 0 and the program runs in a loop. The 42 real instructions plus 22 trailing NOP's form a 64-slot loop that executes twice inside the testbench's 120-cycle window, retiring 32 instructions per pass.

The retire counter in tb_processor_perf.v counts an instruction only when RegWrite is high and rd is nonzero, so stores, taken branches, and NOPs contribute cycles but not instructions. 26 of the 64 slots per pass are padding NOP's, which is where most of the inflation comes from. That inflates the reported CPI. Treat the figure as an upper bound until the counter is fixed to count every retiring instruction.

Ideal CPI for a 5-stage pipeline is 1.0. The overhead comes from load-use stalls (one cycle each) and branch flush penalties (two cycles per taken branch or jump). The measurement excludes pipeline fill and drain, so it reflects steady-state throughput rather than startup cost. The test program is branch-dense, with two taken control transfers in 42 instructions, which is heavier than compiled code would normally be.

## Verification

Tested in Vivado behavioral simulation using three Verilog testbenches, all running against the same program in `inst_mem.v`:

- `tb_processor.v` checks register file contents against known-good values after execution (functional regression). 31 checks, one per architectural register.
- `tb_processor_mul.v` checks the MUL family specifically, including the setup registers so that a program that has not run long enough shows up as a failure instead of a false pass. 9 checks.
- `tb_processor_perf.v` measures steady-state CPI.

The functional tests cover:

- Basic ALU operations
- Back-to-back dependent instructions (proves EX/MEM and MEM/WB forwarding work)
- Load-use hazard (proves the stall inserts a bubble and forwarding delivers the loaded value on the next cycle)
- Taken and not-taken branches (proves the flush kills wrong-path instructions)
- JAL (proves flush plus link register writeback)
- LUI and AUIPC (proves upper-immediate and PC-relative constant generation)
- All four MUL variants, including negative and mixed-sign operands

The MUL tests run MULHU, MULH, and MULHSU on the same operand pair, 0xFFFFFFFF and 0xFFFFFFFF, where each one has to produce a different answer. A single multiply test would still pass with broken signedness handling, so this is what catches it.

**Known coverage gaps.** The test program does not exercise:
- JALR. It is implemented in hardware but never appears in the program, so the jump_r PC path is unverified.
- Back-to-back loads.
- A load feeding a store's data operand.
- A MUL result forwarded into a branch comparison.
- A taken branch in the cycle immediately following a load-use stall.
- One operand forwarding from EX/MEM while the other forwards from MEM/WB in the same cycle.
- An instruction writing x0.

Not tested against the official RISC-V compliance suite. If I come back to this project, running riscv-tests against a Spike reference would be the next natural step.

## How to Run

Requires Xilinx Vivado 2022.1 or newer.

1. Open Vivado and create a project targeting xc7k70tfbv676-1 or any 7-series device. The design is portable.
2. Add all design .v files as Design Sources.
3. Add the testbench you want as a Simulation Source and set it as the simulation top module.
4. Add timing.xdc as a Constraints file.
5. Set the simulation runtime to at least 4000 ns under Tools, Settings, Project Settings, Simulation. The default is too short and the testbenches will stop before the program finishes.
6. Behavioral simulation: Flow Navigator, Run Simulation, Run Behavioral Simulation.
7. Synthesis: Flow Navigator, Run Synthesis. After it finishes, Open Synthesized Design and check Reports, Report Timing Summary and Report Utilization. These are the numbers reported above.
8. For post-implementation timing, run Implementation and check the timing report again. Those numbers are the ones that reflect actual routing.

## Author

Tai Falcone - [LinkedIn](https://linkedin.com/in/taimfalcone)

Independent project built on top of the single-cycle processor from UC Irvine EECS 31L
