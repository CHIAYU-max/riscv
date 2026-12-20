# Design notes

Longer discussion behind the README: related work, the limits of the instruction-extension approach, when a
loosely-coupled accelerator fits better, and the plan after the core and `dot4` are done.

The numbers below are golden-model instruction counts from the U-Net block benchmark (README, "U-Net block
benchmark"); the single-cycle core should run one instruction per cycle, and the cycle counts will replace them once
the core and the custom instructions are in the RTL.

## Contents and status

Reorganized on 2026-12-20. This file keeps the reasoning and the plan; **Next steps** at the end is the current
plan. Notes on other work are in `docs/ideas/`, one file per topic, each opening with a table of its items and their
status. A reference such as "item 4 of the UT Austin section" means that numbered item in the "Ideas taken from"
section of that name. Measured results of this project are collected in [results.md](results.md). Gemmini in
simulation is dropped (Next steps).

- This file:
  - Related work
  - Limits of the instruction-extension approach
  - When a loosely-coupled accelerator is the better choice
  - What the profiling showed
  - Predictions for the RTL (written 2026-12-11, before the core exists)
  - Reused components
  - Next steps
- [results.md](results.md): measured results of this project, by date
- [ideas/socs-and-accelerators.md](ideas/socs-and-accelerators.md): BlackParrot and ZynqParrot; Celerity and
  HammerBlade; OpenPiton; Chipyard; Gemmini; FireSim; PRGA and CGRAs; OpenTitan
- [ideas/cost-models-and-memory.md](ideas/cost-models-and-memory.md): ReaLLM and Chiplet Cloud; Merrimac and
  Imagine; HPS; Sequoia
- [ideas/research-groups.md](ideas/research-groups.md): Duet, DICE, MFSA and CacheFlex; UT Austin; ASU; UT Dallas;
  NC State; UC Irvine
- [ideas/riscv-cores.md](ideas/riscv-cores.md): PULP and CVA6; Ibex, VexRiscv and CFU Playground; NaxRiscv,
  VexiiRiscv and MicroBlaze V
- [ideas/verification.md](ideas/verification.md): TheHuzz, HyPFuzz and MABFuzz (and Polar Sparsity); ca2026-mycpu
  (NCKU computer architecture) and ACT4

## Related work

A packed INT8 dot product in a RISC-V core is not a new idea:

- PULP's RI5CY / CV32E40P (Xpulp extension) has packed 8-bit dot-product instructions, including mixed
  unsigned x signed ones; XpulpNN extends them to lower bit widths.
- The draft RISC-V P extension (packed SIMD) has packed 8-bit multiply-accumulate instructions.
- Intel VNNI `vpdpbusd` uses the same u8 x s8 split as `dot4`.
- Google's CFU Playground adds custom function units to a RISC-V core on Artix-7 FPGAs to speed up INT8 TFLite Micro
  models, close to this project's setup.
- BlackParrot (University of Washington) is an open RV64 core that describes itself as a lightweight accelerator
  host: accelerators sit on its on-chip network, and its BedRock system can keep them cache-coherent with the cores.
  It sits further toward the loosely-coupled end than this project.
- Celerity (UCSD, Cornell, UW and Michigan; TSMC 16 nm) is a tiered accelerator fabric: Linux-capable RISC-V
  cores, a 496-core RISC-V manycore and a binarized neural network accelerator generated with high-level synthesis and
  attached to a Rocket core as a custom coprocessor (RoCC). HammerBlade continues its manycore tier.
- OpenPiton (Princeton) is an open manycore research platform with the P-Mesh coherent cache system. Its BYOC
  framework connects any core or accelerator through one narrow handshaked interface (the Transaction-Response
  Interface) and a small per-core transducer.
- Chipyard (Berkeley) is a Chisel SoC generator with Rocket and BOOM cores, the TileLink bus, RoCC custom
  coprocessors (Gemmini among them), FireSim for FPGA-accelerated simulation and Hammer for the VLSI flow.
- Chiplet Cloud (University of Washington) designs chiplet-based ASICs for serving large language models, with a
  two-phase hardware / software design-space search judged on one metric, total cost of ownership per generated
  token. ReaLLM, from the same group, is a simulation framework that links accelerator-level detail to system-level
  LLM serving performance.
- PRGA (Princeton) generates custom FPGA fabrics; the CIFER chip used it for an embedded FPGA attached to OpenPiton's
  P-Mesh as a reconfigurable accelerator. CGRAs (coarse-grained reconfigurable arrays) sit between FPGAs and fixed
  accelerators: arrays of word-level processing elements whose functions and connections are set by configuration
  registers (for example Cornell's UE-CGRA and Stanford's Canal interconnect generator).
- Ang Li's group at the University of Washington (PRGA's author): Duet (HPCA 2023) makes embedded FPGAs cache-coherent
  peers of the cores; DICE (ISCA 2026) replaces a GPU's SIMD back end with statically scheduled CGRAs to cut
  register-file accesses; MFSA (ICCD 2026) is a multi-format systolic array whose processing elements share one
  datapath from FP32 down to INT4, including block-scaled formats; CacheFlex (MICRO 2026) lets software turn part of
  the private L2 into a scratchpad at run time.
