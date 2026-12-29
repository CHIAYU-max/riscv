# Design notes

Longer discussion behind the README: related work, the limits of the instruction-extension approach, when a
loosely-coupled accelerator fits better, and the plan after the core and `dot4` are done.

The numbers below are golden-model instruction counts from the U-Net block benchmark (README, "U-Net block
benchmark"); the single-cycle core should run one instruction per cycle, and the cycle counts will replace them once
the core and the custom instructions are in the RTL.

## Contents and status

Added on 2026-12-10. **Next steps** at the end is the current plan (rescheduled on 2026-12-01). Each "Ideas taken
from" section records what was taken when that work was reviewed; where a section names a date, Next steps decides
when it happens. Gemmini in simulation is dropped (Next steps).

- Design rationale:
  - Related work
  - Limits of the instruction-extension approach
  - When a loosely-coupled accelerator is the better choice
  - What the profiling showed
- Ideas from SoC frameworks and accelerators:
  - Ideas taken from BlackParrot and ZynqParrot
  - Ideas taken from Celerity and HammerBlade
  - Ideas taken from OpenPiton
  - Ideas taken from Chipyard
  - Ideas taken from Gemmini
  - Ideas taken from FireSim
  - Ideas taken from PRGA and CGRAs
  - Ideas taken from OpenTitan
- Ideas for cost models and memory systems:
  - Ideas taken from ReaLLM and Chiplet Cloud
  - Ideas taken from Merrimac and Imagine
  - Ideas taken from HPS
  - Ideas taken from Sequoia
- Ideas from research groups:
  - Ideas taken from Duet, DICE, MFSA and CacheFlex
  - Ideas taken from UT Austin work (SST, ELSA, ATB, HMix, CoMeFa, MAFAT, GEMM on AI-optimized FPGAs)
  - Ideas taken from ASU work (SAFER, PIM vs FPGA, HISIM, CoMeFa, FPGA-for-DL survey)
  - Ideas taken from UT Dallas work (Schaefer, Bhatia, Ibrahim)
  - Ideas taken from NC State work (Rotenberg, Franzon, Schabel)
  - Ideas taken from UC Irvine work (Huang, Doemer, Dutt, Kwon)
- Ideas from RISC-V cores:
  - Ideas taken from PULP and CVA6
  - Ideas taken from Ibex, VexRiscv and CFU Playground
  - Ideas taken from NaxRiscv, VexiiRiscv and MicroBlaze V
- Ideas for verification:
  - Ideas taken from TheHuzz, HyPFuzz and MABFuzz (and Polar Sparsity)
  - Ideas taken from ca2026-mycpu (NCKU computer architecture) and ACT4
- Decisions and plan:
  - Predictions for the RTL (written 2026-12-11, before the core exists)
  - Reused components
  - Next steps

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

## Ideas taken from BlackParrot and ZynqParrot

Reviewed on 2026-11-20. BlackParrot is far larger than this core (RV64, multicore, Linux, a coherent memory
system), so none of its RTL is used. Four of its design habits fit this project:

1. **Latency-insensitive interfaces to the functional units.** The core talks to `dot4`, `requant` and later units
   through a valid / ready handshake instead of assuming a fixed one-cycle result. The first versions still answer in
   one cycle, but a pipelined multiply-accumulate (for Fmax) or an INT4 or 2:4 unit can then replace a unit without
   changing the pipeline.
2. **Per-instruction comparison with the golden model from the start.** The `retire_*` ports and `RETIRE=1`
   (`make trace`, `make random-test`) compare every retired instruction with `sw/iss.py`. They are used while
   bringing up the core, not added at the end: a failing rv32ui test only says which test failed, while the retire
   trace points at the first wrong instruction.
3. **Configurations as parameters, not branches.** Whether the core has `dot4`, `requant` or the INT4 `dot8` is a
   parameter in the core package, so `make fmax` and the ASIC flow build every configuration from one source tree
   instead of from the `nnops` and `int4` branches.
4. **One test program for simulation and the board (from ZynqParrot).** ZynqParrot runs the same C++ host program
   against an RTL simulator and against a Zynq FPGA, and gates the clock of the design while the host is slow, so
   that the design sees the same cycles in both. The Basys3 has no ARM core, so this project uses a UART bridge
   instead: control and status registers (start, done, cycle count) and a data FIFO, a cycle counter that only counts
   while the core runs, and one host program with a Verilator back end and a UART back end. The board test passes
   when the U-Net block is bit-exact with the golden model and the cycle count matches simulation.

Not taken: BedRock cache coherence, the on-chip network, multicore and Linux support, BlackParrot's front end and
branch prediction. They do not fit a single-core design on a Basys3, and they would make the area and Fmax
comparison harder to read.

## Ideas taken from Celerity and HammerBlade

Reviewed on 2026-11-20. Both are manycore chips, so again no RTL is used.

1. **An HLS-generated accelerator attached to the core (from Celerity).** Celerity's neural network accelerator was
   generated with HLS and attached to a core as a coprocessor. Here, the hls4ml `io_stream` design of the U-Net block
   gets a memory-mapped or streaming wrapper and is attached to this core. That gives the middle point of the coupling
   comparison (see Next steps) from a design that is already bit-exact, instead of a hand-written coprocessor.
2. **Tiers mapped to parts of the workload (from Celerity).** Control, pre- and post-processing stay on the
   programmable core, and the fixed, heavy convolution goes to the accelerator. This is the framing for when each
   approach fits, above ("When a loosely-coupled accelerator is the better choice").
3. **Scratchpads instead of caches (from HammerBlade).** The coprocessor's buffers are scratchpads the core writes
   directly, like the core's own 8 KiB memory, so there is no DMA engine to build.
4. **A reference for a pipelined core (from HammerBlade).** Its Vanilla-5 core is a small 5-stage RV32 core in
   SystemVerilog; it is worth reading for forwarding and hazards if this core is pipelined later, not for copying.

Not taken: the manycore arrays and their on-chip networks, the global address space with remote loads and stores,
the manycore programming model and the Linux-capable cores.

## Ideas taken from OpenPiton

Reviewed on 2026-11-20. No RTL is used.

1. **Energy per instruction.** The Piton chip was characterized for power and energy, down to individual
   instructions (as I recall from the OpenPiton group's HPCA 2018 paper, not checked yet). Here, PrimePower in the
   ASIC flow (`asic/run_asic.sh`) measures post-layout energy for one `dot4` against the base instruction sequence it
   replaces, and for the whole U-Net block. The coupling comparison then reports energy per MAC as well as cycles and
   area. Only the ASIC flow gives this number; FPGA power estimates for the hls4ml designs are not accurate enough to
   put next to it.
2. **One handshaked interface plus small transducers, outside the core (from BYOC).** The core's own memory port
   stays as it is (a single-cycle core would need stall logic for a handshake). The bus outside the core uses one
   request / response handshake, and the BRAM, the UART bridge for the board test and later the hls4ml coprocessor
   each get a small transducer to it, so attaching the coprocessor does not mean rebuilding the bus. This is the
   memory-side counterpart of the valid / ready interfaces to the functional units.
3. **A data-supply unit decoupled from compute (as I recall from MAPLE, Princeton's decoupled access engine on
   OpenPiton, not checked yet).** A small unit that fetches `dot4` operands ahead of time would remove the two loads
   in front of each `dot4` (see "Limits of the instruction-extension approach"). An untested idea, to compare with the
   accumulating `dot4` and post-increment loads. Checked on 2026-11-28 against a similar published design (PFM's
   Load Agent, item 1 of the NC State section).

Not taken: the P-Mesh coherence system and its on-chip networks, the manycore, the OpenSPARC and Ariane cores, Linux,
heterogeneous-ISA support, and OpenPiton's test infrastructure (this project already has the golden model, random
tests and CI).

## Ideas taken from Chipyard

Reviewed on 2026-11-20. Neither Chipyard nor Chisel is used.

1. **One register table for the RTL and the C header.** Chipyard's MMIO peripherals describe their registers in one
   declarative map that generates the register hardware. Here, a small Python script reads one table of the board-test
   registers (start, done, cycle count, FIFO addresses) and writes both the SystemVerilog register decoder and the C
   header that the host program uses with both back ends (Verilator and UART). The addresses in the RTL and in the
   host program then cannot disagree, and the coprocessor later adds rows to the same table. The same table also gives
   the address ranges of the transducers on the bus outside the core.
   Skeleton written on 2026-11-22 (draft contents, decided on 2/20): `sw/regs/regs.json` -> `sw/regs/regtool.py` ->
   `build/regs/soc_regs.{sv,h,md}` (`make regs-test`: Verilator lint clean, and `tb/tb_soc_regs.sv` checks read-back,
   read-only inputs, the start / clear pulses and an unused offset). The four existing I/O registers are marked
   external (still decoded in `fpga/rtl/soc.v`) and only go into the header and the map; the draft block holds CTRL,
   STATUS, the gated cycle counter, four event counters, the retire signature and a scratch register.
2. **A RoCC-style command interface as a variant of the coprocessor.** RoCC sends commands to an accelerator as custom
   instructions (funct7 and two source registers, optionally writing `rd`), and the accelerator reaches memory through
   its own port. `dot4` already uses custom-0, so point 2 of the coupling comparison can be attached in two ways:
   (a) memory-mapped registers; (b) RoCC-style, with the core issuing custom instructions and the coprocessor reading
   and writing its scratchpads directly. The difference between (a) and (b) is the cost of issuing commands. (a)
   comes first; (b) is optional.
3. **Design, tool and process settings kept apart (from Hammer).** `asic/run_asic.sh` reads one design file (top
   module, file list, clock), so the same script runs the core with and without `dot4` and later the hls4ml
   coprocessor. This matters mainly for the energy comparison of several designs.

Not taken: Chisel, TileLink, the Rocket and BOOM cores, Linux, FireSim (the same idea as ZynqParrot, already taken),
Config mixins (the same as configurations as parameters, already taken) and Spike co-simulation (the golden model and
the retire comparison already do this).

## Ideas taken from ReaLLM and Chiplet Cloud

Reviewed on 2026-11-20. Both target LLM serving in the cloud, so only their methods apply here.

1. **From one measured block to a whole panoramic X-ray (from ReaLLM).** Only `head.0.block.3` can be measured, and a
   full U-Net does not fit on the Basys3. A per-layer cost model is calibrated on the measured block (one set of
   parameters each for the custom instructions, the coprocessor and hls4ml) and summed over the U-Net's layers, giving
   latency and energy per panoramic X-ray for each coupling point. These connect to the measured stage-2 time of the
   dental deployment pipeline. The dental project's analytic 64 x 64 array model is the starting point.
2. **One final metric and a small design-space sweep (from Chiplet Cloud).** The comparison reports cycles, area,
   Fmax and energy, but is judged on one metric, such as energy per panoramic X-ray or area x latency per X-ray. The
   cost model sweeps a few parameters (`dot4` width 4 or 8, the coprocessor's number of multipliers, the hls4ml reuse
   factor); measured points calibrate and check the model, and the other points are estimates and are marked as such.
   This answers which coupling point is best under a given area budget.
3. **Weights in on-chip SRAM, and 2:4 for capacity (untested idea).** Chiplet Cloud keeps all weights in on-chip
   SRAM, so there is no DRAM bandwidth limit (and, as I recall, stores them compressed to fit more; not checked yet).
   2:4 sparsity gave no speedup on the CPU or in hls4ml `io_stream`, but it may still shrink the weights enough for
   a DRAM-less edge chip. To check: the SRAM area for the INT8 weights of the dental U-Net's slim decoder, with and
   without 2:4 storage, from the SOC process's memory data.

Not taken: chiplet packaging, rack and server design, cloud serving, LLM-specific parts (KV cache, batching, token
generation) and cost in money (energy or latency per X-ray fits an edge medical device better).

## Ideas taken from Gemmini

Reviewed on 2026-11-20. Gemmini itself was an optional reference for the loosely-coupled end (dropped from Next steps on 2026-12-01); these
details shape the coprocessor of the coupling comparison and the cost model.

1. **Post-processing on the way out of the accumulator.** Gemmini's array only multiplies; scaling, ReLU and pooling
   are applied while results are moved out, without going back to the CPU. The coprocessor does requant (the dental
   fixed-point spec: 32-bit accumulator, 16-bit multiplier, one rounding) and ReLU on its read-out path. With `dot4`
   alone, requant takes 35% of the block, so leaving it to the core would hide the coprocessor's gain; the hls4ml
   design already folds it into a BatchNorm, so this also keeps the comparison fair.
2. **Two scratchpads.** 8-bit inputs and weights in one, 32-bit partial sums in an accumulator memory, each with its
   own address range in the register table.
3. **Tiling computed from the hardware parameters.** Gemmini's C library picks tile sizes from the array and
   scratchpad sizes (for example `tiled_conv_auto`). Here, one tiling function reads the hardware-parameter header
   generated from the register table and splits U-Net layers larger than the 8 KiB memory into tiles that fit. The
   per-layer cost model uses the same function, so estimated and measured runs tile the same way.
4. **Counting what is not accelerated.** Speeding up the matrix multiply makes the rest the bottleneck (as I recall,
   Gemmini added im2col and pooling hardware for this reason; not checked yet). The cost model and the comparison
   table include the parts that stay on the core, as the profiling already does (requant 35%, `max4` under 0.5%).
5. **A small parameterized systolic array (optional).** If the coprocessor is later hand-written, it can be a small
   weight-stationary array (for example 4 x 4) instead of the 3 x 3 line-buffer design, so the array size becomes a
   parameter of the design-space sweep and links to the dental project's 64 x 64 analytic model.
6. **Overlapping data movement and compute (later).** As I recall, Gemmini has separate load, store and execute
   controllers (not checked yet). The simplest version here is a double-buffered scratchpad, decided only after the
   first coprocessor shows how much data movement costs.

Not taken: Chipyard integration, TileLink DMA, virtual memory and the TLB, the ONNX Runtime port, Gemmini's Spike
functional model (the golden model does this).

## Ideas taken from FireSim

Reviewed on 2026-11-20. FireSim's main idea, target cycles that do not depend on the host, is already taken from
ZynqParrot (the gated cycle counter). Its on-FPGA instrumentation adds three ideas, built on the register table and
the UART bridge:

1. **A retire signature on the board (after TracerV).** TracerV streams the instruction trace out of the FPGA. The
   UART is too slow for a full trace, so the board instead folds every retired write-back value into a signature (for
   example a CRC) that is read out at the end and compared with the one the golden model computes. A bit-exact output
   does not prove that every instruction was right; the signature also catches errors that only appear on the FPGA,
   such as BRAM initialization or timing problems.
2. **Event counters (after AutoCounter).** Besides the cycle counter: `dot4` instructions executed, loads and
   stores, and cycles spent waiting on the bus handshake, each a row in the register table. The per-layer cost model is
   calibrated from these board counts instead of from golden-model estimates only.
3. **A DRAM latency model (after FASED, later).** A configurable delay in the bus transducer emulates weights held in
   DRAM, so the three coupling points can be compared with weights on chip and in DRAM, which links to the on-chip
   capacity question for 2:4. On the ZedBoard the delay can be checked against the real DDR3 (PS, HP ports).

Not taken: cloud FPGAs, Chisel / FIRRTL and the Golden Gate compiler (the core is SystemVerilog, and the gated clock
already does the decoupling), datacenter network simulation, Linux, FirePerf (the golden model already profiles
by phase).

## Ideas taken from PRGA and CGRAs

Reviewed on 2026-11-20.

- **PRGA: not taken.** The Basys3 already is an FPGA, so an FPGA fabric inside it adds nothing, and an embedded FPGA
  in the ASIC flow costs far more area than the accelerator it would host. It only marks the most flexible end of the
  reconfigurability range in related work.
- **Configurable processing elements (from CGRAs, optional).** The coprocessor's processing elements get a few modes
  set by configuration registers (multiply-accumulate, maximum, requant with ReLU), so one coprocessor runs
  convolution, pooling and requantization without separate hardware for each. The configuration registers are rows in
  the register table. This improves the "how much of the network runs without new hardware" column, and it is an
  optional variant next to the small systolic array.
- **A second axis for the comparison.** The coupling comparison then has two axes, how tightly the accelerator is
  coupled to the core and whether it can be reconfigured: the fixed hls4ml design, a fixed coprocessor, a
  configurable coprocessor and the custom instructions in the core. The question becomes how much flexibility pays
  off for edge inference on medical images.

Not taken: a full CGRA with its mapping compiler (scheduling and routing onto the array), which is research-level
work, and building or embedding any FPGA fabric.

## Ideas taken from OpenTitan

Reviewed on 2026-11-20. OpenTitan is a silicon root of trust, so none of its hardware applies; its engineering
methods do.

1. **A testplan and coverage, not only passing tests.** Every OpenTitan block has a testplan that maps features to
   tests, and coverage shows what was missed. Here, `docs/testplan.md` maps each instruction group, the `dot4` edge
   cases and every register in the register table to rv32ui, the random tests or `dot4-test`, and Verilator's
   `--coverage` reports line and toggle coverage of the core, listing what no test reaches.
2. **Formal checks through RVFI (via Ibex).** OpenTitan's Ibex core supports the RISC-V Formal Interface (RVFI) from
   YosysHQ's riscv-formal. The core's `retire_*` ports stay as they are; a wrapper maps internal signals to RVFI
   (including rs1 / rs2 values and memory address and masks), and riscv-formal with SymbiYosys checks the core
   against RV32I. How long the checks take on this core has to be tried. Random tests find bugs by sampling; formal
   checks cover every input within their bound, so the two complement each other.
3. **lowRISC's SystemVerilog style guide, with Verible.** New RTL follows its naming (`_i` / `_o` ports, `_d` / `_q`
   for the next and current value of a register), and `make format` and a Verible lint run next to the Verilator
   lint. Existing files are not renamed before the core is finished.
