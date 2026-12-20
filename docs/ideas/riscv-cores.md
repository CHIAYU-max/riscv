# Ideas: RISC-V cores

Notes on other work, moved here from `docs/design-notes.md` on 2026-12-20 without changes to their text. Each
section records what was taken when that work was reviewed; dates inside a section are the dates of that review,
and [design-notes.md](../design-notes.md), "Next steps", decides when anything happens. Measured results are indexed
in [results.md](../results.md).

Status as of 2026-12-20: **done** (implemented, measured or checked), **scheduled** (in Next steps, main line or
after it), **backlog** (no date: "If time allows", the research direction, or later), **note** (background, no
action), **not taken**.

| Section | Item | Idea | Status |
| --- | --- | --- | --- |
| PULP and CVA6 | 1 | XpulpV2 / XpulpNN as reference | note |
| PULP and CVA6 | 2 | Hardware loops and post-increment, by counting | backlog |
| PULP and CVA6 | 3 | Check block_rb against PULP-NN blocking | note |
| PULP and CVA6 | 4 | Mac&Load as an in-between point | note |
| PULP and CVA6 | 5 | PULP-NN / DORY layout and tiling | backlog |
| PULP and CVA6 | 6 | HWPE control block for the registers | scheduled |
| PULP and CVA6 | 7 | HWPE-Stream handshake rules | backlog |
| PULP and CVA6 | 8 | NE16 / NEureka as the closest accelerators | note |
| PULP and CVA6 | 9 | CORE-V-XIF as the shape of the dot4 handshake | scheduled |
| PULP and CVA6 | 10 | One configuration structure | backlog |
| PULP and CVA6 | 11 | Standard HPM counters | scheduled |
| PULP and CVA6 | 12 | Spike commit-log format; arch-test | scheduled |
| Ibex, VexRiscv and CFU Playground | 1 | Package and decoder split | scheduled |
| Ibex, VexRiscv and CFU Playground | 2 | Character output (PUTC) | done |
| Ibex, VexRiscv and CFU Playground | 3 | Ibex tracer for the trace line | note |
| Ibex, VexRiscv and CFU Playground | 4 | Ibex RVFI ports as the wrapper reference | scheduled |
| Ibex, VexRiscv and CFU Playground | 5 | Named configurations | backlog |
| Ibex, VexRiscv and CFU Playground | 6 | CFU interface as the dot4 handshake reference | scheduled |
| Ibex, VexRiscv and CFU Playground | 7 | CFU Playground and CX as related work | note |
| Ibex, VexRiscv and CFU Playground | 8 | VexRiscv Artix-7 numbers as reference | scheduled |
| Ibex, VexRiscv and CFU Playground | 9 | SimdAddPlugin as an example | note |
| Ibex, VexRiscv and CFU Playground | 10 | dot4 split across EX and MEM | scheduled (if the 5-stage core is chosen) |
| Ibex, VexRiscv and CFU Playground | 11 | Forwarding as parameters | scheduled (if the 5-stage core is chosen) |
| Ibex, VexRiscv and CFU Playground | 12 | Pessimistic hazard mode | scheduled (if the 5-stage core is chosen) |
| Ibex, VexRiscv and CFU Playground | 13 | Per-stage control names | scheduled (if the 5-stage core is chosen) |
| Ibex, VexRiscv and CFU Playground | 14 | Where branches resolve | scheduled (if the 5-stage core is chosen) |
| NaxRiscv, VexiiRiscv and MicroBlaze V | 1 | Static against dynamic latency units | note |
| NaxRiscv, VexiiRiscv and MicroBlaze V | 2 | Konata pipeline traces | backlog |
| NaxRiscv, VexiiRiscv and MicroBlaze V | 3 | NaxRiscv as SOP / README context | note |
| NaxRiscv, VexiiRiscv and MicroBlaze V | 4 | XOR / LVT multi-port memory fallback | backlog |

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