- Imagine and Merrimac (Stanford) are stream processors: kernels read operands from local registers, streams
  between kernels stay in a software-managed stream register file, and a host issues coarse stream instructions
  (load a stream, run a kernel) instead of single operations.
- Sequoia (Stanford) is a programming model for explicit memory hierarchies: a machine is a tree of memories, a
  program a hierarchy of tasks whose block sizes are set per machine in a separate mapping file.

What this project adds is the link to one workload: the operand signedness of `dot4` and the `requant` format come
from the INT8 version of the U-Net I use for dental X-rays, and the benchmark measures a block of that network,
including the parts after the convolution.

## Limits of the instruction-extension approach

1. **Instruction overhead.** In the `dot4` inner loop, 1 of 7 instructions does arithmetic. The whole `block_nn`
   run does 36,864 MACs in 78,503 instructions, 0.47 MACs per instruction. Accumulating into `rd`,
   post-increment loads and a hardware loop would bring the loop to 3 instructions (2 loads and the `dot4`),
   1.33 MACs per instruction.
2. **Operand bandwidth.** A `dot4` reads two 32-bit registers, so it can do at most 4 MACs, and on a single-issue
   core with one 32-bit load per cycle, a `dot4` whose operands are used only once needs two loads first. Reusing
   operands in registers removes most of those loads: register blocking (`block_rb`, 2 output pixels x 4 output
   channels) loads 6 words for 8 `dot4`s and already reaches 1.28 MACs per instruction in its inner loop with no
   hardware change (25 instructions for 32 MACs; the convolution runs 2.45x fewer instructions than in `block_nn`).
   Larger blocks are limited by the 31 usable registers (P x C accumulators plus P + C operands for a P x C block).
   Going further means wider registers, more ports or local storage in the functional unit (weights or accumulators
   kept inside it), which is where a coprocessor starts.
3. **Memory.** The core has 32 KiB of program and data memory on the FPGA (8 KiB in the Basys3 build) and no DRAM
   path, so only small tiles fit.
   A full-size U-Net layer does not fit, and at about one MAC per cycle it would also be slow.

## When a loosely-coupled accelerator is the better choice

Accelerators such as NVDLA, Eyeriss or Gemmini let the CPU describe a whole layer and then move the data themselves
(DMA into local buffers) and feed an array of multipliers directly, without going through the register file or
the instruction stream, so they are not limited to the 4 MACs per instruction of `dot4`. They pay for this in
area, a DRAM interface and a less flexible programming model, and they do not fit on a Basys3.

The instruction-extension approach fits when:

- the core is small (microcontroller class) and area matters more than throughput;
- the model is small, or only parts of it need speeding up;
- other work (pre- and post-processing, control) runs on the same core and has to stay programmable.