4. **Register descriptions in the style of reggen.** OpenTitan's reggen turns an hjson register description into
   SystemVerilog, a C header and documentation. reggen itself is tied to OpenTitan's TL-UL bus, so the register
   table here uses a similar hjson format and its own small script, which also writes a markdown register map for
   the README.

Not taken: the security blocks (cryptography, key management, side-channel countermeasures) and secure boot, the
TL-UL bus, the UVM environment (it needs a commercial simulator; the golden model and random tests cover this
project's scale), and Ibex as the core (it is a reference to read, next to HammerBlade's Vanilla-5).

## Ideas taken from Duet, DICE, MFSA and CacheFlex

Reviewed on 2026-11-20 from the papers' abstracts; the full papers are still to be read.

1. **One datapath for INT8 and INT4 (from MFSA).** MFSA's processing elements share one datapath across formats, with
   throughput growing as the width shrinks. Here, one dot-product unit runs both `dot4` (four u8 x s8 products) and
   `dot8` (eight u4 x s4 products) instead of two separate units, and the INT4 mode is a core-package parameter, so the
   area cost of adding it is measured directly. The golden-model `dot8` already exists (1.71x to 1.76x fewer
   instructions than the INT8 block), and the dental U-Net passes W4A8 quantization-aware training, so the condition
   set earlier for writing the `dot8` RTL is met. Block-scaled (MX-style) quantization of the dental model, compared
   with the current per-channel fixed point, is a later experiment.
2. **Communication first, then applications (from Duet).** Duet measures processor-accelerator latency and bandwidth
   with synthetic benchmarks before running applications. Here, a microbenchmark measures the core-to-coprocessor
   round trip (start to done) and the cost per transferred word with the event counters, so the gap between coupling
   points 2 and 3 splits into latency and bandwidth.
3. **Energy split by structure (from DICE).** DICE's gain comes from avoiding register-file accesses. The PrimePower
   measurement reports energy for the register file, the ALU / `dot4` unit and memory separately; a large
   register-file share is the measured case for an accumulating `dot4`, an internal accumulator or a coprocessor.
4. **One SRAM, two roles (from CacheFlex, later).** A partition register in the register table splits the 8 KiB data
   memory between core data and the coprocessor's scratchpad, so tiles can grow while the coprocessor runs.

Not taken: embedded FPGAs and coherent integration (Duet), GPUs, SIMT and the CGRA mapping compiler (DICE), floating
point formats and FP32 accumulation (MFSA; the dental model holds its accuracy in integer fixed point), out-of-order
pipelines and OS support (CacheFlex). CHIALU (an ALU generation and optimization library, A3 workshop 2026) has no
public abstract yet; if it is released, a generated unit could serve as a comparison point for the hand-written
`dot4`, which stays hand-written.

## Ideas taken from UT Austin work (SST, ELSA, ATB, HMix, CoMeFa, MAFAT, GEMM on AI-optimized FPGAs)

Reviewed on 2026-11-21 from the full papers (SST, ELSA, MAFAT, ATB, HMix, CoMeFa, the FCCM 2024 GEMM paper) and
from the ECE382M.20 SoC Design lectures (Gerstlauer, Lecture 10 "System Integration & Accelerator Interfacing";
McDermott, "HW Accelerators and Co-Processors", both Fall 2026). Some SST overhead numbers came from a summary of the
paper's later sections and are not checked word for word.

1. **A 2:4 processing element that skips zeros (from Systolic Sparse Tensor Slices, Taka et al., FPGA 2025).** The
   weights are the sparse operand: each group of four keeps its two non-zeros and a 2-bit index per non-zero (1.6x
   smaller than dense INT8). The dense activations reach each PE through a 4:1 multiplexer driven by the index, and
   the four activations stay in registers for two cycles, so a PE does one MAC per cycle and the array runs 2:4 at
   twice the dense rate. The slice is a 4 x 4 output-stationary array (INT8 multiply, INT32 accumulate), and a 2-bit
   `sparsity_level` input switches between dense, 2:4, 1:3 and 1:4 at run time. Here, the hand-written coprocessor
   copies this PE and the run-time switch, because the dental model's output head (`head.1`) must stay dense. SST's
   only CNN result (ConvNeXt-S) comes from an analytical model, so a measured CNN segmentation model on a board is
   new data rather than a repeat.
2. **A sparse dot-product instruction (idea from item 1, open question).** Six of the seven inner-loop instructions
   are address arithmetic and loads, so the question is whether 2:4 can cut data movement inside the core. One 2:4
   group (two s8 non-zeros and two 2-bit indices) takes 20 bits, so a 32-bit register holds only one group: an
   `sdot4 rd, rs1, rs2` with four u8 activations in `rs1` and one group in `rs2` stores weights 1.6x smaller but
   needs as many weight loads and instructions as `dot4`. Saving instructions needs two groups per instruction, for
   example four non-zero weights in one register and their indices in a third source register (R4-type) or a
   per-tile index register. The golden model measures both forms on `head.0.block.3` with the dental 2:4 mask,
   including the cost of unpacking indices, and compares them with `dot4` in instruction count; the RTL joins the
   shared INT8 / INT4 dot unit (item 1 of the Duet / MFSA section) only if the count drops.

   Measured on 2026-11-21 (golden model, branch `sparse-dot`, `make sparse-iss BLOCK_WEIGHTS=<layer.json>`): the
   real 2:4 weights of `head.0.block.3` from the dental model with 45 layers at 2:4 (seed 0, fold 0, first 8 of 32
   output channels, all 576 groups with exactly two non-zeros); random 2:4 weights give the same counts. All
   builds match the expected output. `sdot4` is `custom-0` funct3 3; `sidx` (funct3 4) loads an index register;
   `sdot8` is R4-type on `custom-1` and shifts the index register by 8 bits after each use (`sw/c/sdot.h`).

   | Build | Convolution | Whole block | Weight bytes |
   | --- | ---: | ---: | ---: |
   | `block_nn` (dense `dot4`) | 76,261 | 78,504 | 2,304 |
   | `block_sa` (`sdot4`, one group per instruction) | 76,261 | 78,504 | 2,304 |
   | `block_sb` (`sidx` + `sdot8`, two groups per instruction) | 55,426 | 57,671 | 1,440 |
   | `block_rb` (dense `dot4`, 2 x 4 register block, no new hardware) | 31,080 | 33,325 | 2,304 |

   `sdot4` changes nothing, as predicted. The `sdot8` inner loop is 8 instructions for 8 input channels (three
   loads, `sdot8`, the add, two address increments, the branch) against 14 for two `dot4` iterations, but the
   convolution drops only 1.38x: with CIN 32 each 3 x 3 position runs four `sdot8` and one `sidx`, and the outer
   loops stay. Register blocking without any new hardware is still 1.78x fewer instructions than `sdot8`. The two
   do not combine freely: one index register serves one output channel at a time, so a register-blocked `sdot8`
   can reuse weights across pixels but not across output channels (each channel has its own indices). So 2:4 in
   the core buys 1.6x smaller weights and at most 1.38x fewer instructions, at the cost of a third register read
   port and index state the core must save; the measured case for skipping zeros stays with the coprocessor
   (item 1).
