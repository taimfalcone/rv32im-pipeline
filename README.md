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

The flip-flop count breaks down as about 992 for the 32x32 register file, with the rest going to the four pipeline registers, the PC, and control state. Data memory is implemented in distributed LUT-RAM rather than flip-flops. The 4 DSP blocks are the multiplier.

One thing worth knowing about these numbers: instruction memory is synthesized as combinational logic, not BRAM, so LUT count and timing both scale with how big the test program is. A larger program puts more logic on the fetch path and costs you a little Fmax. Most real designs put instruction memory in BRAM for exactly this reason, and that would be the first thing I changed if I took this further.

What the multiplier cost:** **before the M extension this design closed timing at 150 MHz with no DSPs. Adding a combinational 32x32 multiply made it the critical path and dropped Fmax to 89 MHz. The alternative is a multi-cycle multiplier with stall logic, which keeps the clock speed but spends several cycles per MUL and adds hazard complexity. I went with the single-cycle version because it keeps the pipeline simple. The tradeoff is clock speed for cycle count.

## Performance

CPI: 1.64 at steady state, measured over 64 retired instructions on a mixed workload (dependent ALU chains, memory ops, taken branches, a jump, and the MUL family).

Ideal CPI for a 5-stage pipeline is 1.0. The overhead comes from load-use stalls (one cycle each) and branch flush penalties (two cycles per taken branch or jump). The measurement excludes pipeline fill and drain, so it reflects steady-state throughput rather than startup cost. The test program is branch-dense, with three taken control transfers in 42 instructions, which is heavier than compiled code would normally be.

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
- JAL and JALR (proves flush plus link register writeback)
- LUI and AUIPC (proves upper-immediate and PC-relative constant generation)
- All four MUL variants, including negative and mixed-sign operands

The MUL tests run MULHU, MULH, and MULHSU on the same operand pair, 0xFFFFFFFF and 0xFFFFFFFF, where each one has to produce a different answer. A single multiply test would still pass with broken signedness handling, so this is what catches it.

Not tested against the official RISC-V compliance suite. That would be the natural next step if I come back to this.

## How to Run

Requires Xilinx Vivado 2022.1 or newer.

1. Open Vivado and create a project targeting xc7k70tfbv676-1 or any 7-series device. The design is portable.
2. Add all design .v files as Design Sources.
3. Add the testbench you want as a Simulation Source and set it as the simulation top module.
4. Add timing.xdc as a Constraints file.
5. Set the simulation runtime to at least 4000 ns under Tools, Settings, Project Settings, Simulation. The default is too short and the testbenches will stop before the program finishes.
6. Behavioral simulation: Flow Navigator, Run Simulation, Run Behavioral Simulation.
7. Synthesis: Flow Navigator, Run Synthesis. After it finishes, Open Synthesized Design and check Reports, Report Timing Summary and Report Utilization.

## Author

Tai Falcone - [LinkedIn](https://linkedin.com/in/taimfalcone)

Independent project built on top of the single-cycle processor from UC Irvine EECS 31L