In this project it also keeps every part of the design my own and small enough to verify fully.

## What the profiling showed

- Speeding up the convolution moves the bottleneck: with `dot4` alone, requantization takes 35% of the block, and
  the `requant` instruction gives a further 1.5x. Deeper layers reduce that share (23% with 64 input channels).
- A general-purpose M extension would recover most of that (`block_mul`), so a custom `requant` is mainly worth it
  on a core without a multiplier.
- Max pooling is under 0.5% of the block, so `max4` is not worth its hardware.

## Predictions for the RTL (written 2026-12-11, before the core exists)

Item 5 of the ca2026-mycpu section: written down before the measurement of 12/22 to 12/24 and compared with it
afterwards, whatever the result. Estimates only; nothing below has been synthesized. Board: Nexys A7-100T,
Vivado 2025.2.1, `MEM_KIB=32` unless stated.

| Part | Predicted LUT | DSP | Reasoning |
| --- | ---: | ---: | --- |
| RV32I core, register file as LUT RAM | 500 to 900 | 0 | decoder, ALU with a barrel shifter, branch compare, next-PC adders, load / store lanes, write-back mux |
| (register file as flip-flops instead) | +600 to 800 | 0 | two 32-to-1 read multiplexers of 32 bits, plus 1,024 FF |
| `dot4`, `USE_DSP=0` | 250 to 350 | 0 | four 8 x 9 signed LUT multipliers and a three-adder tree |
| `dot4`, `USE_DSP=1` | 0 to 60 | 4 | the adder tree, unless it goes into the DSP post-adders |
| `requant` | 120 to 200 | 1 | 25 x 16 product in the DSP; a 41-bit arithmetic shift by 0..31, rounding, zero point and clamp in LUTs |
| `max4` | 30 to 60 | 0 | four 8-bit compares and multiplexers |
| 32 KiB memory (measured) | 9,355 | 0 | `docs/nexys-a7.md`, "Memory cost" |

Timing. One memory read alone reaches 63.5 MHz at 32 KiB and 72.8 MHz at 8 KiB (about 15.7 and 13.7 ns). The
single-cycle core's longest path should be a load: instruction read, decode, register read, address add, data read,
byte selection and sign extension, register write, so about two memory reads plus 8 to 12 ns.
- Core Fmax: 24 to 32 MHz at 32 KiB and 28 to 38 MHz at 8 KiB. The board clock is 25 MHz, so **timing at 32 KiB
  may be tight**; if it fails, the fallbacks are `CORE_MHZ=20` or a smaller `MEM_KIB`, and the README states which.
- The custom instructions do not lengthen the longest path: `dot4` and `requant` sit after one memory read
  (instruction read, decode, register read, about 6 to 12 ns of logic, write back), not after two. So Fmax with and
  without them should differ by no more than placement noise (about 5%), and `USE_DSP=0` and `1` likewise.
- Cycles: with CPI = 1, `make block-test` gives the golden model's instruction counts (README, "U-Net block
  benchmark") to within a few cycles of reset and halt.

## Reused components

Decided on 2026-11-20. The core and the custom-instruction units (`dot4`, `requant`, `max4`) are written from
scratch. Infrastructure outside the core may reuse BaseJump STL (Bespoke Silicon Group, Solderpad Hardware License
0.51), pinned as a git submodule: FIFOs for the UART bridge, counters for the cycle and event counters, an arbiter
for the bus outside the core, and later synchronous memories for the coprocessor's scratchpads. Its modules follow
the same valid / ready and valid / yumi handshakes as this project's interfaces. Checked on 2026-11-20 with
`bsg_fifo_1r1w_small`, `bsg_round_robin_arb` and `bsg_counter_clear_up`: Verilator 5.020 lints them cleanly, and
Icarus Verilog 12 compiles and simulates them with `-gno-assertions` (it does not support their deferred
assertions). Not used: the network-on-chip, cache, DRAM controller, links and process-specific hardened memories.

## Next steps