3. **One N:M level per layer (from ELSA, Huang et al., CVPRW 2024).** ELSA picks each layer's sparsity from the set
   the accelerator supports ({1:4, 2:4, 4:4}); DeiT-B goes from 17.6 to 6.0 GFLOPs at 81.8% to 81.4% accuracy, against
   9.2 GFLOPs at 81.6% for uniform 2:4. Here, the coprocessor supports the same three levels, and the dental project
   measures each layer's sensitivity to 1:4 on the CV folds (planned in `~/YOLOv8/EXPERIMENTS.md`, to-do list). It
   is an input to the design space, not a deployment change.
   Done on 2026-11-21 (`nm_sensitivity.py`, seed 0, CV only, no fine-tuning): 15 of 45 layers alone lose at most
   0.5 points of hit rate and 0.005 mf Dice at 1:4, but they are small encoder layers (18.6% of the dense MACs),
   while the largest decoder and head layers lose 0.02 to 0.045 mf Dice; switching the 15 together loses 8.6
   points of hit rate (CI -11.1 to -5.9) for 9.2% fewer effective MACs. Per-layer sensitivities do not add up.
   With fine-tuning the picture changes (`nm_followup.py`, same budget as the 2:4 model: 15 epochs, lr 3e-5,
   criteria set before the run): all 45 layers at 1:4 recover to -0.18 points of hit rate (CI -1.61 to +1.43) and
   -0.010 mf Dice for 48.5% fewer effective MACs, passing (these changes are against the 2:4 model, 20.77 to
   10.7 G; against the dense model's 40.91 G the cut is about 74%); the 15 tolerant layers alone end at -1.07
   points (CI -2.33 to +0.18), just failing, which looks like single-seed noise. So a no-fine-tuning scan does not
   predict the fine-tuned result, and 1:4 has seed-0 FP32 support: the coprocessor keeps the dense, 2:4 and 1:4
   modes of item 1 (1:4 halves the effective MACs again on the same processing elements). 1:4 with INT8 QAT, over
   five seeds (2026-11-21, `run_nm14_int8.sh`, criterion set before the run), matches dense INT8 on the CV folds:
   -0.04 points of hit rate (CI -0.88 to +0.81) and -0.005 mf Dice (CI -0.011 to +0.001); against 2:4 with INT8 it is -0.54
   points (CI -1.25 to +0.18). In the analytical accelerator model (`accel_lowbit.py`, R34/512 five folds, 1 MB
   SRAM, 12.8 GB/s) a 64 x 64 array takes 140 / 80 / 59 ms for dense / 2:4 / 1:4 at 1.00 / 0.62 / 0.44 of the INT8
   energy; at 4 GB/s it is memory-bound (217 / 188 / 171 ms), so on a board with slow DRAM 1:4 buys little time
   over 2:4. 2:4 stays the main candidate (its integer and fixed-point paths are already checked); 1:4 is a
   run-time mode of the same array. Updated on 2026-11-22 for the deployed configuration (`accel_deploy.py
   --tiling v2`: slim decoder, INT8 cascade with 2.58 models per ROI on average, skips and residuals tracked per
   layer, the corrected tiling below): 45 / 27 / 19 ms at 12.8 GB/s and 68 / 60 / 53 ms at 4 GB/s, and INT8 + 2:4
   uses 0.19 of the main model's INT8 energy. The model was then cross-checked against Timeloop and Sparseloop on
   four layers (criteria set before each run): the first tiling never underestimated DRAM traffic but overestimated
   a layer whose 885 KB of weights nearly fill the 1 MB SRAM by 82% (it tried only power-of-two tiles and reloaded
   both inputs and weights); the corrected tiling is within 0.93-0.99 of Timeloop's minimum on all four layers, also
   with the array held at full speed. For 2:4, weight traffic agrees within 3% and the cycle ratio (0.50) matches
   on two of three layers; on the third the model rounds 4.5 array passes up to 5, which the hardware has to do.
   Energy constants are not checked externally.
4. **Tiles sized by a memory predictor (from MAFAT, Farley and Gerstlauer, IESS 2022).** MAFAT predicts a tile's
   memory as scratch + output + 2 x input and searches fusing cuts and tile counts until the prediction fits the
   limit; on a Raspberry Pi 3 with 16 MB it is 2.78x faster than the untiled run and within 6% of the best measured
   setting. Here, the same predictor picks the tiles for the one-layer board run in December (Nexys A7, 32 KiB data
   memory, a 512 x 512 layer), so tile sizes are computed before the run rather than found by trial on the board.
   Done on 2026-11-21 (branch `tile-plan`, `sw/tile_plan.py`): the predictor is the memory `block.c` allocates for
   one tile plus a fixed part (code, stack) measured from six builds of `block_rb` (at most 1,056 B); predictions
   matched the linked programs within 20 B (8 x 16 x 16: 22,844 B exactly; 16 x 16 x 16 predicted 38,716 B, the
   link overflowed 32 KiB by 5,952 B, i.e. 38,720 B). Golden-model instructions per tile fit 259 per output (fit
   error 0.5%), so on `block_rb` the tile shape changes the data moved, not the compute. For `head.0.block.3`
   (512 x 512, CIN 32, COUT 32) in 32 KiB, the largest tile with all 32 output channels is 8 x 8 x 32 (25,040 B,
   passes); the shape that moves least data for the whole layer is 8 x 16 x 16 (4,096 tiles, 45 MB between host
   and board against 54 MB for 8 x 8 x 32), 2.17 G instructions in all, about 43 s at an assumed 50 MHz. At
   115,200 baud, 45 MB is over an hour of UART traffic, which confirms that the whole layer belongs on the ZedBoard.
   Later, on the ZedBoard, consecutive layers are fused to keep intermediate maps out of DDR3. MAFAT was tested only
   on YOLOv2; the U-Net adds skip connections whose encoder maps must stay alive until the decoder uses them, which
   MAFAT does not model.
5. **INT32 partial sums, one requantization (from HMix, Shyam, Nag and John, CF 2026).** HMix is a 16 x 16
   output-stationary INT8 systolic array on a ZCU106. Its partial sums stay at 32 bits in BRAM until the whole
   reduction is done, the previous layer's output is added into the partial sum (the residual), and only then is the
   result requantized to INT8. This is the dental fixed-point rule decided on 2026-11-11 (bias and residual additions
   keep 8 extra fractional bits, rounded once), so the coprocessor requantizes once, when results drain. Its results
   table (device, precision, frequency, BRAM / DSP / LUT / FF, FPS, FPS/W, FPS/DSP) is the model for this project's
   coprocessor table.
6. **Buffer sizes from an analytical model (from Asymmetric Tile Buffering, DAC 2026, and the FCCM 2024 GEMM
   paper).** ATB models an output-stationary tile's arithmetic intensity as AI = 2 / (a/T_N + b/T_MC + c/K) under the
   buffer limit (2a/rho)·T_MC·T_K + 2b·T_K·T_N + c·T_MC·T_N <= S, with a kernel-switch cost (about 50 cycles), and
   takes performance as min(AI x bandwidth, core efficiency x peak). With INT8 inputs and INT32 outputs (a = b = 1,
   c = 4 bytes), the output buffer dominates, which favours output stationary. The FCCM 2024 paper (Taka, Gourounas,
   Gerstlauer, Marculescu, Arora) found that Vitis HLS's automatic buffer mapping used 133% of the URAM and failed
   place and route, and fixed it with an analytical model of tile sizes and BRAM / URAM mapping that matched exactly.
   Here, the per-layer cost model takes ATB's form, and the coprocessor's tile sizes and BRAM mapping are computed
   from it before the RTL is written. The coprocessor's dataflow (weight or output stationary) is chosen with this
   model instead of being fixed in advance.
7. **Energy split into compute and data movement (from CoMeFa, Arora et al., FCCM 2022).** CoMeFa adds bit-serial
   processing elements inside BRAMs; its energy model credits the savings to data movement that no longer happens.
   Here, the PrimePower split in item 3 of the Duet / DICE section adds bytes moved per layer, so energy can be
   divided into arithmetic and data movement. CoMeFa itself needs a modified FPGA BRAM, so it is not built; at most
   it is a modelled point in the coupling comparison.
8. **Coupling levels and the offload test (from ECE382M.20 Lecture 10 and the accelerators lecture).** The course
   lists four couplings: a bus-slave accelerator the CPU copies data into; a bus slave fed by a DMA controller; a
   bus-mastering accelerator with its own DMA; and a cache-coherent accelerator (Zynq ACP). Offloading pays when
   n(t_CPU - (t_in + t_exec + t_out)) > 0. ACP suits medium-grain tasks, not instruction-level ones. Polling has the
   lowest latency; interrupts suit coarse tasks, and measured Linux interrupt latency on a Cortex-A9 reached 43 ms
   under heavy load. Here, coupling point 2 starts as a bus slave with AXI-Lite control registers (start / done,
   polled) and becomes bus mastering (AXI HP to DDR3) for whole layers; the host program runs bare metal with
   polling, so the measured t_in and t_out (the Duet-style microbenchmark) are not mixed with OS noise. The course's
   hardware abstraction layer, where the same C function call runs the software kernel or the accelerator, is the
   shape of the shared host program planned for 2/20, and double buffering overlaps transfers with compute.

Not taken: Versal AI Engines and Stratix 10 NX tensor blocks (FCCM 2024), the supernet and evolutionary search
(ELSA; a per-layer sensitivity scan is enough for one model), modified BRAMs (CoMeFa), the 1:3 level (SST), and
Linux kernel drivers and device trees (Lecture 10; bare metal first).

## Ideas taken from ASU work (SAFER, PIM vs FPGA, HISIM, CoMeFa, FPGA-for-DL survey)

Reviewed on 2026-11-27. Read in full: SAFER (Sridharan, ..., Jeff Zhang, Seo, Fan, ESSERC 2025; NSF PAR author
copy, figures and tables not extracted), the PIM-vs-FPGA study (Kochar, Ekiert, Najafi, Fan, Angizi, GLSVLSI 2023;
NSF PAR) and SST (arXiv 2502.03763). Read in part: CoMeFa (architecture and results), HISIM (Wang, ..., Jeff Zhang,
Chakrabarti, Ogras, Cao, IEEE TCAD 2025; NSF PAR author copy, validation and design-space sections) and the
FPGA-for-DL survey (Boutros, Arora, Betz, arXiv 2404.10076 v1, passages on sparsity, bandwidth and inference styles
only). Items already taken from SST and CoMeFa are in the UT Austin section and are not repeated.

1. **The core moves data, the array does the MACs (from SAFER).** SAFER is four in-SRAM sparse MAC cores (28 nm,
   0.95 mm^2) next to a custom 32-bit single-cycle RV32IM core. The core does no MACs: extra load / store
   instructions compute addresses and unicast or multicast weights, inputs and outputs between the input buffers
   (0.5 KB per core), the two 1 KB output buffers and the CIM arrays; global status registers report each core's
   state; FP8 and INT32 vector additions in the core sum the partial results of matrices larger than one array. Each
   compute column also has a backup SRAM (64 weights) so the next weights load while the current ones compute.
   Here, this is the division of work for coupling point 2: six of the seven `dot4` inner-loop instructions are
   address arithmetic and loads, so the core's new instructions should move data into the coprocessor's buffers
   (one word, or one word to several PE rows) and add INT32 partial sums when the reduction is split across tiles,
   with status polled from a register, while the array does the MACs. It is measured against `dot4` and
   `block_rb` on the same block, in instructions issued by the core and in cycles. The backup weight buffer is the
   double buffering already planned (item 8 of the UT Austin section).
2. **Sparsity for capacity, measured on silicon (from SAFER).** SAFER stores only the non-zero weights and one
   index each (index width set by the largest M supported) and streams all M inputs for every row regardless of N,
   so the cycle count is normalized to M: N:M saves storage, not time. With 1:16, ResNet-18 (CIFAR-100, about 11 M
   parameters) needs 91 macros, 15.5x fewer, and the paper's figure of merit is TOPS/W/mm^2 x weights per byte.
   Here, this is measured support for item 3 of the ReaLLM / Chiplet Cloud section. The coupling table gets a
   weight-footprint column with the indices counted (INT8 2:4 is 0.625 of dense, 1:4 is 0.3125), and the final
   metric may include it, since on the Nexys A7 the weights of a layer compete with activations for BRAM.
3. **Activation bandwidth sets the 2:4 ceiling (from SST, detail not in the UT Austin section).** In 2:4 mode each
   SST processing element loads four activations at once and keeps them for two cycles, so it reads activations at
   twice the dense rate; the sparse modes need four activation banks instead of one, and a sparse weight bank is 40
   bits wide instead of 32 (data plus indices). The paper's measurement of AMD Versal AIE-ML, which supports 2:4 in
   hardware, shows what happens without that bandwidth: utilization falls from over 90% (dense) to 51.6% at 2:4,
   and a 64^3 INT8 GEMM gets only 13% faster (4.5% in bf16), which the authors attribute to vector load / store
   bandwidth. Here: (a) check that the dental analytical model (`accel_deploy.py`) and the Sparseloop
   architecture used in the cross-check charge 2:4 for the doubled on-chip activation reads, not only the DRAM
   traffic; (b) the coprocessor's activation buffer is banked for M/N times the dense read rate; (c) the AIE-ML
   result is outside evidence that the missing CPU speedup is a bandwidth effect, and the README can cite it.

   Done on 2026-11-27 for (a) (dental `accel_onchip_bw.py`, commit `b897bdb`, prediction written first): the
   model charged the 4/N activation reads in energy only, and per-tile cycles assumed the global buffer delivers
   them at any rate; the Sparseloop GlobalBuffer had no bandwidth either, so the matching 2:4 cycle ratio (0.500)
   did not test it. With a read limit of B bytes per cycle (as a multiple of the dense need), the deployed model
   (64 x 64, 1 MB, 12.8 GB/s, per ROI) gives: dense INT8 45.3 ms at every B; INT8 2:4 42.1 / 26.9 / 26.9 / 26.9 ms
   at B = 1x / 2x / 4x / unlimited (1.08x over dense at 1x, 1.68x from 2x on); INT8 1:4 45.9 / 25.8 / 19.2 / 19.2 ms.
   The prediction that 2:4 gains at most 5% at 1x failed narrowly (1.08x; the extra 3% is the array fill saved by
   half as many tiles and the smaller weight traffic). So the coprocessor's activation buffer needs 4/N times the
   dense read width (two banks for 2:4, four for 1:4), as SST builds it; at 4 GB/s DRAM still dominates.
4. **Calibrate on one layer, report the error on others (from HISIM).** HISIM calibrates one constant (the
   latency of the crossbars mapped to VGG16's first layer) to measured data and then predicts the first seven
   layers of VGG16 and MobileNet within 5.3%; its systolic-array model is calibrated with Scale-Sim and 28 nm
   synthesis, its network model with BookSim, with a plot of model error against evaluation speed; it evaluates
   672 configurations in 48.8 s, 10^4 to 10^6 times faster than the simulators it replaces. Its authors plan a CPU
   model calibrated on RISC-V silicon. Here, the one-layer board run calibrates the per-layer cost model on
   `decoders.3.block.3` and checks it on a second layer of a different shape that is measured but not used for
   fitting, reporting that held-out error; the Timeloop cross-check table gets a column for model run time.

   Chosen on 2026-11-27: the held-out layer is `decoders.3.block.0` (96 -> 32 channels, 256 x 256, 1.81 G MACs, the
   deployed U-Net's largest layer): same output size as `decoders.3.block.3`, three times the reduction length, so it
   tests how the model scales with CIN. On the Nexys A7 (32 KiB) the tile that moves least data is 8 x 8 x 16 (2,048
   tiles, 48.8 MB, 1.56 G golden-model instructions); with all 32 output channels only 2 x 2 x 32 fits. A golden-model
   preview of the check (criterion set first: within 10% on every shape): the instruction fit calibrated at CIN 32
   (`build/tile_plan_cal.json`), scaled by CIN, predicts the six CIN 96 calibration shapes 4.4% to 5.8% high, so it
   passes, but the bias is systematic: part of the cost per output does not grow with CIN (loop overhead per 3 x 3
   position). Fitted on both, instructions per output = 15.2 + 7.62 x CIN, and the board model takes that form. The
   CIN 96 fit is kept in `build/tile_plan_cal_cin96.json`; `build/tile_plan_cal.json` stays at CIN 32 for the
   December run. Its fold-0 weights were exported the same day (`sw/export_layer.py --conv decoders.3.block.0 --bn
   decoders.3.block.1`, `build/unet/slim_d3b0_fold0_c{8,16,32}.json`, not in git; re-exporting `decoders.3.block.3`
   gave a file identical to the existing one, so it is the same checkpoint). On the 8 x 8 x 16 tile with these
   weights `block_mul`, `block_dot4`, `block_nn` and `block_rb` pass on the golden model; `block_rb` runs 760,797
   instructions, against 762,137 predicted by the CIN 96 fit (+0.2%) and +4.6% by the CIN 32 fit scaled by CIN.
   `block_ref` did not finish within 80 M instructions (it spends them in `__mulsi3`) and was not run further.
5. **One measurement boundary for every point (from the PIM-vs-FPGA study, as a warning).** The study compares a
   65 nm 16 kb processing-in-SRAM macro (power estimated for the macro), a PYNQ-Z2 running FINN (XC7Z020, the
   ZedBoard's device; power from a USB meter on the whole board, unused parts included) and an RTX A2000 (power
   halved, then scaled by weight x input bits), and reports 64-160x speedup and up to 228x img/s/W for PIM over the
   FPGA. The three are measured inside different boundaries, so the ratios mix architecture with accounting. Here,
   the coupling points use one boundary: the same layer and INT8 weights, cycles from the same counters, power from
   the same source (Vivado power report or one on-board measurement, stated as core-only or whole-board), and any
   estimated number is marked. FINN's numbers on the XC7Z020 are context only (1- and 2-bit networks, CIFAR-10).
6. **Split the MACs between unit types (from CoMeFa).** CoMeFa partitions GEMV and FIR between DSPs and in-BRAM
   compute: speedup rises with the share given to the BRAMs up to a point, after which loading, unloading and
   bit-serial latency dominate, and the best split differs per application. The DRAM-bound benchmark gains nothing.
   Bit-serial multiplication takes n^2 + 3n - 2 cycles (86 for INT8), so the peak MAC gain falls from 2x at INT4 to
   1.7x at INT8. Here, hls4ml at reuse factor 32 uses all 240 DSPs of the Nexys A7, so the hand-written array maps
   part of its multipliers to LUTs and sweeps the DSP / LUT split for LUTs, Fmax and cycles. Bit-serial compute is
   revisited only for INT4 (W4A8 passed in the dental project).
7. **Name the coupling points by inference style (from the survey).** The survey separates spatial, layer-pipelined
   generators (HPIPE, fpgaConvNet, DNNBuilder, FINN), which build one module per layer, from temporal overlays, a PE
   array driven by instructions, which compile a new model in seconds instead of a bitstream in hours. HPIPE skips
   unstructured zero weights with a soft-logic gather network mapped onto the Stratix 10 NX tensor block's vector
   mode (1.9x over DSPs). The survey names data movement from BRAM to compute (routing, congestion, power), not
   BRAM bandwidth itself, as the bottleneck on the fabric. Here, the README's coupling table labels hls4ml
   `io_stream` as spatial and the core plus array as a temporal overlay, which explains why the spatial point
   covers one layer per bitstream and the overlay can run the whole U-Net.

Not taken: in-SRAM and ReRAM compute-in-memory circuits (they need a tape-out), the FP8 fused dot product (the
dental model is INT8), changes to the FPGA's own blocks (SST, CoMeFa; they need VTR, not a board), and HISIM's
2.5D / 3D, network-on-package and thermal models (one chip here).

## Ideas taken from UT Dallas work (Schaefer, Bhatia, Ibrahim)

Reviewed on 2026-11-27 for the UT Dallas SOP. Read in full: Wan, ..., Ibrahim, ..., Raychowdhury, "Towards Efficient
Neuro-Symbolic AI: From Workload Characterization to Hardware Architecture" (IEEE TCASAI 2024, arXiv 2409.13153;
the outlook and conclusion only as a summary). Schaefer's DARClab papers (DAC 2024 "Finding Bugs in RTL Descriptions:
High-Level Synthesis to the Rescue", TODAES "From High-Level Synthesis Lite to High-Level Synthesis Full", TCAD 2023
"Fast and Inexpensive HLS Design Space Exploration: Machine Learning to the Rescue", GLSVLSI 2025 multi-level
predictive models for HLS estimates, DAC 2025 ADVISOR) and Bhatia's papers (TUFFC 2025 FPGA-accelerated CNN
reconstruction for sparse-array ultrasound; Integration 2023 ML-based HLS design-space exploration with Schaefer;
ISQED 2022 post-route quality-of-results prediction for HLS) are behind ACM / IEEE paywalls with no author copies, so
they are taken from titles, abstracts and the lab pages only.

1. **HLS estimates are not implementation numbers (from Schaefer's and Bhatia's HLS estimation work).** Both groups
   predict post-synthesis or post-route results from HLS reports because the HLS estimate itself is unreliable.
   Measured here on 2026-11-27 (`hls/hls_est_vs_vivado.py` on branch `hls4ml`, commit `0fa19f7`; table in
   `docs/hls4ml-baseline.md` there): over 22 Vitis HLS 2020.2 projects, Vivado / HLS is 0.47 for LUT (0.35 to 0.91)
   and 0.54 for FF; with automatic multipliers HLS underestimates DSPs by 1.33x to 2.50x on the whole layer; and for
   the ZedBoard part the LUT order of rf 32 / 72 / 144 differs between HLS and Vivado. Here, every hls4ml point in
   the coupling table and in the reuse-factor choice (3/27) uses synthesized numbers; HLS estimates are used at most
   to prune a sweep before synthesis, never as results.
2. **The HLS tool is part of what is verified (from Schaefer's work on HLS tool limits and bugs).** His group treats
   HLS tools as something to test and work around, not trust. Here this was learned the hard way (2025.2.1 `io_stream`
   RTL is wrong while C simulation is right, 2026-11-21). The project keeps the rule that every HLS design is checked
   bit-exact in RTL co-simulation, and adds one task for 3/27: shrink the 2025.2.1 failure to the smallest layer and
   reuse factor that still reproduce it, so it can be reported to hls4ml or AMD and the tool version decision has a
   documented reason.
3. **A small reuse-factor sweep, synthesized (from the HLS design-space exploration work).** Only rf 32, 72 and 144
   were built for the whole layer. Before 3/27, a sweep of more reuse factors (HLS only, minutes each) picks the
   points on the LUT / DSP / latency front, and only those are synthesized in parallel on SOC; the front, not one
   point, goes into the comparison with the hand-written array.
4. **A medical U-Net on an FPGA as a reference point (from Bhatia, TUFFC 2025; abstract only).** A lightweight U-Net
   (about 222,600 parameters) reconstructs missing ultrasound channels on an FPGA in about 221 ms per frame at about
   0.918 W (32 channels; PSNR above 18 dB, SSIM above 0.5). Here, it is a related-work row: the dental slim U-Net is
   reported in the same units (time per image, watts, joules per image) once board numbers exist, and the
   difference in model size and accuracy requirement is stated rather than compared as one number.
5. **Profiling in a fixed taxonomy, with kernel counters (from Wan, ..., Ibrahim, TCASAI 2024).** The paper sorts
   operators into six categories (convolution, MatMul, element-wise, data transformation, data movement, other),
   places them on a roofline, and backs the memory-bound claim with Nsight Compute counters per kernel: the symbolic
   kernels run at 2-3% compute throughput and 4-6% ALU use with 78-91% of DRAM bandwidth, against 93-95% compute
   throughput for the neural kernels (GEMM, ReLU); host-to-device transfers are about half of the latency. Here, the dental GPU profiling
   (memory-bound BatchNorm / ReLU at about 44% of U-Net time before fusion; inference about one fifth of the
   pipeline) gets the same Nsight Compute counters for one convolution and one fused element-wise kernel, and the
   host-device copy time, so the memory-bound claim rests on counters and not only on the roofline. It needs the
   server GPU alone (dental project rule); not scheduled.
6. **Every hardware feature traced to a measurement (from the same paper's Table V, which maps each accelerator
   feature to a profiling recommendation).** Done on 2026-11-27 for this project (golden-model and analytical-model
   numbers, as labeled):

   | Feature | Measured reason | Where |
   | --- | --- | --- |
   | `dot4` (packed INT8 dot product) | convolution 3.5x fewer instructions than RV32IM | README, U-Net block benchmark |
   | register blocking before new hardware | `block_rb` 33,325 vs `block_nn` 78,504 instructions (2.4x), no hardware | UT Austin section, item 2 |
   | no 2:4 instruction in the core | `sdot8` at most 1.38x, needs a third read port | UT Austin section, item 2 |
   | coprocessor core moves data, array does MACs | 6 of the 7 `dot4` inner-loop instructions are address arithmetic and loads | ASU section, item 1 |
   | 2:4 processing elements in the coprocessor | analytical model 1.68x over dense INT8 at 12.8 GB/s (1.13x at 4 GB/s) | ASU section, item 3 |
   | activation buffer banked 4/N wide | 1.08x for 2:4 with a dense-width buffer | ASU section, item 3 |
   | whole layers on the ZedBoard (DDR3) | 45 MB per layer over UART is over an hour | UT Austin section, item 4 |
   | hls4ml points from synthesis, not HLS | LUT estimate 2x high, DSP up to 2.5x low | item 1 above |

   The README's coupling section gets this table when the coprocessor exists; until then it lives here.
7. **Several pipeline stages per cycle cost power (from the same paper's SOPC / MOPC control).** Running several
   stages per cycle was 1.8x to 2.3x faster at 44% to 57% more power. Here, the single-cycle versus two-cycle `dot4`
   question in the pipelined core (Next steps) is answered in time per block and in energy per block, not in Fmax
   alone.

Not taken: neuro-symbolic and vector-symbolic hardware, approximate computing (the dental model is accuracy-strict),
HLS IP protection and redaction, and the ultrasound reconstruction itself.

## Ideas taken from NC State work (Rotenberg, Franzon, Schabel)

Reviewed on 2026-11-28 for the NC State SOP. Read in full: Kumar, ..., Rotenberg, "Post-Fabrication
Microarchitecture" (MICRO-54, 2021); Srinivasan, ..., Schabel, ..., Rotenberg, Davis, Franzon, "H3 (Heterogeneity in
3D): A Logic-on-logic 3D-stacked Heterogeneous Multi-core Processor" (ICCD 2017); Ku, Forbes, Basu Roy Chowdhury,
Rotenberg, "A Case for Standard-Cell Based RAMs in Highly-Ported Superscalar Processor Structures" (ISQED 2018);
Kurshan, Franzon, "Towards 3D AI Hardware: Fine-Grain Hardware Characterization of 3D Stacks for Heterogeneous System
Integration & AI Systems" (arXiv, IEEE 3DIC 2024); and Schabel's PhD thesis (advisor Franzon), "Design of an
Application-specific Instruction Set Processor for the Sparse Neural Network Design Space" (NC State, 2018; all
eight chapters). Rotenberg's HPCA 2025 helper-thread paper was read and is not used (it targets hard-to-predict
loops in a superscalar core). Note on the thesis: its "sparse neural networks" are Sparsey and HTM (sparse
distributed codes), not weight-pruned DNNs, so its sparsity results do not carry over to 2:4; its method does.

