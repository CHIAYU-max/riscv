# Ideas: SoC frameworks and accelerators

Notes on other work, moved here from `docs/design-notes.md` on 2026-12-20 without changes to their text. Each
section records what was taken when that work was reviewed; dates inside a section are the dates of that review,
and [design-notes.md](../design-notes.md), "Next steps", decides when anything happens. Measured results are indexed
in [results.md](../results.md).

Status as of 2026-12-20: **done** (implemented, measured or checked), **scheduled** (in Next steps, main line or
after it), **backlog** (no date: "If time allows", the research direction, or later), **note** (background, no
action), **not taken**.

| Section | Item | Idea | Status |
| --- | --- | --- | --- |
| BlackParrot and ZynqParrot | 1 | Latency-insensitive valid / ready interfaces | scheduled |
| BlackParrot and ZynqParrot | 2 | Per-instruction golden-model comparison | done |
| BlackParrot and ZynqParrot | 3 | Configurations as parameters | backlog |
| BlackParrot and ZynqParrot | 4 | One host program for simulation and board | scheduled |
| Celerity and HammerBlade | 1 | HLS accelerator attached to the core | backlog |
| Celerity and HammerBlade | 2 | Tiers mapped to parts of the workload | note |
| Celerity and HammerBlade | 3 | Scratchpads instead of caches | backlog |
| Celerity and HammerBlade | 4 | Vanilla-5 as a pipelined-core reference | note |
| OpenPiton | 1 | Energy per instruction with PrimePower | scheduled |
| OpenPiton | 2 | One handshake bus plus transducers | backlog |
| OpenPiton | 3 | Decoupled data-supply unit | backlog |
| Chipyard | 1 | One register table for RTL and C header | done (draft skeleton; contents scheduled with the host interface) |
| Chipyard | 2 | RoCC-style coprocessor variant | backlog |
| Chipyard | 3 | Design and tool settings kept apart | backlog |
| Gemmini | 1 | Post-processing at accumulator read-out | backlog |
| Gemmini | 2 | Two scratchpads | backlog |
| Gemmini | 3 | Tiling from hardware parameters | done |
| Gemmini | 4 | Count what is not accelerated | done |
| Gemmini | 5 | Small parameterized systolic array | backlog |
| Gemmini | 6 | Overlap data movement and compute | backlog |
| FireSim | 1 | Retire signature on the board | scheduled |
| FireSim | 2 | Event counters | scheduled |
| FireSim | 3 | DRAM latency model in the transducer | backlog |
| PRGA and CGRAs | a | PRGA embedded FPGA | not taken |
| PRGA and CGRAs | b | Configurable processing elements | backlog |
| PRGA and CGRAs | c | Reconfigurability as a second axis | backlog |
| OpenTitan | 1 | Testplan and coverage | backlog |
| OpenTitan | 2 | Formal checks through RVFI | scheduled |
| OpenTitan | 3 | lowRISC style guide and Verible | backlog |
| OpenTitan | 4 | reggen-style register description | done (draft skeleton, as Chipyard item 1) |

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