Last moved on 2026-12-19 (earlier versions 2026-12-01 and 2026-12-10; `git log -- docs/design-notes.md` has the
reasons). The core is still at rv32ui 0 / 40, and the priority order is school, then dental labeling, then
applications, then this project: one core session on 12/24, a pause from 12/25 to 2/19, then Saturdays from 2/20.
What reaches the README and the SOP is whatever is done by then; nothing is planned around the SOP. Details stay in
the `docs/ideas/` sections named below.

**Main line, 12/24 and Saturdays 2/20 to 4/3**

1. The RV32I core: rv32ui 40 / 40, the C programs and `make random-test RETIRE=1` (12/24, then 2/20 to 3/13).
2. `dot4`, `requant` and `max4` in RTL: measured cycles of the U-Net block benchmark and a LUT / FF / DSP / Fmax
   table with and without each instruction (Nexys A7; Basys3 and ZedBoard as build-only columns) (3/20 to 3/27).
3. Nexys A7 demo, README results table (as in item 9 of the NC State section); the repo is already public (4/3).
4. If time is left: one layer with real weights on the board (`decoders.3.block.3`,
   then the held-out `decoders.3.block.0` to report the cost model's error; item 4 of the ASU section), with the
   tile sizes picked by MAFAT's predictor (item 4 of the UT Austin section).

Done ahead of the core (2026-12-10): the Verilator simulation, `make ... SIM=verilator` (README, after `make lint`).

**After the main line (Saturdays, from 4/10)**

1. ZedBoard bring-up (PS + PL, the ARM reads and writes one register of `soc.v`), then the host interface on the
   board: register table, gated cycle counter, one host program for simulation and board, retire signature and
   event counters (4/10 to 4/24).
2. With and without `dot4` through the ASIC flow, with the first PrimePower runs on real block activity and a
   breakdown by unit (dot unit / mux / control; NC State items 4, 8, 10 and 13, T-SAR in the UC Irvine section)
   (5/1 to 5/8).
3. Milestone: real weights and a real input tile bit-exact on the board (5/9); stretch: a whole layer at full
   resolution on the ZedBoard.
4. hls4ml comparison (5/15 to 6/5), after shrinking the Vitis HLS 2025.2.1 `io_stream` fault to a minimal case and
   choosing reuse factors from synthesis only (UT Dallas items 2 and 3).
5. One extension comparison (6/12 to 7/3, chosen on 6/12): either a 5-stage core with `dot4` (single-cycle, behind valid / ready,
   or split across EX and MEM; Ibex section items 10 to 14) or Ibex / VexRiscv as measured baselines on the same
   block. Not both before the other is done.
6. RVFI wrapper and riscv-formal (7/10 to 7/17).

**Research direction (after July 2027)**

- The coupling comparison on one U-Net block: custom instructions in the core; the hls4ml `io_stream` design
  attached to a core (a memory-mapped wrapper, or MicroBlaze V's AXI4-Stream links; NaxRiscv / MicroBlaze V
  section); the hls4ml design on its own; and a hand-written small INT8 array that skips 2:4 zeros (SST-style PEs,
  HMix requantization, whole layers from DDR3 on the ZedBoard). Cycles, LUT / FF / DSP, Fmax and energy per MAC,
  then a per-layer cost model calibrated on these points for latency and energy per panoramic X-ray (ReaLLM and
  Chiplet Cloud section). This joins the dental project's INT8 + 2:4 accelerator candidate.

**If time allows (no date)**

- Golden model of the sparse dot-product instruction in both forms (UT Austin item 2; no RTL needed).
- An accumulating `dot4` and post-increment loads, with LLVM assembler support and intrinsics (steps 1 and 2 only;
  pattern recognition of plain C loops is dropped).
- A handshake bus outside the core, named ASIC configuration files, a testplan with coverage, and an INT8 / INT4
  shared dot unit (`dot8`).
- A watchdog with a disable bit in the `dot4` valid / ready interface and the coprocessor (NC State item 3).

Dropped: Gemmini in simulation (large install, not this project's design).