From Rotenberg and the H3 / standard-cell RAM papers:

1. **A data-supply agent next to the core (from PFM's Load Agent).** PFM keeps the core running the original
   program and lets a component in a reconfigurable fabric issue loads and prefetches through a Load Agent on the
   core's load / store lane, with queues in both directions and a 64-entry missed-load buffer. This is the checked
   version of item 3 of the OpenPiton section (which relied on my memory of MAPLE): a unit that fetches the next
   `dot4` operands ahead of time, through queues, without changing the instruction stream. Still an untested idea for
   after the pipelined core; it is compared with the accumulating `dot4` and post-increment loads.
2. **Size a slower attached unit by width times clock ratio (from PFM's `clkC_wW` sweep).** The fabric runs slower
   than the core; at one quarter of the core clock, width 1 makes the core slower than without the component, while
   widths 2, 3 and 4 give 99%, 155% and 163% more IPC. Here, the coprocessor on the ZedBoard PL will run slower than
   the ARM host and its DDR3, so its buffer and processing-element widths are chosen from the needed bandwidth
   (bytes per cycle of the core or the DDR3, times the clock ratio), and the analytical model gets the clock ratio as
   a parameter instead of assuming one clock.
3. **A watchdog and a disable switch on the attached unit (from PFM's Fetch Agent).** A bug in the custom component
   can stall the core forever while it waits for a result; PFM adds a watchdog timer and a "chicken switch" that
   turns the component off (or, alternatively, does not wait and drops late results). Here, the `dot4` valid / ready
   interface and later the coprocessor get a cycle counter that raises an error flag when a request is not answered
   within a set number of cycles, and a control bit that disables the unit so the software path (plain RV32I
   multiply-accumulate) runs instead. The board test can then tell a hung unit from a hung core.
4. **Power from real switching activity (from PFM's FPGA results).** PFM's power numbers use switching activity
   from post-place-and-route simulation driven by packets from its simulator, not default toggle rates. Here, every
   PrimePower energy number (energy per MAC, energy per block) uses a VCD / SAIF from simulating the real U-Net block
   with real weights, and the Vivado power estimate on the board uses the same simulation's SAIF; numbers with
   default activity are labeled as such.
5. **A frequency-independent power metric (from H3's Cdyn = current / (voltage x frequency)).** H3 compares its
   one-wide and two-wide cores by Cdyn, which does not depend on the clock used for the test (the chip was measured at
   10 MHz). Here, designs at different Fmax (single-cycle vs 5-stage core, single-cycle vs two-cycle `dot4`) are
   compared by energy per block and by power divided by clock (energy per cycle), so a lower Fmax does not look like
   a power saving.
6. **Separate setup cost from transfer cost (from H3's migration measurements).** Moving a thread between the
   stacked cores takes about 100 cycles on average and about 160 for all 34 registers, and most of it is pipeline
   refill and the suspend / resume routines, not the register transfer. Here, the coupling comparison reports the
   offload cost of points 1 and 2 split into control (register writes, start, waiting for done) and data movement
   (bytes in and out), so it shows which part makes the coprocessor worth it or not for one block.
7. **A mux in the core's memory path is not free (from H3's cache-core decoupling).** Two muxes on the D-cache hit
   path lengthened the address and data sub-paths by 17% and 7%. Here, when the coprocessor's scratchpad gets a port
   that the core can also read and write, the core's load path is timed before and after (Vivado and the ASIC flow),
   and the Fmax cost goes into the coupling table next to the cycle savings.
8. **Register files as standard cells with per-row clock gating (from the ISQED 2018 paper).** A 16-read / 8-write,
   128-entry register file built from flip-flops and muxes was 13% larger, used 4% more power and was 35% faster than
   the full-custom compiler's; clock-gating each row saved area and power but cost cycle time until a custom mux cell
   was added. Here, the ASIC flow already builds the register file from flip-flops; it is run with and without clock
   gating (one synthesis option) and the register-file share of area and power is reported, which also prices the
   third read port that `sdot8` would need (UT Austin section, item 2).

From Franzon's group (the 3DIC 2024 paper and Schabel's thesis):

9. **Re-profile after each acceleration step (from the thesis, chapters 5 and 6).** Every acceleration step in the
   thesis comes with a new profile that shows the next bottleneck: Sparsey's weight summation was about 84% of the
   time, a processor-in-memory unit per lane made that step 66x faster, and the table then shows what dominates
   next; for HTM, phases 12 to 17 were 96.6% of the time. Here, the U-Net block results become one table with a row
   per step (RV32I, + `dot4`, + register blocking, + accumulating `dot4` / post-increment loads, + coprocessor), each
   with its instruction or cycle breakdown (multiply-accumulate, address arithmetic, loads, stores, control), so the
   reader sees why each next step was taken. First version done on 2026-11-28 with `make block-mix` (`sw/iss.py
   --mix`, golden model; the default block: 3x3 convolution on a 4 x 4 output tile, CIN 32, COUT 8, random weights,
   then requantization and 2x2 max pooling). Convolution phase only, instructions per class:

   | Step | Convolution instructions | mac | alu | load | store | control | Whole block |
   | --- | --- | --- | --- | --- | --- | --- | --- |
   | `block_ref` (RV32I, products through `__mulsi3`) | 4,478,152 | 0 | 64.5% | 1.7% | 0.0% | 33.8% | 4,522,233 |
   | `block_mul` (RV32IM, baseline only) | 269,797 | 13.7% | 44.6% | 27.4% | 0.1% | 14.3% | 276,559 |
   | `block_dot4` (+ `dot4`) | 76,261 | 12.1% | 49.1% | 24.4% | 0.2% | 14.3% | 120,342 |
   | `block_nn` (+ `requant`, `max4`) | 76,261 | 12.1% | 49.1% | 24.4% | 0.2% | 14.3% | 78,504 |
   | `block_rb` (+ 2 x 4 register blocking, software only) | 31,080 | 29.7% | 41.8% | 23.2% | 1.0% | 4.4% | 33,325 |

   mac = instructions that multiply (`dot4`, MUL); alu = all other integer instructions, here mostly address and loop
   arithmetic (in `block_ref` also the shift-and-add of `__mulsi3`, counted toward `conv`). What the rows show: with
   `dot4` only about 1 in 8 convolution instructions multiplies and three quarters are alu and loads; after `dot4`,
   the next cost is the requantization phase (42,678 of 120,342 instructions in `block_dot4`), which `requant`
   removes; after that, register blocking cuts the convolution's loads 2.6x and its control 7.9x without hardware,
   and still 70% of its instructions do not multiply, which is the case for the coprocessor. The rows for the
   accumulating `dot4` / post-increment loads and the coprocessor are added when they exist; on the core the same
   table gets cycles.
10. **Energy from access counts times energy per access, and ideal memory labeled (from the thesis, chapter 5).** The
    thesis estimates energy from counts of memory accesses times an energy per access, and its largest speedups
    (21.8x over a K20c GPU) assume an ideal single-cycle SRAM of unlimited size; counting memory, instruction fetch
    alone is about 400 mW at 65 nm, roughly half of the power. Here, a first energy estimate per block is
    instruction fetches, data-memory accesses and `dot4` operations times their energy from the ASIC flow, which
    shows how much of the energy is instruction fetch, the overhead a coprocessor removes. Results of the analytical
    accelerator model that assume an ideal on-chip buffer are labeled so; the bandwidth-limited results (ASU section,
    item 3) are the ones quoted.
11. **Configure once, start many times (from the thesis, chapter 7, and its accelerator interface).** The SIMD
    processor hands an accelerator start addresses and loop counts and waits for it to give control back. The
    reconfigurable version (M-PIM) first reconfigured on every call, 100 to 150 cycles each; splitting configuration
    from execution removed 600 cycles over six calls. Here, the coprocessor's registers are split the same way:
    layer registers (shapes, weight and bias addresses, requantization constants) written once per layer, and tile
    registers (input / output addresses, start, done) written per tile; the control cost in item 6 is reported for
    both.
12. **Flexibility has a measured price (from the thesis, chapter 7).** The same Sparsey functions on the
    reconfigurable array (M-PIM, 3x3 processing elements) instead of fixed units were 2x to 5x slower and used about
    20 to 190 times more energy per operation in 32 nm (for example 75.9 pJ against 0.5 pJ for weight summation);
    the switches were about half of the area. Registering the switches raised the clock about 5x (7 ns to 2 ns) for
    1.3x area and 3.3x power, but added cycles per transfer. Here, this supports two existing decisions: the
    coprocessor is fixed-function for the U-Net's convolution, with layer shapes as register values and no
    reconfigurable datapath (the PRGA and CGRA section did not take a CGRA), and the single-cycle vs two-cycle `dot4`
    question is answered in time and energy per block, not Fmax.
13. **Narrow cores spend their power in the register file (from the thesis, chapter 4).** In the thesis's 16-bit
    SIMD core, the register file was 74% of the power with one lane and 39% with four or more, and execution grew from
    11% to 52%; going from 7 to 18 pipeline stages raised the clock 1.54x and total power 2.63x. Here, the
    PrimePower breakdown of the core (register file, decode, ALU, `dot4` unit, memory) is reported with and without
    `dot4`, since `dot4` does four multiply-accumulates per two register reads; and the decision to build one 5-stage
    pipeline instead of a depth sweep (Next steps) is kept, with power reported next to Fmax.
14. **Disable unused lanes before the load (from the thesis, chapter 3, compared with Larrabee).** The thesis masks
    lanes that hold no valid element (vectors not a multiple of the width) before the memory access, not after, to
    save the access energy. Here, edge tiles and the zero padding of a convolution do not load or multiply padding
    values (the loop bounds skip them); the golden model counts the skipped accesses, so the energy estimate in
    item 10 does not count work that is not done.
15. **(Optional, not scheduled) On-chip sensors during the board run (from Kurshan and Franzon, 3DIC 2024).** Their
    3D emulator chiplet places thermal and performance sensors to characterize a stack under AI workloads. Here, the
    FPGA's XADC (temperature and supply voltages) can be logged during the long ZedBoard runs as a sanity check; it
    does not replace a power measurement.

Not taken: 3D stacking and thread migration, the superscalar core and its custom branch predictors and prefetchers,
the full-custom memory comparison, Sparsey and HTM themselves, the M-PIM reconfigurable array, the SIMD ring network,
and machine learning for EDA.

## Ideas taken from UC Irvine work (Huang, Doemer, Dutt, Kwon)

Reviewed on 2026-11-28 / 29 for the UC Irvine SOP. Read in full: Xu, ..., Huang, "LowRank-SSM: Hardware-Software
Co-Design for Rank-Reduced Mamba Acceleration on FPGA" (arXiv 2608.02954); Oh, ..., Dutt, Imani, "T-SAR: A
Full-Stack Co-design for CPU-Only Ternary LLM Inference via In-Place SIMD ALU Reorganization" (arXiv 2511.13676,
DATE 2026); and Doemer's group, "Truly Scalable Grids of RISC-V Processors with Local Memories" (MBMV 2026, the Grid
of Processing Cells, GPC). Abstracts only: from Sitao Huang's group TeLLMe v2 (2510.15926), FIGFLEX (2610.30480),
Chimera (2611.21677), EdgeDAE (2610.00311), HETEROVLM (2611.23878); from Hyoukjun Kwon NonGEMM Bench (2404.11788,
ISPASS 2024), FlexiBit (2411.18065), PipeOrgan (2405.01736). Kwon's current affiliation is unclear (a 2026-11 paper
lists Meta); his papers are used for ideas only.

1. **Conversion ratio: how much of the removed work becomes saved time (after LowRank-SSM).** LowRank-SSM splits its
   throughput gain into additive parts (the 20% smaller weights lower DDR traffic by an estimated 1.10x, the rest is
   the NoC bandwidth and the fused datapath) and argues the bandwidth saving only appears with a datapath designed
   for the factored form. Here the same question is asked of 2:4 with one number per level: conversion = (1 -
   t_sparse / t_dense) / 0.5, where 0.5 is the fraction of multiply-accumulates 2:4 removes; 100% means every
   skipped MAC became saved time. Done on 2026-11-29 from existing results (no new runs):

   | Level | Measure | Dense | 2:4 | Speedup | Conversion |
   | --- | --- | --- | --- | --- | --- |
   | Laptop CPU, OpenVINO INT8 (whole U-Net, dental `sparse_cpu_bench.py`) | median ms | 55.5 | 56.4 | 0.98x | -3% |
   | Laptop CPU, OpenVINO FP32 | median ms | 173.3 | 174.9 | 0.99x | -2% |
   | hls4ml, rf 1 / 8 / 32, 8 output channels (`docs/hls4ml-baseline.md`, `hls4ml` branch) | cycles per tile | 2,313 / 2,573 / 2,965 | 2,312 / 2,573 / 2,965 | 1.00x | 0% (rf 1 saves 31% LUT instead) |
   | Golden model, `sdot4` (conv phase, 2:4 weights of `head.0.block.3`, UT Austin item 2) | instructions | 76,261 | 76,261 | 1.00x | 0% |
   | Golden model, `sidx` + `sdot8` (conv phase) | instructions | 76,261 | 55,426 | 1.38x | 55% |
   | Golden model, `sidx` + `sdot8` (whole block) | instructions | 78,504 | 57,671 | 1.36x | 53% |
   | Analytical model, 64 x 64, 12.8 GB/s, input buffer 1x dense read width (`accel_onchip_bw.py`) | ms per ROI | 45.3 | 42.1 | 1.08x | 14% |
   | Same, input buffer 2x read width | ms per ROI | 45.3 | 26.9 | 1.68x | 81% |
   | Same at 4 GB/s, 1x / 2x read width | ms per ROI | | 64.3 / 60.1 | 1.05x / 1.13x | 10% / 23% |

   What it shows in one line: only a datapath that both skips the zeros and is fed twice the activations converts
   most of the removed work (81%); a CPU, the hls4ml designs (at rf 1, 2:4 saves area, not cycles) and `sdot4`
   convert none, and `sdot8` in the core converts about half because the loop overhead stays. The coprocessor row
   is added when it exists. Not a new tool: the numbers come from the dental `EXPERIMENTS.md` (2026-11-13 and
   2026-11-27) and the golden-model tables above.
2. **Non-GEMM share after the GEMM is accelerated (from NonGEMM Bench).** NonGEMM Bench finds that once matrix
   products are accelerated, the other operators take 11-74% of the time, more after quantization (dequant /
   requant), still 15-48% after fusion. Here this is the `make block-mix` table (NC State item 9, 2026-11-28): with
   `dot4`, the requantization phase is 42,678 of 120,342 block instructions (35%) until `requant` removes it, and 70%
   of the register-blocked convolution's instructions still do not multiply. The fixed term of the per-output model
   (15.2 + 7.62 * CIN) is this non-MAC work; the measurement table on the core keeps a "non-MAC share" column.
3. **Extension cost broken into mux and control rows (from T-SAR).** T-SAR adds its instructions without new
   arithmetic, only a write-back mux, operand-bus wires / input mux and control / decode, synthesizes the same SIMD
   unit with and without them, and reports each row: area 73,560 -> 74,590 um^2 (+1.4%), active power +3.2%. Here,
   when the ASIC flow runs with and without `dot4` (3/13-3/20), the report uses the same table: base RV32I vs +
   extension, split into the dot unit, the operand / write-back muxes and decode / control.
4. **Register pairs for wide operands (from T-SAR).** T-SAR names two registers with one index (a pair such as
   YMM8:9) for instructions that read or write more than one register. For `sdot8`, which needs a third source, this
   is one more option next to a third read port: read an even / odd pair in two cycles through the existing ports.
   To compare area and Fmax when `sdot8` gets RTL (not scheduled).
5. **Two dataflows, chosen per layer by measurement (from T-SAR).** T-SAR has an input-reuse and an
   accumulator-reuse kernel and picks per layer. Here: two register-blocking variants of `block_rb`, measured on the
   CIN 32 layer (`decoders.3.block.3`) and the CIN 96 layer (`decoders.3.block.0`), keeping the faster per layer.
6. **One table across levels, same instruction count everywhere (from GPC).** GPC runs the same software from C++
   through an ISS and RTL to the FPGA and reports run time, instructions, cycles and CPI at each level; RTL
   simulation runs a reduced workload. Here the README results table (12/26 to 12/27, see Next steps) uses that format: golden model,
   ISS, RTL simulation (one tile), Nexys A7 (whole layer), with the rule that the instruction count is identical
   across ISS, RTL and board.
7. **Local vs shared memory configurations, and WFI vs polling (from GPC).** GPC separates the effect of bus
   contention with three configurations (instructions and data local, both on the shared bus, mixed) and finds an
   interrupt-driven wait (WFI) wins over polling only under heavy bus load. Here, on the ZedBoard (after 2/20): the
   same block with weights in BRAM, in DDR3, and mixed; the core waits for the coprocessor by polling first, and an
   interrupt is compared later.
8. **Do the weights fit on chip? (from EdgeDAE).** EdgeDAE keeps all parameters in on-chip BRAM / URAM. Checked on
   2026-11-29 with the deployed slim model's layer table (dental
   `compare_results/roofline/workload/stage2_unet_r34_slimhalf_layers.csv`, 45 layers, INT8, 1 byte per weight):
   the whole model is 21.5 MiB (encoder 20.3 MiB, decoder and head 1.24 MiB), against 630 KiB of BRAM on the Z-7020
   (140 x 36 Kb) and 607.5 KiB on the Nexys A7-100T (135 x 36 Kb). Neither the model nor the decoder alone fits
   (with 2:4 at about 10 bits per kept weight the decoder is still about 790 KiB). Per layer, 38 of 45 layers fit
   alone; the 7 that do not are the six 512-channel convolutions of `layers.3` (1.1-2.25 MiB) and
   `decoders.0.block.0` (864 KiB, which fits with 2:4). The board layers are small: `decoders.3.block.0` 27 KiB and
   `decoders.3.block.3` 9 KiB. So the EdgeDAE approach does not apply to the whole U-Net: weights stream from DDR3
   per layer, which is the reason for the ZedBoard, and the one-layer board run can keep its weights in BRAM.
9. **Split by character between the ARM and the fabric (from HETEROVLM / EdgeDAE).** They put compute-heavy work on
   one engine and memory-bound work on another. Here, on the ZedBoard: stage 1 and the post-processing stay on the
   ARM, the U-Net block goes to the fabric.
10. **Requantization streamed at the coprocessor output (from TeLLMe v2).** TeLLMe v2 fuses element-wise operations
    into the linear operator's stream. Here the coprocessor applies requant and ReLU to each output as it leaves the
    array, without writing 32-bit sums back (the hardware answer to item 2).
11. **The analytical model also estimates resources (from Chimera).** Chimera's configuration analysis estimates
    latency and the resources of each die together. Here the coprocessor model adds LUT / DSP / BRAM next to cycles,
    calibrated by synthesis results (the HLS estimates are not reliable, UT Dallas section).
12. **Per-layer dense / 2:4 bit (from LowRank-SSM).** LowRank-SSM switches each layer's rank at run time with a
    64-bit mask, without a new bitstream. Here the coprocessor's per-layer register has a dense / 2:4 bit (`head.1`
    stays dense).
13. **Throughput that scales with precision (from FIGFLEX and FlexiBit).** Both keep the datapath busy at lower
    precision (bit-parallel), and FlexiBit chooses bits per group by the error that cannot be compensated. Here the
    shared INT8 / INT4 dot unit (6/5-6/12) targets 2x throughput at INT4; since W4A4 failed, an error-based choice of
    which layers use 4-bit is the next thing to try.
14. **(Optional) Layer fusion in the analytical model (from PipeOrgan).** Pipelining depth and granularity between
    layers depend on layer shapes. Here the analytical model gets an option to fuse two consecutive decoder
    convolutions so the intermediate tile does not go to DRAM, to estimate the DDR3 traffic saved.

Not taken: SCAR (multi-model chiplet scheduling), D-com (LLM activation decomposition), PD-Swap (partial
reconfiguration between prefill and decode, which a U-Net does not have), PRISM (LLM-chosen HLS pragmas), Bern2Edge,
and Al Faruque's recent work (CPS security).

## Ideas taken from Merrimac and Imagine

Reviewed on 2026-11-22 from the full SC'03 paper (Dally et al., "Merrimac: Supercomputing with Streams") and from
Khailany's Stanford thesis on Imagine (2003), whose stream instruction set Merrimac follows. Merrimac is a 90 nm
design evaluated on a cycle-accurate simulator, not a built chip. Facts used below, all checked in those two sources:

- Merrimac node: 16 clusters of four 64-bit multiply-add units at 1 GHz (128 GFLOPS); 768 words of local registers
  (LRF) per cluster; an 8K-word stream register file (SRF) bank per cluster, 128K words (1 MB) in all; an 8-bank
  512 KB cache; 20 GB/s of DRAM bandwidth, a FLOP / word ratio over 50:1. Each cluster reaches only its own SRF bank,
  over short wires and without tags; a global switch joins the clusters and the cache banks.
- In the three applications, over 96% of all references come from the LRFs and under 1.5% from memory (Table 2 of
  the paper lists LRF, SRF and memory references per application). The SRF's bandwidth is about an order of
  magnitude below the LRFs'.
- Data moves a strip at a time. The compiler sizes a strip to fill the SRF without spilling, and strips are software
  pipelined: strip i+1 loads while the kernels run on strip i and strip i-1 is stored.
- Merging kernels passes intermediate results through the LRFs instead of the SRF, at the cost of LRF capacity.
- Memory and compute were balanced by cost: the last dollar spent on each should buy the same gain, not a fixed
  FLOP / byte ratio.
- Imagine: the host writes stream instructions into a 32-entry operation buffer, each with a bitmask of its
  dependencies on the other entries. A scoreboard issues an instruction once its dependencies are done and its unit
  is free, so the host can run up to 32 instructions ahead. Kernels are scheduled into VLIW code at compile time;
  only stream instructions are scheduled at run time. The address generators support sequential, strided, indexed
  and bit-reversed access, and the memory controllers reorder accesses to keep the DRAM busy.

1. **References per level in the cost model.** The per-layer cost model reports Merrimac's Table 2 for each layer
   and each coupling point: words read or written in the PE registers / accumulators, in the scratchpad and in DDR3,
   with the share of each. The roofline then gets two bandwidth lines (scratchpad and DDR3) instead of one. The event
   counters (5/8) count scratchpad and DDR3 words, so the board run gives the same table as the model.
   First numbers, for coupling point 1 on the golden model (`make block-refs`, `sw/iss.py --refs`, 2026-11-22):
   for the 8 x 16 x 16 tile of `head.0.block.3` that `sw/tile_plan.py` picks for the Nexys A7 (589,824 MACs),
   `block_nn` makes 2.82 M register-file references and 0.31 M data-memory references (9.9%) and loads
   1.21 MB, 2.05 B per MAC; `block_rb` makes 1.35 M and 0.13 M (8.8%) and loads 0.48 MB, 0.81 B per MAC. The
   tile itself is 21.8 KB, so even register blocking reads each tile byte from memory about 22 times; this is the
   traffic a coprocessor with its own buffers removes. Merrimac's applications kept 93.6 to 97.5% of references
   in the LRFs; the core keeps about 90% in the register file, but its memory references are words loaded one
   per instruction, not streams. Counts depend only on the shape, not on the weight values.
   Split per phase (`make block-refs` with `--profile`, the deployed layer's weights, 4 x 4 x 8 tile): in `block_nn`
   the convolution makes 96.6% of the data-memory references (18,712 of 19,374) and requant, pooling and start-up the
   rest, so a coprocessor that takes the convolution and requant (Gemmini item 1) removes almost all of the memory
   traffic the core sees.
2. **A command queue with dependency bits (from Imagine's stream controller).** Instead of single start / done
   registers, the coprocessor takes commands `{op, base, stride, count, buffer}` through a small FIFO (for example 4
   entries), each with a bitmask of the earlier entries it waits for. Two units, DMA and compute, issue from it, so
   the load of the next tile can start while the current one computes and the host does not wait for each step.
   This adds one number to the coupling comparison: MACs per command, the control cost the core pays at each point.
   It fits after the plain start / done version from 2/20 works.
3. **Tiles sized for three buffers.** The tiling function (Gemmini item 3, the MAFAT predictor in the UT Austin
   section) picks, at compile time, the largest tile for which load, compute and store buffers all fit in the
   scratchpad, so double buffering (Gemmini item 6) needs no spill.
4. **Skip connections as long-range producer-consumer traffic.** Merrimac keeps short-range reuse in the LRFs and
   long-range reuse in the SRF. In the U-Net, a skip feature map is produced by the encoder and used much later by
   the decoder. The cost model lists skip traffic as its own row and decides per level whether it stays in the
   scratchpad or goes through DDR3. The same applies to fusing the residual add into the convolution: the residual
   tile must stay in the buffer, the capacity cost Merrimac notes for merged kernels.
   Computed on 2026-11-22 for the dental U-Net (`skip_traffic.py --tiling v2` in the dental repository, shapes
   only, INT8, the tiling corrected after the Timeloop cross-check, UT Austin section item 3): the four skips are 0.26, 0.52, 1.05
   and 4.19 MB (6.03 MB, the largest, `stem`, alive across 41 layers), plus 16 ResNet residual identities of up to
   1.05 MB. For the deployed slim-decoder model (24.13 G MACs, 22.57 MB of INT8 weights) one 512 x 512 ROI moves
   109.4 MB with 512 KB of SRAM, 100.8 MB with 1 MB, 56.7 MB with 4 MB and 44.1 MB with 8 MB (the first tiling gave
   135.6 / 112.0 / 57.5 / 44.8 MB, overestimating the layers' own traffic at small SRAM). Up to 512 KB no skip can
   stay on chip (from 1 MB the 0.26 MB `layers.2` skip does), and skips and residuals are 25% of the traffic at
   512 KB; keeping everything on chip needs 8.91 MB. The earlier all-or-nothing skip rule missed the residual
   traffic (8.4 MB at 1 MB, an upper bound).
   The deployed model has no `head.0.block.3` (its output head is a 1 x 1 convolution at half resolution); the same
   32-to-32 3 x 3 block is its `decoders.3.block.3` at 256 x 256 (same weight shape, 0.60 G MACs), so whole-layer
   numbers for the deployed model use 256 x 256: on the Nexys A7, 1,024 tiles of 8 x 16 x 16 and 11.3 MB moved
   (45.1 MB for the 512 x 512 layer of the main model).
5. **One bank per lane, no global crossbar.** Each lane of the INT8 array reads only its own scratchpad bank (for
   example a BaseJump 1R1W memory), and the 2:4 selection stays a 4-to-2 mux inside the lane (SST, UT Austin item
   1), so the wiring does not grow with the array.
6. **Address modes of the DMA.** Sequential and 2-D strided access cover tiles and im2col without the core
   rearranging data. Indexed access is not needed for 2:4, because the 2-bit indices are stored with the weights.
7. **Balance by marginal gain.** In the design-space sweep, array size, scratchpad size and DDR3 bandwidth are chosen
   by the gain in the final metric per added LUT / BRAM / DSP, not by a fixed MACs-per-byte ratio.

Not taken: 64-bit floating point, the multi-node network (high-radix routers, Clos), scatter-add (CNN inference does
not need it), the cache next to the SRF, VLIW kernel microcode and the stream compiler, and DRAM access reordering
(it makes memory latency depend on the access mix; this project keeps a simple in-order DMA so that board and
simulation cycle counts can match).

## Ideas taken from HPS

Reviewed on 2026-11-22 from the full papers (Patt, Hwu and Shebanow, "HPS, A New Microarchitecture: Rationale and
Introduction", and Patt, Melvin, Hwu and Shebanow, "Critical Issues Regarding HPS", both MICRO 1985) and the 2014
IEEE Micro retrospective. HPS (High Performance Substrate) is a restricted-dataflow out-of-order microarchitecture:
each instruction is decoded into a small dataflow graph of micro-operations, and a Merger joins it to the graph of
an active window of the instruction stream. The Merger uses a Register Alias Table (a ready bit and a result tag per
register, a modified Tomasulo algorithm) to resolve dependencies. Nodes wait in small content-addressable node tables
until their operands arrive, and instructions retire in order, so exceptions stay precise. The retrospective credits
it as the approach used from the Pentium Pro on. The whole engine is not taken: the core is single-cycle, and
renaming, node tables and repair do not serve this project's accelerator question. Three ideas are taken:

1. **The three tiers as the frame of the coupling comparison.** HPS argues for large-grain dataflow at the top,
   sequential control flow in the middle (the ISA) and fine-grain dataflow at the bottom. The three coupling points
   sit on the same scale: the hls4ml `io_stream` design is dataflow, the core with `dot4` is sequential control flow,
   and the coprocessor with a command queue (Merrimac and Imagine, item 2) is coarse-grain dataflow driven by a
   sequential host. The comparison measures where control flow should hand over to dataflow for this workload.
2. **Non-blocking long-latency instructions (later).** If `dot4` or a coprocessor command takes several cycles, the
   simplest core stalls until it is done. A busy bit per destination register, set when the instruction issues and
   cleared when its result arrives, lets later instructions that do not read that register keep issuing. This is the
   ready-bit half of the HPS Register Alias Table, without renaming; the HPS paper notes that such schemes still stall
   on a true dependency, which is acceptable here. Blocking and non-blocking versions of the same instruction become
   one more point in the coupling comparison, next to the RoCC-style variant (Chipyard item 2). Only worth doing once
   the valid / ready `dot4` is multi-cycle.
3. **Checking at the retire point.** HPS keeps out-of-order execution correct by committing state in order at
   retirement. The golden-model comparison already uses the `retire_*` ports; they stay the single comparison point
   if the core is later pipelined, gets non-blocking instructions or the board retire signature (FireSim item 1), so
   the checker does not change with the microarchitecture.

Not taken: register renaming, node tables and tag broadcast (the coprocessor's queue uses Imagine-style dependency
bitmasks), the node cache, branch prediction and repair, the Memory Alias Table and write buffer, and an
out-of-order core in general.

## Ideas taken from Sequoia

Reviewed on 2026-11-22 from the full paper (Fatahalian et al., "Sequoia: Programming the Memory Hierarchy", SC'06,
Stanford; Dally and Erez among the authors). Sequoia models a machine as a tree of memory modules (Cell: main memory
and eight 256 KB local stores) and a program as a hierarchy of tasks: side-effect-free functions with
call-by-value-result arguments whose whole working set must fit in one memory module. `inner` variants only split
their arguments into blocks and call subtasks; `leaf` variants compute, usually wrapping a platform kernel in C.
Block sizes are `tunable` parameters left unbound in the source; a separate mapping specification per machine picks,
for each level, the variant, the tunable values and options such as double buffering (`software-pipeline`) and
copying blocks into contiguous buffers. `rchop(A, offset, len, stride)` cuts possibly overlapping blocks. Its
benchmarks include `ITERCONV2D` (a 9 x 9 convolution), results are split into leaf compute, waiting on memory and
overhead, and the paper says the model suits regular programs only, which the U-Net is. The language and its
compiler are not taken; the program structure is.

1. **A memory tree and a mapping file per board.** Nexys A7 (32 KiB, no DRAM), Basys3 (8 KiB) and the ZedBoard (DDR3,
   BRAM scratchpad, PE registers) are each described once, and the tiling function (`sw/tile_plan.py`) writes a
   mapping per board and layer: tile sizes, the leaf variant and the options below. The code does not change between
   boards; this can share a generator with the register table (2/20). Done for the core on 2026-11-22:
   `sw/tile_plan.py --board nexys_a7|basys3 --mapping FILE` writes the board's memory tree, the layer, the leaf
   (`block_rb`), the tile with the least data moved and the options (double buffering and contiguous copies, both
   off until there is a DMA), and `make ... MAPPING=FILE` builds that tile. For `head.0.block.3` at 512 x 512 it
   picks 8 x 16 x 16 on the Nexys A7 (predicted 530,288 instructions per tile, measured 528,851) and 4 x 8 x 8 on the
   Basys3 (142.6 MB moved, against 45.1 MB). The ZedBoard entry waits for its bring-up.
2. **The coupling points as leaf variants of one task.** One tiling (`inner`) drives every leaf: `block_ref`,
   `block_dot4`, `block_rb`, the coprocessor and the hls4ml design. Each coupling point then differs by one line of
   the mapping, so all of them tile the layer the same way and the difference comes only from the leaf (the same aim
   as the hardware abstraction layer in the UT Austin section, item 8).
3. **Call-by-value-result as the coprocessor's command semantics.** A command is a task call: its input blocks are
   copied into the scratchpad, its output blocks are copied back when it is done, the host does not touch that
   scratchpad region while it runs, and output blocks of commands in flight do not overlap. No coherence is needed,
   and this fixes the boundary for a later shared-SRAM partition (CacheFlex, item 4) and the meaning of the command
   queue (Merrimac and Imagine, item 2).
4. **Halo tiles as `rchop` blocks.** The DMA descriptor carries offset, length and stride per dimension, which
   describes the overlapping input tiles of a 3 x 3 convolution (with the 2-D strided mode in Merrimac item 6).
5. **Double buffering and contiguous copies as mapping options.** Both are switched in the mapping, not in the code,
   and measured on and off.
6. **Time split three ways.** The event counters (5/8) report leaf compute, waiting on memory and overhead (command
   issue, synchronization) for each coupling point, as in Figure 11 of the paper; the Duet-style microbenchmark
   measures the overhead part.
7. **The tunables as the search space.** The design-space sweep uses the mapping's parameters (tile sizes, array
   size, scratchpad size, reuse factor) as its variables.

Not taken: the Sequoia language and compiler, virtual levels and clusters, MPI, parallel `mappar` over many
processing units (there is one coprocessor), `gather` / `ichop` (2:4 indices are stored with the weights).

## Ideas taken from PULP and CVA6

Reviewed on 2026-11-22 and checked the same day against the sources: XpulpNN (Garofalo et al., IEEE TETC 2021,
arXiv 2011.14325, full text through the ar5iv HTML; the DATE 2020 version could not be fetched), PULP-NN (Garofalo et
al., Phil. Trans. R. Soc. A 2020, arXiv 1908.11263), DORY (Burrello et al., IEEE TC, arXiv 2008.07127, read through
its results; the last quarter only as a summary), Flex-V (Nadalini et al., arXiv 2307.01056), the CV32E40P user
manual (instruction set extensions), hwpe-ctrl (`hwpe_ctrl_regif_example.rdl`, `hwpe_ctrl_package.sv`) and the HWPE
documentation, the NE16, NEureka and pulp-nnx READMEs, the Siracusa paper (arXiv 2312.14750, first half verbatim),
the CORE-V-XIF specification (latest build of the documentation), and CVA6's README, `config_pkg.sv`,
`ariane_pkg.sv`, `perf_counters.sv`, `core/cvxif_example`, `verif/README.md`, `verif/sim/cva6.py` and
`verif/regress/dv-riscv-arch-test.sh`. Points the sources did not settle are marked as unchecked.

PULP (ETH Zurich and the University of Bologna) is a family of RISC-V cores, clusters and accelerators for low-power
inference. CVA6 (OpenHW Group) is "a 6-stage, single-issue, in-order CPU" implementing RV64 (32-bit configurations
such as cv32a60x, RV32IMC, also exist), and its application-class configurations boot Linux. Neither core is taken:
CVA6 is far larger than a single-cycle RV32I core, and RI5CY / CV32E40P is the kind of core this project writes
itself. Their instruction sets, interfaces and verification methods do apply.

1. **XpulpV2 / XpulpNN as the reference for `dot4`, `dot8` and `requant`.** The packed dot products come in six
   forms: `dotup` / `dotusp` / `dotsp` write `rD = rs1 . op2`, and `sdotup` / `sdotusp` / `sdotsp` add the sum into
   `rD` (the leading `s` means accumulate, not signed). In the suffix the first letter is `rs1` and the second
   `op2`: `usp` is unsigned `rs1` x signed `op2`, the same split as `dot4`. RI5CY wrote them `pv.sdotsp.b`, ...;
   CV32E40P v2 renamed the PULP instructions to `cv.*` (`cv.sdotusp.b`). `cv.clip rD, rs1, I` saturates to
   [-2^(I-1), 2^(I-1) - 1] and `cv.clipu` to [0, 2^(I-1) - 1], so an unsigned 8-bit clip needs I = 9. XpulpNN adds
   nibble (`.n`, eight 4-bit elements) and crumb (`.c`, sixteen 2-bit elements) versions of the dot products and
   of add, sub, avg, max, min, shifts and abs; its requantization is one MAC, one shift and one clip per
   accumulator (`y = m . phi >> d`), the same form as `requant`. Its results come from a post-layout 8-core RI5CY
   cluster in 22 nm FDX: 4- and 2-bit kernels run "6x and 8x faster" than a cluster with only 8-bit SIMD, with a
   peak of 2.22 TOPS/W; on the matrix multiplication alone the gain over 8-bit SIMD is 1.66x (4-bit) and 1.56x
   (2-bit), on a whole convolution layer 1.45x and 1.32x. The layer-level numbers are the fair ones to put next to
   `dot8`, whose 1.71x to 1.76x fewer instructions (golden model, not 2x) have the same cause: address
   arithmetic and requantization do not shrink. They are quoted only with that context (cluster, their compiler
   and kernels).
2. **Hardware loops and post-increment loads as the next candidates, chosen by counting.** XpulpV2's kernels use
   "hardware loops (lp.setup), load with post-increment (p.lw) and the SIMD sdotp". CV32E40P has two loop levels
   (`cv.setup L, rs1, uimm`, `cv.setupi`, and long forms `cv.starti` / `cv.endi` / `cv.count`) and post-increment
   loads `cv.lb rD, (rs1), Imm` (`rD = Mem8(rs1); rs1 += Imm`; if `rD == rs1`, the loaded value wins). Before
   adding either instruction, the U-Net block benchmark counts how many inner-loop instructions are address
   additions, loop counters and branches; that share bounds what the two can save (the post-increment load is
   already in "Next steps").
3. **PULP-NN's register-blocking study as a check on `block_rb`.** PULP-NN tried 1x2, 2x1, 2x2, 4x2, 2x4 and 4x4
   matrix-multiplication kernels and chose 4x2 (four `sdotp4` per two pixels, 5.33 MACs per load; preferred to 2x4
   for its smaller im2col buffer). 4x4 needs "at least 24 registers (16 for the accumulators and 8 for the
   operands)" and makes the compiler spill. Its peak is 15.5 MACs / cycle on eight cores. The same register
   limit was found here (a 4x4 block needs 24 of 31 registers); `make block-refs` already counts loads, so
   the MACs per load of `block_rb` can be put next to PULP-NN's 5.33.
4. **Mac&Load as a point between the two couplings.** XpulpNN's mac&load instructions keep activations and weights
   in a small separate register file (NN-RF; four registers, later two more for activations) and, in the same
   instruction as the dot product, load the next word into one NN-RF register from the address in `rs1`, which is
   post-incremented; the final `nn_sdotp` selects the registers and the update with a 5-bit immediate. The paper
   reports up to 1.64x peak MAC / cycle from this. Flex-V extends it to mixed 8 / 4 / 2-bit formats set by CSRs,
   with a six-register NN-RF and a controller that generates the addresses. This is the "stateful functional unit"
   step already listed as a future extension: a reference for the coupling comparison, not something to build now.
5. **PULP-NN and DORY for layout, tiling and skip buffers.** PULP-NN uses HWC layout because it makes im2col
   cheaper than CHW and splits the work across cores along the output's spatial dimension; sub-byte outputs use
   per-channel thresholds. DORY solves tiling as a constraint program with Google OR-Tools: it maximizes L1
   utilization (input + output + weight tiles), keeps those tiles plus the kernel's own buffers under half of L1
   (room for the second buffer), and adds weighted heuristics that favour tile shapes matching the PULP-NN kernel
   (output channels a multiple of 4, width a multiple of 2, rows balanced over 8 cores). Transfers between L3, L2
   and L1 are asynchronous and double-buffered (the paper also calls the scheme triple buffering). Its objective
   differs from `sw/tile_plan.py`, which picks the tile with the least data moved; both are computed for the board
   layer (`decoders.3.block.3`) and the difference is reported, so the choice of tile is argued, not assumed. DORY
   handles residual connections by giving each L2 output buffer a lifetime counter and running the branch with
   more nodes first; this is the model for keeping U-Net skips in the ZedBoard's buffers (the skip-traffic numbers
   in the Merrimac section). Concatenation, which the U-Net uses, is not mentioned in the parts read.
6. **The HWPE control block for the coprocessor's registers.** In hwpe-ctrl's SystemRDL register description
   (`hwpe_ctrl_regif_example.rdl`) the mandatory registers sit at 0x00 to 0x1C: `commit_trigger` (write 0 to commit
   the job and start it, 1 to commit without starting, 2 to start the queued jobs), `acquire` (a read starts a job
   offload, locks the controller and returns the job ID), `autotrigger` (start the next queued job automatically
   or wait for a trigger), `status`, `running_job` (ID of the running or last job), `soft_clear` (clear the engine
   with or without its registers) and two reserved words. The engine's job-dependent registers start at 0x20 and its
   job-independent ones at 0x40; the job queue is two deep by default (`NB_CONTEXT`). The older
   `hwpe_ctrl_package.sv` numbers its eight mandatory registers differently (`TRIGGER`, `ACQUIRE`, `FINISHED`,
   `STATUS`, `RUNNING`, `SOFTCLEAR`, reserved, `SWEVT`); the `.rdl` is taken as current. The register table
   (`sw/regs/regs.json`, 2/20) starts with the same kind of fixed header (commit / start, acquire, status, running
   job, soft clear) and keeps per-job and fixed parameters in separate blocks; a job queue comes later, with the
   command FIFO of the Merrimac section. The streamers (hwpe-stream) turn "a 3D strided pattern in TCDM" into
   valid / ready streams, the model for the DMA descriptors (Sequoia, item 4).
7. **HWPE-Stream's handshake rules for every valid / ready interface.** Two rules from the HWPE-Stream protocol
   apply to the `dot4` interface (12/22 to 12/24, see Next steps) and the bus outside the core: "the assertion of valid ... cannot
   depend combinationally on the state of ready", and valid may drop only in the cycle after a handshake. They go
   into the testplan as assertions.
8. **NE16 and NEureka as the closest published accelerators.** Both are HWPE-based convolution engines for PULP
   clusters: NE16 supports 1x1, 3x3, depthwise and linear layers with 8- or 16-bit activations and 2- to 8-bit
   weights; NEureka, derived from NE16, is the neural engine (N-EUREKA) of Siracusa, a TSMC 16 nm SoC in a JSSC
   paper, with 3x3 dense, 3x3 depthwise and 1x1 convolutions, 8-bit activations, 2- to 8-bit weights and 8-bit
   requantized or 32-bit outputs. The Siracusa paper normalizes its efficiency to 0% weight sparsity and does not
   describe skipping zeros (checked in its first half), so skipping 2:4 zeros is what the hand-written coprocessor
   adds. That NE16 is GAP9's neural engine is suggested by pulp-nnx (NE16 runs with GreenWaves' `gap_sdk`) and a
   CASES '23 GAP9 paper, but no source read says it directly, so it is not claimed.
9. **CORE-V-XIF as the shape of the `dot4` handshake.** The eXtension Interface consists of compressed, issue,
   register, commit and result interfaces; the memory interfaces are "not included in this version of the
   specification". The issue response says whether the instruction is accepted and whether the unit will write
   back `rd`. Commit has no ready signal; with `commit_kill` it kills the offloaded instruction and every newer
   one. The result interface is valid / ready and carries `hartid`, `id`, `data`, `rd` and `we`. CVA6 has a
   `CvxifEn` configuration bit and an example coprocessor (`core/cvxif_example`) whose ALU only adds (ADD,
   DOUBLE_RS1 / RS2, three-source adds on R4-type encodings, one that always writes x10): a template for wiring,
   not a functional unit. The `dot4` valid / ready interface uses the same issue / result split, without commit
   (a single-cycle core has no speculation to kill), the register interface or the full parameter set, so a
   multi-cycle unit, the hls4ml design or the coprocessor can sit behind it later without changing the core's side.
10. **One configuration structure, as in CVA6.** CVA6's `config_pkg.sv` has a user-facing `cva6_user_cfg_t` (for
    example `XLEN`, `CvxifEn`) from which the full `cva6_cfg_t` is derived (`NrPMPEntries`, `BTBEntries`,
    `PerfCounterEn`, ...), and its CI builds 35 named targets under `config/target/`. The switch for `dot4` (12/22 to 12/24)
    and the ASIC configuration file (5/1) are fields of one package read by the RTL and the scripts, and each
    measured configuration gets a name.
11. **Standard HPM counters.** CVA6 has six programmable counters (`MHPMCounterNum = 6` in `ariane_pkg.sv`) from
    `mhpmcounter3` up, each with a 5-bit event select in `mhpmevent` (for example `5'b00001` is an
    instruction-cache miss). The event counters (5/8) use the standard CSR numbers and event-select form, so the
    same C code reads them on every build.
12. **Tandem simulation with Spike, next to this project's retire comparison.** CVA6's regression runs riscv-tests,
    riscv-dv programs and riscv-arch-test (`verif/regress/dv-riscv-arch-test.sh`) on its Verilator test harness and
    on Spike. With `SPIKE_TANDEM` set, `cva6.py` compares the core with Spike as the reference and reports
    "mismatches and ... matches"; the core can also write a commit log "which matches spike's commit log format for
    easier trace comparison", and it has an RVFI port. Whether the arch-test script runs in CI was not checked. This
    project keeps comparing the `retire_*` ports with its own golden model per instruction; two things are taken:
    the retire trace is also written in Spike's commit-log format, so Spike can be a second reference without
    changes to the golden model, and riscv-arch-test is a second acceptance step after rv32ui.

Not taken: the CVA6 and CV32E40P RTL, the PULP cluster and its interconnect, Snitch's stream semantic registers and
FREP (related work for the coupling comparison), common_cells (it overlaps BaseJump STL, see "Reused components"),
Bender (git submodules are used instead), the full CORE-V-XIF, and DORY's tool itself. pulp-platform's `axi`
library is a reference to read when the ZedBoard's AXI-Lite slave is written, not a dependency.

## Ideas taken from Ibex, VexRiscv and CFU Playground

Reviewed on 2026-11-22 and checked the same day against the sources: Ibex's README, `rtl/` listing,
`ibex_configs.yaml`, `rtl/ibex_tracer.sv` and `examples/simple_system/README.md`; VexRiscv's README (including the
area table and the "Add a custom instruction" section); CFU Playground's README and its overview and interface pages
(cfu-playground.readthedocs.io); and the README and `spec/intro.adoc` of the proposed Composable Custom Extensions
(github.com/grayresearch/CX). Item 6 was checked later the same day against the source: CFU Playground's
`proj/proj_template_v/cfu.v`, `python/amaranth_cfu/cfu.py` and `common/src/cfu.h`, and VexRiscv's
`src/main/scala/vexriscv/plugin/CfuPlugin.scala` (branch `master`), then CFU Playground's
`third_party/SaxonSoc/riscv.h` and `soc/vexriscv/src/main/scala/vexriscv/GenCoreDefault.scala`. Not read: Ibex's
`ibex_top_tracing.sv` and the CX specification PDF; points that depend on them are marked as unchecked.

Ibex (lowRISC) is a small RV32I / RV32E core (with optional M, C and B) in SystemVerilog: the `small` configuration
in `ibex_configs.yaml` is a "Two-stage pipeline" (`WritebackStage : 0`), `maxperf` a "Three-stage pipeline".
VexRiscv is written in SpinalHDL, a Scala library; "Nearly everything is plugin based", and its pipeline has 2 to 5
or more stages. CFU Playground (Google) is "a framework for playing with custom opcodes to accelerate TensorFlow Lite
for Microcontrollers", built on LiteX and VexRiscv, with the Arty A7 as the default board. No RTL is taken from any
of them (see "Reused components"); VexRiscv could not be used directly anyway, since its Verilog is generated from
Scala. Their structure, test harness and interfaces do apply.

1. **Ibex's package and decoder split, for the SystemVerilog core (now).** Ibex keeps the opcodes, ALU operations
   and other encodings as enums in `ibex_pkg.sv`, and `ibex_decoder.sv` only turns an instruction into control
   signals. The `sv-random` core's package and decoder follow the same split: the decoder computes nothing, so its
   output can be checked against the golden model's decode field by field.
2. **A character output next to TOHOST (before the random tests).** Ibex's simple system has "a basic peripheral
   to write ASCII output to a file and halt simulation": ASCII out at `0x20000`, simulator halt at `0x20008`, and a
   machine timer (`mtime` / `mtimecmp`) at `0x30000`. This project already ends a run with a store to TOHOST
   (`0x8000_0000`, `sw/c/mmio.h`); what it lacks in simulation is a character output, so a failing C test can print
   which check failed instead of only a test number. Added on 2026-11-22 (branch `sim-putc`): PUTC at
   `0x8000_0010`, `sim_putc` / `sim_puts` / `sim_puthex` in `sw/c/mmio.h`, printed as `OUT <name>: <text>` by
   `tb/tb_core.v` and `sw/iss.py`, and ignored by `fpga/rtl/soc.v` (whose decode now checks address bits [30:4],
   so the new address no longer aliases TOHOST). The new test program exposed a linker bug: `__bss_start` was
   not word aligned, so `crt0`'s word stores were misaligned when `.rodata` had an odd length (Spike stopped; the
   golden model rounded the address down and overwrote the last byte of `.rodata`); `sw/c/link.ld` now aligns
   it. The timer is not needed: the core has no interrupts.
3. **Ibex's tracer as an example of building the trace line.** `ibex_tracer.sv` "takes execution information from
   the RISC-V Verification Interface (RVFI)" and writes `trace_core_<HARTID>.log`, one line per retired instruction
   with six tab-separated columns (time, cycle, PC, instruction, decoded form, registers and memory accessed). The
   trace here stays in Spike's commit-log format (item 12 of the PULP and CVA6 section); Ibex's tracer is read only
   to see which signals make up each column. Since the tracer reads RVFI, once the RVFI wrapper (next item) exists
   the trace writer can read the wrapper instead of internal signals.
4. **Ibex's RVFI ports as the reference for the RVFI wrapper (5/22 to 5/29).** Already planned (item 2 of the
   OpenTitan section). Ibex's `rvfi_*` ports are the closest example for a small core's wrapper; how Ibex wires them
   internally (`ibex_top_tracing.sv`) was not checked.
5. **Named configurations, as in `ibex_configs.yaml` (5/1).** Ibex names each parameter set (`small`, `opentitan`,
   `maxperf`, ...; the README's "micro" column is not a key in the file). This is the same idea as item 10 of the
   PULP and CVA6 section: the ASIC configuration files (5/1) give every measured configuration a name, so a row in
   a results table points to one file.
6. **The CFU Playground interface as a reference for the `dot4` handshake (12/22 to 12/24).** "When the CPU
   executes that op code, it passes the contents of two registers to the CFU, waits for a response and puts the
   result back into a third register." The Verilog template (`proj/proj_template_v/cfu.v`, `module Cfu`) has
   these ports:

   | Port | Direction | Width |
   | --- | --- | --- |
   | `cmd_valid` | in | 1 |
   | `cmd_ready` | out | 1 |
   | `cmd_payload_function_id` | in | 10 |
   | `cmd_payload_inputs_0`, `cmd_payload_inputs_1` | in | 32 each |
   | `rsp_valid` | out | 1 |
   | `rsp_ready` | in | 1 |
   | `rsp_payload_outputs_0` | out | 32 |
   | `reset`, `clk` | in | 1 |

   The 10-bit function ID is {funct7, funct3}: the Amaranth base class (`python/amaranth_cfu/cfu.py`) takes funct3
   from bits [2:0] and funct7 from bits [9:3]. `common/src/cfu.h` encodes the instructions as R-type on custom-0
   (`opcode_R(CUSTOM0, funct3, funct7, rs1, rs2)`); `cfu_op0` to `cfu_op7` fix funct3 = 0 to 7 and the caller
   gives funct7. `riscv.h` is not in `common/src` but in `third_party/SaxonSoc/riscv.h` (copied from SpinalHDL's
   SaxonSoc, MIT license): it sets `CUSTOM0` to `0x0B` and `CUSTOM1` to `0x2B`, and `opcode_R` emits the standard
   R-type layout with `.word` (opcode | rd << 7 | rs1 << 15 | rs2 << 20 | funct3 << 12 | funct7 << 25), turning
   register names into numbers with a table of `.set regnum_*` directives; rs1 and rs2 are `"r"` inputs and the
   result is the `"=r"` output in rd.

   Handshake: the template, a combinational CFU, ties `rsp_valid = cmd_valid` and `cmd_ready = rsp_ready`
   ("Trivial handshaking for a combinational CFU"). The Amaranth class keeps `cmd_ready` at 1 while it waits for a
   command, raises `rsp_valid` when the instruction is done, and if `rsp_ready` is low it stores the result and
   holds `rsp_valid` until the CPU takes it ("Instruction has completed, but the CPU isn't ready to receive the
   result"). On the CPU side, VexRiscv's `CfuPlugin` stalls while `cmd_valid && !cmd_ready` and until `rsp_valid`;
   `rsp_ready` is not tied to 1 but is `!arbitration.isStuckByOthers`. Which instruction bits form the function ID
   is a plugin parameter (`encodings`, each a masked literal and bit ranges), not fixed in that file. CFU
   Playground sets it in `GenCoreDefault.scala`: one R-type encoding, `M"-------------------------0001011"` (every
   custom-0 instruction goes to the CFU) with `functionId = List(14 downto 12, 31 downto 25)` and
   `CFU_FUNCTION_ID_W = 10`, the same {funct7, funct3} as the Amaranth class; an I-type encoding (opcode
   `0101011`, immediate as the second operand) is commented out. The plugin is built with `stageCount = 1` and
   `allowZeroLatency = true`, so a CFU may answer in the same cycle, as a single-cycle `dot4` does.

   This project's encoding already matches: `dot4`, `max4` and `requant` are R-type on custom-0 (`0001011`) with
   funct7 = 0 and funct3 = 0, 1 and 2 (`sw/iss.py`, `DOT4_OPCODE = 0x0B`), which are CFU function IDs 0, 1 and
   2; the 2:4 instruction `sdot8` uses custom-1 (`0x2B`), CFU Playground's `CUSTOM1`. The valid / ready
   interface of `dot4` (12/22 to 12/24) takes the same eight signals: a command with a function ID and two
   operands, a response with one result, each with its own handshake. The single-cycle core can tie `rsp_ready` to
   1, but the unit keeps the "result waiting" state of the Amaranth class, so it needs no change behind a pipelined
   core or a bus.
7. **CFU Playground and the CX proposal as related work for the coupling comparison.** CFU Playground is the
   closest published example of the tightly coupled point (custom instructions in a soft core, on an Artix-7 board,
   for TFLM kernels). The difference to state in the SOP and README: here the core is written from scratch, the
   workload is one layer of a real medical model with bit-exact checks against PyTorch, and the same block is also
   taken through an ASIC flow and compared with a coprocessor and a standalone hls4ml design. The CX proposal
   (Jan Gray, "Draft Proposed", not a RISC-V International work product) standardizes such units: custom functions
   "of up to two operands", selected by CXU, function and state IDs, at "feature levels" from combinational to
   "variable latency CXUs with flow control". `dot4` with valid / ready is a variable-latency unit with flow
   control in those terms. Whether the levels have names such as L0 / L1 / L2 is in the CX specification PDF or its
   design-rationale slides, which were not read.
8. **VexRiscv's Artix-7 numbers as an outside reference in the results table (12/26 to 12/27).** The README lists,
   synthesized "as toplevel on the fastest speed grade": "VexRiscv small (RV32I, 0.52 DMIPS/MHz, no datapath
   bypass, no interrupt) -> Artix 7 -> 243 MHz 504 LUT 505 FF", the same with interrupts at 240 MHz / 556 LUT /
   566 FF, and "small and productive (RV32I, 0.82 DMIPS/MHz)" at 232 MHz / 816 LUT / 534 FF. They are quoted next
   to this core's numbers only with that context: VexRiscv is pipelined and measured as a bare core on the fastest
   speed grade, while this core is single-cycle and the Nexys A7 build includes memory and I/O (the core-only path
   and the `MEM_KIB=8` Fmax are the closer comparison).
9. **VexRiscv's `SimdAddPlugin` as a short example of adding a custom instruction.** It decodes with a masked
   literal (`M"0000011----------000-----0110011"`, `-` = don't care), adds four 8-bit lanes in Execute, and has its
   own regression (`CUSTOM_SIMD_ADD=yes`). The pattern matches this project's: one decoder entry, one functional
   unit, one directed test. It is read, not copied.

Items 10 to 14 were added on 2026-12-01 after reading six VexRiscv source files (branch `master`,
`src/main/scala/vexriscv/`): `Stage.scala` and, under `plugin/`, `HazardSimplePlugin.scala`, `MulPlugin.scala`,
`RegFilePlugin.scala`, `ShiftPlugins.scala` and `BranchPlugin.scala`. They all concern the 5-stage core (after
2/20); none changes the single-cycle core before the SOP. VexRiscv's plugin framework itself is not taken: it
depends on SpinalHDL, and the core is written by hand in SystemVerilog. Parameters and one packed struct per stage
give most of the same effect.

10. **A `dot4` split across stages, as `MulPlugin` splits the multiplier.** `MulPlugin` computes four 16 x 16
    partial products in Execute, adds them partly in Memory and finishes in Write-back, so a multiply never stalls
    and one can start every cycle. The same split gives `dot4` a third option next to the two in "Future work"
    (single-cycle, or two cycles behind valid / ready): the four 8 x 8 products in EX and the adder tree in MEM.
    Throughput stays one per cycle; only an instruction that uses the result right away waits, like a load-use
    hazard. `MulPlugin`'s `inputBuffer` adds a register before the multiplier; the source comment says this keeps
    the FPGA synthesis tool from duplicating registers into the DSP cell. Worth one Fmax run on the Nexys A7, whose
    DSP48 slices have their own input and product registers.
11. **Forwarding as parameters, with a per-instruction bypass flag.** `HazardSimplePlugin` takes
    `bypassExecute`, `bypassMemory` and `bypassWriteBack`; each instruction also says whether its result may be
    forwarded from Execute or Memory (`BYPASSABLE_EXECUTE_STAGE`, `BYPASSABLE_MEMORY_STAGE`), and a register match
    that cannot be forwarded sets `haltByOther` (a stall). In this project `dot4` can be marked as not forwardable
    from EX, trading one stall for a shorter path. Sweeping these switches is cheap and does not conflict with the
    decision not to sweep pipeline depth: it shows the LUT / Fmax / CPI trade-off on one core.
12. **A pessimistic hazard mode as a check for the fuzzer.** `pessimisticUseSrc`, `pessimisticWriteRegFile` and
    `pessimisticAddressMatch` make the hazard logic treat more (with the last, every) in-flight instruction as a
    conflict, so the core only stalls more. Running the same random tests in the normal and the pessimistic mode
    must give the same retired instructions and writes; only the cycle counts may differ. This catches forwarding
    bugs without a reference model and fits `make fuzz` / `make random-test`.
13. **VexRiscv's per-stage control names.** `Stage.scala` defines `haltItself` ("should only be set by the
    instruction itself"), `haltByOther`, `removeIt`, `flushIt`, `flushNext`, `isStuck` (`haltItself ||
    haltByOther`) and `isFiring` (`isValid && !isStuck && !removeIt`, per its comment). Using the same names: `dot4`
    waiting for its response is `haltItself` in EX, a later stage holding an earlier one is `haltByOther`, a taken
    branch is `flushNext`. `isFiring` in the last stage is exactly "this instruction retires", the signal the retire
    signature and event counters (5/8) and the RVFI wrapper (5/22 to 5/29) need.
14. **Where branches resolve (`earlyBranch`).** `BranchPlugin` resolves branches in Execute when `earlyBranch` is
    true and in Memory otherwise. In Execute fewer wrong-path instructions are flushed; in Memory the path is
    shorter (inferred, not stated in the source). The 5-stage core picks Execute first and adds the option only if
    Fmax is limited by the branch path.

Not taken from these files: `LightShifterPlugin` (an iterative shifter, one bit per cycle, which only saves area
and does not help the U-Net block) and the `SYNC` register-file read (`RegFilePlugin`, for block RAM): the current
`rtl/reg32x32_2r.sv` reads asynchronously, which maps to LUT RAM on the Artix-7, already cheap at 32 x 32.

Extension (decided 2026-11-22, after 2/20, no fixed date): **Ibex and VexRiscv as baselines.** Generated Verilog of
Ibex (`small`) and VexRiscv (a small RV32I configuration, plus one with a CFU-style unit if time allows) runs the
same U-Net block on the Nexys A7 and, for Ibex, through the same ASIC flow, giving cycles, LUT / FF / DSP, Fmax and
energy per MAC next to this core with and without `dot4`. This does not break the rule in "Reused components": the
baselines are only measured, never part of this project's design, kept outside `rtl/` (for example under
`baselines/` with each project's license), and credited in the README.

## Ideas taken from NaxRiscv, VexiiRiscv and MicroBlaze V

Read on 2026-12-01. NaxRiscv: the README (github.com/SpinalHDL/NaxRiscv) and six pages of its documentation
(spinalhdl.github.io/NaxRiscv-Rtd: introduction, performance, backend, simulation, execution units, abstraction);
the frontend, load/store unit and branch prediction pages were not read. VexiiRiscv: the README only. MicroBlaze V:
AMD's UG1629 sections "Custom Instructions" and "MicroBlaze V Core Configurability" as seen through a web search;
the full guide was not read, and no LUT or Fmax numbers were found. No RTL is taken from any of them.

NaxRiscv is by VexRiscv's author, also in SpinalHDL: an out-of-order core with register renaming, superscalar
("ex : 2 decode, 3 execution units, 2 retire"), RV32 / RV64 IMAFDCSU, running Linux on an Arty A7, with the goal
"a (relatively) low area usage and high fmax (not the best IPC)". On an Artix-7 (speed grade 3) the full RV32
configuration is 13.3 KLUT, 10.3 KFF, 12 BRAM, 4 DSP at 155 MHz, 2.93 DMIPS/MHz and 5.02 CoreMark/MHz; the
smallest listed RV32 configuration (1 decode, 1 ALU, 1 shared unit) is 10.8 KLUT at 155 MHz, 1.70 DMIPS/MHz and
3.35 CoreMark/MHz. Out-of-order execution, renaming, caches, the MMU and branch prediction have nothing to do with
this project's question (the cost of one U-Net block at different coupling levels), so they are not taken.

1. **Static and dynamic latency units, to state where valid / ready is needed.** NaxRiscv's execution units
   either have a fixed latency (`staticLatency = true`: the scheduler knows the cycle the result appears) or
   wake their consumers themselves. In those terms the single-cycle `dot4` and the `dot4` split across EX and MEM
   (item 10 of the Ibex and VexRiscv section) are fixed-latency: the hazard logic only needs the latency, and no
   handshake is needed inside the core. The valid / ready interface matters at the variable-latency end, the
   coprocessor. This sharpens the line between the coupling levels in the README and SOP, and matches the CX
   proposal's levels (item 7 of the Ibex section).
2. **Konata pipeline traces for the 5-stage core (after 2/20).** NaxRiscv's and VexiiRiscv's simulators write
   Konata traces, which show how many cycles each instruction spends in each stage. Writing one more log file from
   the testbench is cheap and helps with stalls and flushes, together with the pessimistic mode (item 12 of the
   Ibex and VexRiscv section).
3. **NaxRiscv as context for the general-purpose route in the SOP and README.** A general out-of-order design
   spends 10 to 13 KLUT for roughly 3 to 5 CoreMark/MHz, while this project adds a small unit to a simple core for
   one kernel (`dot8`: 1.71 to 1.76x fewer instructions). The numbers are Dhrystone and CoreMark, not this
   workload, so they are quoted as background and never put in the same results table.
4. **XOR / live-value-table multi-port memories, kept as a fallback for the coprocessor.** NaxRiscv's register
   file gives each write port its own bank of dual-port RAM and picks the newest value with an XOR-based live value
   table in distributed RAM. The core has one write port and does not need it; the coprocessor's input buffer is
   banked 4/N times (ASU section, 2026-11-27), which should suffice. Only if that buffer needs several writers at
   once.

Already covered: NaxRiscv runs Spike in lock-step with the RTL in Verilator; this project already compares every
retired instruction with `sw/iss.py` through the `retire_*` ports, and its own model knows `dot4`, which Spike does
not. NaxRiscv's `SimdAddPlugin` example also sits on custom-0 (`0001011`), as `dot4` does.

**VexiiRiscv** is "the successor of VexRiscv" ("Work in progress"): in-order, single or dual issue, configurable
"from Cortex M0 up to a Cortex A53", with no FPGA numbers in its README. The baseline stays VexRiscv, which is
mature and has the Artix-7 table (item 8 of the Ibex section); VexiiRiscv can be one more row if it is stable and
has published numbers by then.

**MicroBlaze V** is AMD's RISC-V soft core in Vivado (the guide has a 2024.1 edition, so the local 2025.2.1 should
include it; not checked on this machine). It is not used as a main baseline:

- UG1629's "Custom Instructions" are AMD's own: four instructions that get and put data on AXI4-Stream links
  ("as generic I/O or connect directly to an external accelerator", blocking and non-blocking) and eight
  extended-address loads and stores. No user-defined instruction such as `dot4` was found, so it cannot give a
  with / without `dot4` comparison.
- It is a Vivado IP for AMD FPGAs, probably encrypted as the classic MicroBlaze is (not checked), so it has no row
  in the ASIC flow.

Its stream instructions are, however, another coupling point between the custom instruction and the
memory-mapped coprocessor: the processor pushes operands straight into an AXI4-Stream. The hls4ml design here
already uses `io_stream`, so "MicroBlaze V + AXI4-Stream + hls4ml" fills the "hls4ml design attached to a core"
point of the research direction with almost no interface of its own, and in AMD's standard style. Optional, after
May 2027 with the coupling comparison: cycles, LUT and Fmax on the Nexys A7. Related work for that comparison: a
2024 Chalmers master's thesis adds a composable extension (the CX proposal) to MicroBlaze V (only the search
summary was read).

## Ideas taken from TheHuzz, HyPFuzz and MABFuzz (and Polar Sparsity)

Read in full on 2026-11-25: TheHuzz (Kande et al., USENIX Security 2022), HyPFuzz (Chen et al., USENIX
Security 2023), MABFuzz (Gohil et al., DATE 2024) and PSOFuzz (Chen et al., ICCAD 2023) from JV Rajendran's
SETH lab at Texas A&M, and Polar Sparsity (Shrestha et al., NeurIPS 2025) from Narasimha Reddy's group.

**What the fuzzers do.** TheHuzz runs short tests (configuration instructions that are never mutated, then
20 test instructions) on the RTL and on a golden reference model (Spike), compares the traces, and keeps a
mutant only if it reaches new code coverage (statement, branch, toggle, expression, condition, FSM, from
the simulator). Its twelve mutation operators are AFL-style: bit flips of 1, 2, 4, 8 and 16 bits and byte
arithmetic on the data bits only (M0-M7), a random byte, delete (NOP), clone, and an opcode overwrite
(M8-M11). MABFuzz keeps TheHuzz and only changes which seed to mutate next: 10 seeds are the arms of a
bandit (epsilon-greedy, UCB1 or EXP3 with eta = 0.1), the reward is 0.25 x coverage new to that arm +
0.75 x coverage new to all arms, and an arm with no new coverage in its last 3 pulls is replaced by a new
seed. HyPFuzz switches to JasperGold when the fuzzer's rate of new coverage over its last 100 tests drops
below the formal tool's average rate, and turns the formal tool's input trace for an uncovered branch point
(chosen in the module with the most uncovered points) into a new seed. The reported gains are on code
coverage of CVA6, Rocket and BOOM: MABFuzz reaches TheHuzz's coverage at least 2.98x faster on CVA6 and
Rocket and gives nothing on BOOM, where TheHuzz is already above 95%; HyPFuzz is 11.68x faster than
TheHuzz on average and found 3 new CVA6 bugs.

**What was built here (`sw/fuzz.py`, `make fuzz`).** The same loop for this core, with three changes:
(1) every mutant is repaired into a legal, terminating RV32I instruction (no traps, CSRs or ECALL on this
core; loads and stores through t6 inside the data buffer, forward branches and JAL only, rd never t5 / t6),
so TheHuzz's illegal-instruction bugs are out of scope; (2) coverage is ISA-level functional coverage from
the golden model's trace (mnemonic x rd = x0, operand and immediate value classes, rs1 = rs2, result class,
branch taken / not taken, byte lane, and read-after-write pairs between consecutive instructions), because
the core is not finished and Icarus has no code coverage; (3) the check today is the golden model against
Spike; `--ref core --sim build/sim_core_retire` checks the core against the golden model once it runs.
Policies: `random` (a fresh random test each time, as `random-test`), `rr` (TheHuzz mutation, seeds in
round robin), `ucb` and `exp3` (MABFuzz, its parameters), and `ucb-dep`, which adds an operator of ours
(M12: the next test instruction reads this one's rd, e.g. a load followed by its use).

**Evaluation (`sw/fuzz_bugs.py`, 2026-11-25).** Rule set before the run: `make fuzz` defaults to the
policy with the most bins after 1,600 tests. Three seeds per policy; bug detection = tests until the first
mismatch with Spike, with one of ten bugs injected into a copy of the golden model, 800 tests at most
(results in steps of 14, the batch size).

| policy | bins after 1,600 tests (mean, 3 seeds) |
| --- | ---: |
| random | 1,233 |
| ucb | 764 |
| ucb-dep | 763 |
| rr | 745 |
| exp3 | 707 |

| injected bug | random | rr | ucb | exp3 | ucb-dep |
| --- | ---: | ---: | ---: | ---: | ---: |
| B1 SRA by 31 shifts in zeros | 127 (3/3) | 15 (2/3) | 15 (2/3) | 106 (2/3) | 15 (2/3) |
| B2 SLTIU zero-extends its immediate | 4 (3/3) | 77 (3/3) | 77 (3/3) | 29 (3/3) | 82 (3/3) |
| B3 LH from lane 2 zero-extends | 4 (3/3) | 43 (3/3) | 43 (3/3) | 15 (3/3) | 43 (3/3) |
| B4 BGE not taken when equal | 14 (3/3) | 127 (3/3) | 127 (3/3) | 295 (3/3) | 127 (3/3) |
| B5 SLT wrong when rs1 = INT_MIN | 149 (3/3) | 270 (1/3) | 328 (1/3) | 506 (2/3) | 436 (2/3) |
| B6 load result not visible to the next rs1 | 11 (3/3) | 192 (2/3) | 320 (2/3) | 113 (1/3) | 44 (3/3) |
| B7 SB to lane 3 writes lane 0 | 6 (3/3) | 15 (3/3) | 15 (3/3) | 43 (3/3) | 15 (3/3) |
| B8 SUB writes x0 | 26 (3/3) | 85 (1/3) | 205 (3/3) | 243 (2/3) | 85 (1/3) |
| B9 AUIPC adds pc + 4 | 1 (3/3) | 15 (3/3) | 15 (3/3) | 14 (3/3) | 15 (3/3) |
| B10 SRLI by 0 returns 0 | 5 (3/3) | 150 (2/3) | 150 (2/3) | 717 (3/3) | 426 (2/3) |

Median tests to detection over the seeds that found it (found / seeds). The correct golden model matched
Spike on all 24,000 coverage tests.

- **Random tests win here, so `make fuzz` defaults to `random` and `random-test` stays the main random
  check.** Random found every bug in every seed, 9 of 10 faster than any mutation policy. The mutation
  policies keep a seed's register and data values and change only 1-3 instructions, so they reach few new
  operand classes, and single-instruction corner cases need exactly that. This is not a contradiction of
  the papers: their gains are on RTL code coverage of large out-of-order cores, where a test has to build up
  deep microarchitectural state and keeping a good prefix pays.
- **MABFuzz's seed selection did not help over round robin** (ucb 764 bins against rr 745, exp3 707).
- **The dependency operator helps where it should**: among the mutation policies, the load-use bug B6 drops
  from 320 tests (ucb) to 44 (ucb-dep) and is found in 3 of 3 seeds instead of 2. Random still finds it in 11.

**When to come back to it.**
1. When the core passes rv32ui: run `--ref core`, and add Verilator `--coverage` (line and toggle) of the
   core as the feedback instead of the ISA bins. That is the setting in which TheHuzz and MABFuzz reported
   their gains, and it shows which RTL the random tests never reach (the testplan item from OpenTitan above).
2. For the 5-stage version (Next steps): stalls and forwarding are deep state of the kind mutation helps
   with, and read-after-write at distances 1-3 is what M12 generates; re-run this evaluation there.
3. For riscv-formal (2026-05-22 to 05-29): HyPFuzz's rule is a ready schedule: run random tests until the
   rate of new coverage over the last 100 tests falls below the formal tool's average rate, then give the
   formal tool the uncovered points of the module with the most of them.

**Polar Sparsity (Reddy's group).** In batched LLM decoding, MLP activation sparsity disappears as the
batch grows (a neuron is kept if any sequence in the batch needs it, and weight reads are already shared by
the batch), while attention-head sparsity stays, because each sequence reads its own KV cache and that cost
grows with the batch; their head-sparse attention kernel reaches 2.8x at 30% of the heads and the whole
system up to 2.2x. The same lesson as the dental 2:4 result: skipping work helps only when it removes the
cost that dominates (here the memory traffic of attention), not when it removes work that is already cheap.

## Ideas taken from ca2026-mycpu (NCKU computer architecture) and ACT4

Read on 2026-12-11. ca2026-mycpu (github.com/sysprog21/ca2026-mycpu, MIT) is the lab repository of Assignment 3
of NCKU's Computer Architecture course (Fall 2026, wiki.csie.ncku.edu.tw/arch/schedule): a Chisel RV32 core in five
tasks (T1 single-cycle, T2 M extension, T3 CSRs and traps, T4 5-stage pipeline, T5 AXI4-Lite SoC) under Verilator.
Read: the top README, the READMEs of `1-single-cycle/`, `4-pipeline/` and `tests/act4/`, and `docs/observation.md`,
`docs/hpm-events.md`, `docs/performance.md` and `docs/troubleshooting.md`; the Scala sources, `sim/`, `software/`
and the T2, T3 and T5 READMEs were not read. Also read: the READMEs of rv32emu, shecc and semu (sysprog21), and
riscv-arch-test's README and its PicoRV32 configuration (item 1). No RTL is taken.

Already in this project and not taken again: per-instruction comparison of the `retire_*` ports with a golden model
(ca2026 compares a retire log with its Scala ISS), a second reference (Spike here, rv32emu there), random programs
(500 per run there), a cycle limit and a pass / fail store. rv32emu documents a JSON register dump (`-d`) and a GDB
stub (`-g`) but no per-instruction trace, so it is not added next to Spike.

1. **riscv-arch-test (ACT4) runs on a core without CSRs; tried on 2026-12-11.** ca2026 starts ACT4 at T3 because
   its test environment needs CSRs, which first looked like a problem for this core (item 12 of the PULP and CVA6
   section). It is not: ACT4 ships a configuration for PicoRV32, which has no CSRs, with
   `include_priv_tests: False` and no `STANDARD_SM_SUPPORTED`, which keeps the privileged tests and the CSR boot code
   out (`Sm 1.11.0` is declared only so that UDB can express MXLEN). A configuration for this core was made from it
   (`~/tools/act4-config/rv32i-dot4`, outside the repo): extension I only, `RVMODEL_HALT_PASS` / `_FAIL` store 1 / 3
   to TOHOST and spin, the console writes PUTC (`0x8000_0010`), RAM at 0. ACT4 at commit `4e22036` (2026-12-10),
   Sail 0.17.1, xPack GCC 15.2.0 (ACT4 refuses the system GCC 13.2) and Ruby through mise (for UDB), all under
   `~/tools`. Results:
   - All 39 RV32I tests build as self-checking ELFs (the expected values come from Sail).
   - They need more memory than the testbench has: 25 KiB (`nop`) to 144 KiB (`jal`) with a 2 KiB stack; 16 of 39
     fit in 64 KiB. They are a simulation-only suite: `tb_core.v` (`MEM_WORDS`, 64 KiB) and `sw/iss.py`
     (`MEM_BYTES`) need a larger-RAM option (256 KiB is enough), and they never run on the 32 KiB boards.
   - `sw/iss.py` with 256 KiB of RAM passes 39 / 39.
   - On the ten planted bugs of `sw/fuzz_bugs.py`, ACT4 catches nine and rv32ui catches all ten. ACT4 misses B3
     (LH from byte lane 2 zero-extends); B6 (load-use) and B9 (AUIPC adds pc + 4) break every ACT4 test, since the
     test framework itself loads and uses `la`, so a failing ACT4 run is a poor pointer to the faulty instruction.
     rv32ui fails in 1 to 5 tests per bug, each pointing at the instruction. The two suites are complementary.
   Plan: when the core passes rv32ui (12/21), move the configuration into the repo (for example `sw/act4/`), add a
   RAM-size option to the testbench and the golden model, and add `make arch-test` as the second acceptance step
   after `make test`. The tools stay outside the repo; the generated ELFs go to `build/`.
2. **Mutation testing of the RTL, not only of the golden model.** ca2026's `make test-riscv-tests MUTANT=sra`
   builds the core with a known bug and requires the suite to fail (for `sra`: 3 of 40, `lui`, `sra` and `srai`);
   its mutants are `sra`, `unsigned-cmp`, `lui-bit31`, `load-unsigned` and `store-word`, and a test (`MutantSpec`)
   checks that the reference core passes and the mutant fails. Here the ten bugs of `sw/fuzz_bugs.py` live in
   copies of `sw/iss.py`, so nothing yet shows that `make test` and `make random-test RETIRE=1` catch the same bugs
   in the RTL. Once the core is written: a script that copies `rtl/` to `build/mutants/<bug>/`, applies one text
   edit per bug (as `fuzz_bugs.py` does for the golden model; `rtl/` itself is not touched), and reports which
   suites fail. A bug that no suite catches is a gap in the tests.
3. **Region markers in the trace.** A program store to a SimCtrl `MARK` register makes ca2026's retire log write
   `mark cycle=... instret=...`, and the log ends with `end cycles=... instret=... exit=...`. One more simulation-only
   MMIO address (next to PUTC) would let `make block-test` report the cycles of the kernel alone, without the setup
   and the result check, and it is the simulation side of the gated cycle counter planned for 2/20.
4. **An identity check for the event counters.** In ca2026 every cycle that retires no instruction is charged to
   exactly one cause, by priority (D-side wait > I-side wait > divider busy > load-use stall > flush bubble >
   other), so `mcycle - minstret` equals the sum of those counters, and the benchmark script checks it on every row.
   The event counters (2/20 to 3/6, and the standard HPM form of item 11 of the PULP and CVA6 section) take the same
   rule; a `dot4` behind valid / ready adds a "dot4 busy" cause.
5. **Predict, then measure.** ca2026 asks for a prediction committed to git before the run. The block benchmark has
   an instruction-count model (15.2 + 7.62·CIN per output, ASU section); its cycle prediction is committed before
   the RTL measurement of 12/22 to 12/24, and the README reports both.
6. **Results tables checked by CI.** ca2026's benchmark CSV is byte-identical between runs (the models are cycle
   exact, random wait states are seeded), and CI compares it with the table in `docs/performance.md`, so a changed
   number fails CI until the document is updated. The same check fits the README results table once it holds
   measured cycles.
7. **Later, with a handshake.** Seeded random memory wait states (`I_WAIT=<n>`, `D_WAIT=rand3:7`) for the handshake
   bus, a `dot4` behind valid / ready and the coprocessor's memory port (which already has adjustable bandwidth
   and latency in the plan); `idle <n>` lines in the trace for cycles that retire nothing; and the three hazard
   variants of `4-pipeline/` (Stall, Forward, EarlyBranch, with `Hazard.scala`) as a reference if the 5-stage core
   is chosen on 4/24.

Not taken: Chisel and the Scala golden model (`Iss`, `CoSim2`), ca2026's per-cycle observation format and web
viewer, rv32emu and semu as references (Spike covers RV32I), shecc (a teaching compiler with no custom-instruction
support; it could only add a second compiler for the C tests).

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

Rescheduled on 2026-12-01: the core was still a skeleton (rv32ui 0 / 40), so the dates moved and the list was cut
to three tiers. What reaches the README and the SOP is whatever is done by then; nothing is planned around the SOP.
Details stay in the "Ideas taken from" sections named below.

Moved again on 2026-12-10: no core work had started by then, and school deadlines and midterms fill 12/10 to
12/16, so every step below starts after that. The pause from 12/28 to 2/19 is unchanged.

Moved again on 2026-12-19: the core sessions of 12/15 to 12/18 did not happen (rv32ui 0 / 40), and the priority
order is now school, then dental labeling, then applications, then this project. One core session stays on 12/24;
the pause runs from 12/25 to 2/19, the main line moves to the Saturdays from 2/20, and everything after it moves 7
weeks later.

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
