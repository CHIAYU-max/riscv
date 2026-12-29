# RV32I Processor with a Custom INT8 Dot-Product Instruction

A single-cycle RV32I processor in Verilog for the Digilent Nexys A7-100T (Artix-7) FPGA, extended with `dot4`, a custom
instruction that does four INT8 multiply-accumulates. The benchmark is the inner loop of an INT8 convolution from
the U-Net I use in my dental-imaging research.

## Contents

- [Status](#status): what works today · [Roadmap](#roadmap) · [Layout](#layout)
- [Architecture](#architecture): system and verification flow diagrams
- [Core interface](#core-interface): ports the testbench expects · [Memory map](#memory-map)
- [C programs](#c-programs): build C for the core
- [FPGA board (Nexys A7-100T)](#fpga-board-nexys-a7-100t): build and program the board
- [Test](#test): riscv-tests, CI · [Random programs](#random-programs)
- [Golden model and trace comparison](#golden-model-and-trace-comparison): instruction-set simulator
- [dot4 custom instruction](#dot4-custom-instruction): INT8 dot product · [max4 and requant](#max4-and-requant) · [U-Net block benchmark](#u-net-block-benchmark)
- [hls4ml baseline](#hls4ml-baseline): a tool-generated circuit for the same layer
- [Related work](#related-work)
- [Future work](#future-work)
- [Credits](#credits)

## Status

Work in progress. As of 2026-12-10 the core is in bring-up and passes **0 / 40** rv32ui tests (`make test`).

- `rtl/rv32i_core.sv`: core skeleton: PC register with PC + 4, instruction-field extraction, decoder instance; no
  register file, ALU, branches or memory access connected yet
- `rtl/decoder.sv`, `rtl/rv_pkg.sv`: control-signal struct and opcode constants; the decoder covers `LUI`, `JAL`,
  stores and `ADDI` so far
- `rtl/pc_reg.sv`: PC register, synchronous reset to 0
- `rtl/alu.sv`: `simple_alu`, a 32-bit ALU (add, sub, mul, and) with a zero flag, from before the core (to be replaced
  by the RV32I ALU)
- `rtl/reg32x32_2r.sv`: `regfile_32x32_2r`, 32 x 32-bit registers, two asynchronous read ports, one synchronous write port
- `rtl/top_processor.v`, `tb/tb_reg32x32.v`: an earlier exercise, a small FSM that drives the ALU and register file to
  sum a counter

The verification setup is ready: the riscv-tests rv32ui suite builds and runs against `rv32i_core` with `make test` (see below).

<sub>[↑ Contents](#contents)</sub>

## Roadmap

- [x] Verification setup: riscv-tests (rv32ui) on a bare-metal test environment, testbench, CI
- [x] Golden model (instruction-set simulator) with per-instruction trace comparison
- [x] C runtime and test programs; FPGA top level, memory-mapped I/O, build and programming scripts (checked on the
  Nexys A7 with a stand-in core)
- [ ] Single-cycle RV32I core: decoder, immediates, branches and jumps, loads and stores; passes rv32ui
- [ ] GCC-compiled C programs running on the core
- [ ] `dot4` in the core: golden model, tests and convolution benchmark ready; RTL to do
- [ ] Cycle counts, LUT / FF / DSP and Fmax with and without `dot4`
- [ ] Run the `dot4` convolution on the Nexys A7
- [ ] Optional: 5-stage pipeline with forwarding and hazard detection

<sub>[↑ Contents](#contents)</sub>

## Layout

```
rtl/                 synthesizable Verilog
tb/                  testbenches and memory init files
sw/env/              bare-metal riscv-tests environment (riscv_test.h, link.ld)
sw/c/                C runtime (crt0.S, link.ld, mmio.h) and test / demo programs
sw/                  hex conversion and test runner scripts
fpga/                board-independent SoC (core + memory + I/O), Basys3 and Nexys A7 top levels, XDC, Vivado scripts
asic/                TSMC 0.13 um flow: DC, ICC2, post-layout simulation, PrimeTime / PrimePower, ICV (asic/README.md)
third_party/         riscv-tests (git submodule)
docs/                design notes (related work, limits, plans); figures/ drawn by docs/make_figures.py
```

After cloning, fetch the tests with `git submodule update --init` (not `--recursive`; the tests' own `env` submodule is not used).

<sub>[↑ Contents](#contents)</sub>

## Architecture

The system on the Nexys A7. Every block except the core is done and was checked on the board with a stand-in core
(2026-11-21); the core is in bring-up (see [Status](#status)).

```mermaid
%%{init: {"theme": "base", "themeVariables": {"fontSize": "20px", "primaryColor": "#e8f2ff", "primaryBorderColor": "#257de0", "primaryTextColor": "#191919", "lineColor": "#4a4a4a", "edgeLabelBackground": "#ffffff", "clusterBkg": "#fffbea", "clusterBorder": "#f2a600"}}}%%
flowchart TB
    clk["100 MHz board clock"] --> mmcm["MMCM<br/>core clock, 25 MHz default"]
    mmcm --> core
    subgraph soc["soc (fpga/rtl/soc.v)"]
        core["rv32i_core<br/>single-cycle RV32I<br/>+ dot4 / requant / max4 (planned)"]
        mem["RAM, 32 KiB distributed RAM<br/>0x0000_0000, loaded from the program hex"]
        mmio["memory-mapped I/O<br/>0x8000_0000 TOHOST, LED, SEG, SW"]
        core -- "imem_addr / imem_rdata" --> mem
        core -- "dmem_addr / wdata / wstrb / rdata" --> mem
        core -- "dmem_addr[31] = 1" --> mmio
    end
    mmio --> seg["8-digit 7-segment display"]
    mmio --> led["LED[15:0]"]
    sw["SW[15:0]"] --> mmio
    classDef core fill:#cfe3ff,stroke:#257de0,stroke-width:2px,color:#0b2e5c
    classDef mem fill:#c9f5e9,stroke:#00b894,stroke-width:2px,color:#06392d
    classDef io fill:#ffe1cf,stroke:#f47230,stroke-width:2px,color:#5a2208
    classDef ext fill:#ffffff,stroke:#8a8a8a,stroke-width:1.5px,color:#191919
    classDef sim fill:#ead9ff,stroke:#6a4ce2,stroke-width:2px,color:#2a1670
    class core core
    class mem mem
    class mmio io
    class clk,mmcm,seg,led,sw ext
```

The verification flow. The same program hex runs on the core in simulation and on the golden model; CI runs it on
every push.

```mermaid
%%{init: {"theme": "base", "themeVariables": {"fontSize": "20px", "primaryColor": "#e8f2ff", "primaryBorderColor": "#257de0", "primaryTextColor": "#191919", "lineColor": "#4a4a4a", "edgeLabelBackground": "#ffffff", "clusterBkg": "#fffbea", "clusterBorder": "#f2a600"}}}%%
flowchart TB
    rv["riscv-tests rv32ui<br/>(40 tests)"] --> hex["program hex"]
    c["C programs<br/>sum, fib, sort, muldiv, putc"] --> hex
    rnd["random programs<br/>sw/gen_random.py<br/>(CUSTOM=1 adds the custom instructions)"] --> hex
    hex --> tb["testbench tb/tb_core.v<br/>Icarus or Verilator"]
    hex --> iss["golden model sw/iss.py"]
    tb -- "TOHOST store" --> res["pass / fail n"]
    tb -- "stores, retire ports" --> cmp["make trace<br/>first mismatch"]
    iss -- "reference trace" --> cmp
    classDef core fill:#cfe3ff,stroke:#257de0,stroke-width:2px,color:#0b2e5c
    classDef mem fill:#c9f5e9,stroke:#00b894,stroke-width:2px,color:#06392d
    classDef io fill:#ffe1cf,stroke:#f47230,stroke-width:2px,color:#5a2208
    classDef ext fill:#ffffff,stroke:#8a8a8a,stroke-width:1.5px,color:#191919
    classDef sim fill:#ead9ff,stroke:#6a4ce2,stroke-width:2px,color:#2a1670
    class rv,c,rnd ext
    class hex mem
    class tb core
    class iss sim
    class res,cmp io
```

The core's datapath and control will be drawn from the RTL once it passes rv32ui.

<sub>[↑ Contents](#contents)</sub>

## Core interface

`tb/tb_core.v` instantiates a module named `rv32i_core` with these ports:

| Port | Dir | Width | Meaning |
| --- | --- | --- | --- |
| `clk` | in | 1 | clock |
| `rst` | in | 1 | synchronous reset, active high; the core starts fetching at PC = 0 |
| `imem_addr` | out | 32 | instruction address (the PC) |
| `imem_rdata` | in | 32 | instruction at `imem_addr`, combinational |
| `dmem_addr` | out | 32 | data address (byte address; the memory uses bits [15:2]) |
| `dmem_wdata` | out | 32 | store data, already shifted to the byte lanes selected by `dmem_wstrb` |
| `dmem_wstrb` | out | 4 | byte write enables; `4'b0000` = no store. Written on the rising clock edge |
| `dmem_rdata` | in | 32 | the aligned word at `dmem_addr`, combinational; the core picks and extends bytes / halfwords for loads |

The core has to treat `FENCE` as a no-op; no CSRs, traps or `ECALL` are needed.

The core sources can be Verilog (`rtl/*.v`) or SystemVerilog (`rtl/*.sv`); the Makefile and the Vivado scripts take
both, and packages named `rtl/*_pkg.sv` are compiled first. Checked on 2026-11-07 with a small test design
(a package with an `enum` opcode type, a `struct packed` control bundle and a function; `logic`, `always_ff`,
`always_comb`, `unique case`, a `generate` loop) in Icarus 12, Verilator 5.020 and Vivado 2025.2.1 synthesis.
Icarus 12 limits to keep in mind:

- no `inside` operator (write the comparisons out);
- `unique` / `unique0` on `case` is accepted but not checked;
- part-selects inside `always_comb` work but give a "constant selects" warning (the whole vector is in the
  sensitivity list);
- `.name()` on an enum only works on a variable, not on a struct member or a net (testbench only);
- `.sv` files without a `` `timescale `` inherit the testbench's, with a warning.

`make lint` runs Verilator's lint on the core sources, which catches latches and width mismatches that Icarus accepts.

Every target that runs the core also takes `SIM=verilator` (`make test SIM=verilator`, `make random-test SIM=verilator
RETIRE=1`, ...): the same testbench built with Verilator 5 (`--binary --timing`) into `build/vl/`, with the same
plusargs and output. It takes longer to compile and runs long programs faster (about 2.8x on 5 million cycles with
the core skeleton); Icarus stays the default.

<sub>[↑ Contents](#contents)</sub>

## Memory map

| Address | Simulation (`tb/tb_core.v`) | FPGA boards (`fpga/rtl/soc.v`) |
| --- | --- | --- |
| `0x0000_0000` | RAM, 64 KiB | RAM, 32 KiB (distributed RAM; 8 KiB in the build-only Basys3 version), loaded from the program hex at configuration |
| `0x8000_0000` TOHOST | store ends the run: 1 = pass, `(n << 1) \| 1` = fail n | store is latched and shown on the 7-segment display; LED15 lights |
| `0x8000_0004` LED | store is logged | write `LED[15:0]` |
| `0x8000_0008` SEG | store is logged | write a 32-bit value; bits [15:0] shown as 4 hex digits (Nexys A7: all 32 bits, 8 digits) |
| `0x8000_000C` SW | reads 0 | read `SW[15:0]` (two-flop synchronized) |
| `0x8000_0010` PUTC | store adds the character in bits [7:0]; each line is printed as `OUT <name>: <text>` | ignored |

Other addresses from `0x8000_0000` up are ignored on the boards (stores do nothing, loads return 0); the testbench logs
stores to them.

C programs link for 32 KiB (`sw/c/link.ld`) so the same hex runs in simulation and on the board.

<sub>[↑ Contents](#contents)</sub>

## C programs

`sw/c/crt0.S` sets `gp` and `sp`, clears `.bss`, calls `main` and stores its return value to TOHOST
(0 = pass). `sim_putc`, `sim_puts` and `sim_puthex` in `sw/c/mmio.h` print through PUTC, so a failing program
can say which check failed; the testbench and `sw/iss.py` print the same `OUT` lines, and the boards ignore
the stores (`sw/c/programs/putc.c`). Multiply and divide come from libgcc (`__mulsi3`, `__divsi3`), since RV32I has no M extension.

```bash
make c-test                # sum, fib, sort, muldiv, putc: each returns 0 when its result is correct
make c-one P=fib VCD=1     # one program; disassembly in build/c/fib.dump
```

<sub>[↑ Contents](#contents)</sub>

## FPGA board (Nexys A7-100T)

```bash
make bit prog P=demo       # build build/fpga/nexys_a7/nexys_a7_top.bit and program the board over JTAG
make bit P=demo MHZ=50     # core clock from the MMCM: 25 (default) or 50 MHz
make fmax P=demo           # Fmax and the core's LUT / FF / DSP
make fmax P=demo BOARD=basys3   # the same for a Basys3 (8 KiB RAM; build only, not run on a board)
```

`demo.c` shows fib(`SW[4:0]`) in hex on the display and a counter on the LEDs. CPU_RESETN (the red button) is reset.
From WSL, `make prog` passes the board's USB to WSL with usbipd-win by itself (a one-time `usbipd bind` in Windows
is needed first). Boards, memory size and the board flow: [docs/nexys-a7.md](docs/nexys-a7.md).
The memory reads are asynchronous (core interface above), so the RAM is distributed RAM, not block RAM.

<sub>[↑ Contents](#contents)</sub>

## Test

```bash
make selftest              # testbench check with a stand-in core (tb/selftest_core.v)
make test                  # build rv32ui and run every test, prints "N / 40 passed"
make test-one T=add VCD=1  # one test, waveform in build/add.vcd; disassembly in build/tests/add.dump
make progress              # rv32ui grouped into bring-up stages, pass / fail and the next test to work on
make lint WIP=1            # lint without unused-signal warnings while the core is half written
```

`make progress` runs every test on the golden model first and records the instructions it actually executes, then
puts each test in the first bring-up stage after which all of them exist: 0 `simple` (LUI, ADDI, SW, FENCE),
1 result checks (BNE, JAL), 2 immediate ALU, 3 register ALU, 4 branches, JALR and AUIPC, 5 loads and stores.
`make progress PLAN=1` prints the stages without a core.

A failing test prints the riscv-tests case number (`FAIL add: test case 7`); look for `test_7` in `build/tests/add.dump`.
Tools in WSL: `sudo apt install iverilog gcc-riscv64-unknown-elf`. CI runs the same steps on every push.

### Random programs

`sw/gen_random.py` writes random RV32I programs: every computational instruction with random registers and
immediates (edge values drawn more often, `x0` as a possible destination), loads and stores of every width in a data
buffer, forward branches, `JAL` and `JALR` (including odd offsets, to check that bit 0 of the target is cleared),
`FENCE`, and with `CUSTOM=1` also `dot4`, `max4` and `requant`. Each program ends by storing x1..x31, so register
state is compared even without the retire ports. They have no expected result of their own: `make random-test` runs
each one on the core and on the golden model and compares the traces.

```bash
make random-test                       # 50 programs (seeds 1..50), stores and final registers
make random-test RETIRE=1 CUSTOM=1     # every retired instruction too, with the custom instructions
make random-test RAND_SEED=7 RAND_COUNT=1   # rerun one failing seed; files in build/random/rand_7.*
make random-iss                        # the same programs on the golden model alone (checks the generator)
```

To check that the comparison finds real bugs, ten one-line bugs were put into copies of the golden model and run as
the "core" on 60 programs (seeds 1..30 and, with `CUSTOM=1`, 1000..1029); every bug was found. Programs that found it
(2026-11-07):

| Injected bug | Retire + stores | Stores only |
| --- | ---: | ---: |
| `x0` writable | 60 | 58 |
| `sra` as `srl` | 32 | 10 |
| `jalr` keeps bit 0 | 57 | 57 |
| `lh` zero-extends | 57 | 28 |
| `sltiu` immediate not sign-extended | 49 | 20 |
| `bltu` compares signed | 39 | 24 |
| `sh` in the wrong byte lanes | 59 | 59 |
| `auipc` without the PC | 60 | 60 |
| `srai` uses 4 shift bits | 50 | 29 |
| `requant` without rounding (custom programs only) | 7 | 7 |

Comparing every retired instruction finds bugs in more programs and points at the first wrong instruction, so the
retire ports are worth adding to the core.

<sub>[↑ Contents](#contents)</sub>

## Golden model and trace comparison

`sw/iss.py` is an RV32I instruction-set simulator with the same memory map as the testbench.
`make trace` runs a program on the core and on the simulator and reports the first place they differ:

```bash
make iss-test              # every test and C program on the simulator alone (all should pass)
make trace T=add           # compare stores; works with any core
make trace P=fib RETIRE=1  # also compare every retired instruction (needs the ports below)
```

A mismatch prints the instructions before it, the expected and actual result, and a hint
(wrong PC: branch, flush or stall; wrong value: ALU, immediate or forwarding).
Traces are in `build/trace/<name>.ref` (simulator) and `<name>.core` (core).

For `RETIRE=1` the core adds these output ports, driven once per instruction as it completes
(in program order; in a pipeline, from the WB stage). The testbench connects them only when built
with `-DRETIRE_TRACE`, so a core with them still works with `make test`.

| Port | Width | Meaning |
| --- | --- | --- |
| `retire_valid` | 1 | an instruction completes this cycle (not a bubble or a flushed instruction) |
| `retire_pc` | 32 | its PC |
| `retire_insn` | 32 | its instruction word |
| `retire_rd` | 5 | the register it writes, or 0 if none (stores, branches, `FENCE`) |
| `retire_rd_wdata` | 32 | the value written to `retire_rd` |

The run ends at the TOHOST store, so a pipelined core's trace may be up to 4 instructions short; that still counts as a match.

`make spike-check` checks the golden model itself against Spike, the reference RISC-V ISA simulator:
every retired instruction and store of rv32ui, the C programs and random programs (base RV32I;
installation and limits in [docs/spike.md](docs/spike.md)).

`make fuzz` runs the same check as a coverage-guided fuzzer (`sw/fuzz.py`, after TheHuzz and MABFuzz) and
reports ISA-level functional coverage; on this core plain random tests reached more coverage and found
injected golden-model bugs sooner than mutation (results in [docs/ideas/verification.md](docs/ideas/verification.md)).

The top_processor demo:

```bash
make xsim   # Vivado simulator (source settings64.sh first)
make sim    # Icarus Verilog
```

In Vivado, add `rtl/` as design sources and `tb/` as simulation sources. Keep the Vivado project in `vivado/`, which Git ignores.

<sub>[↑ Contents](#contents)</sub>

## dot4 custom instruction

`dot4 rd, rs1, rs2` multiplies the four byte lanes of `rs1` and `rs2` and writes the sum to `rd`.
Encoding: custom-0 opcode `0001011`, R-type, funct3 = 0, funct7 = 0. `rs1` lanes are unsigned (u8 activations)
and `rs2` lanes signed (s8 weights): in the OpenVINO INT8 version of the U-Net, the activations entering every
convolution except the first are unsigned and the weights are symmetric INT8, the same split as Intel VNNI
`vpdpbusd`. `make ... DOT4_ACT=signed` builds the programs for s8 x s8 instead (also flip `DOT4_RS1_SIGNED`
in `sw/iss.py`).
Decided on 2026-12-11 for the RTL: `dot4` does not accumulate into `rd` (that needs a third register-file read
port; an accumulating `dot4` stays in design-notes "Next steps"), and it does not saturate (the result is at most
4 x 255 x 128 = 130,560 in magnitude, 18 bits signed). The RTL gets a `USE_DSP` parameter (four DSP48E1 slices or
LUT multipliers), and `make fmax` measures both.

| Target | What it runs |
| --- | --- |
| `make dot4-iss` | `dot4_test`, `nnops_test`, `conv_ref`, `conv_dot4` on the golden model with `--dot4` (enables all custom-0 instructions) |
| `make dot4-test` | `dot4_test` and `conv_dot4` on `rv32i_core` (needs dot4 in the RTL) |
| `make nnops-test` | `nnops_test` on `rv32i_core` (needs max4 and requant in the RTL) |
| `make block-iss` | the U-Net block benchmark on the golden model, instructions per phase (below) |
| `make regs-test` | generate the register block, C header and map from `sw/regs/regs.json` (draft) and self-check it |
| `make block-refs` | the same five builds, register-file and data-memory references (`sw/iss.py --refs`) |
| `make block-mix` | the same five builds, executed instructions per class: mac, alu, load, store, control, nnop (`sw/iss.py --mix`) |
| `make block-test` | the U-Net block benchmark on `rv32i_core` |
| `make bench` | cycles on the core and instructions on the golden model for each version |

- `sw/c/dot4.h`: `dot4()` through GCC's `.insn r 0x0B, 0, 0, ...` (no compiler change) and the plain C `dot4_ref()`.
- `sw/c/bench/dot4_test.c`: 64 edge-value pairs and 64 pseudo-random pairs against `dot4_ref()`.
- `sw/c/bench/conv.c`: one INT8 3x3 convolution tile in HWC layout (32 input channels, 2x2 outputs, 4 output
  channels, 4,608 MACs; data and checksum from `sw/c/gen_conv.py`), built three ways: plain RV32I (`conv_ref`,
  products through `__mulsi3`), RV32IM (`conv_mul`, golden model only, as a fair baseline with a hardware
  multiplier) and dot4 (`conv_dot4`, 32-bit loads, four MACs per instruction).

### max4 and requant

Two more custom-0 instructions (R-type, funct7 = 0) cover the rest of a U-Net block (conv → ReLU → 2x2 max pool),
so it can be profiled before deciding whether they are worth the hardware. Golden model and tests only for now.

| Instruction | funct3 | Result |
| --- | --- | --- |
| `max4 rd, rs1, rs2` | 1 | `rd[i] = max(rs1[i], rs2[i])` for each unsigned byte lane (u8 max pooling) |
| `requant rd, rs1, rs2` | 2 | `rd = clamp(((rs1 * M + round) >>> shift) + zp, 0, 255)` |

`requant` turns a signed 32-bit accumulator (`rs1`, bias already added) into a u8 activation.
`rs2 = {zp[31:24], 3'b0, shift[20:16], M[15:0]}`, built with `REQUANT_PARAMS(M, shift, zp)`: the scale is
`M / 2^shift` with a u16 `M`, so per-channel scales just load a different `rs2`. `round = 1 << (shift - 1)`
(round half up; 0 when `shift = 0`). With the output zero point at 0 the clamp at 0 is the ReLU.
The bias is an integer at the accumulator's scale (as in TFLite's INT8 scheme), added with one `add` before
`requant`; decided on 2026-12-11 against keeping 8 fractional bits as the dental fixed-point rule does. On the whole
`decoders.3.block.3` layer (8 validation ROIs, 16,777,216 outputs; the dental repository's `riscv_layer_check.py`)
the two differ in 0.023% of the outputs, by 1 LSB at most, and all of the difference comes from the fractional bias
(with the bias rounded to an integer the dental formula matches `requant` exactly); against the float layer the integer
bias is off in 0.854% of the outputs and the fractional bias in 0.844%. A fractional bias cannot be added in software
(the accumulator shifted left by 8 overflows 32 bits) and would widen the product to 40 x 16.
Decided on 2026-12-11 for the RTL: the product uses one DSP48E1, so `rs1` (accumulator + bias) is taken as 25 bits
signed, the width of its A port; there is no saturation in hardware. For arbitrary weights the worst case
(9 x CIN x 255 x 128 plus the bias) fits only up to CIN 57, so `sw/export_layer.py` checks the bound of each real
layer (255 x the sum of a channel's positive or negative weights, plus its bias, over all output channels) and
stops if it does not fit. On the dental fold-0 model: `decoders.3.block.3` (CIN 32) is bounded by 23 bits and
`decoders.3.block.0` (CIN 96) by 24 bits, and on its 112 validation ROIs neither goes past 21 bits.

- `sw/c/nnops.h`: `max4()`, `requant()` through `.insn r 0x0B, 1 / 2, 0, ...`, and the plain C `max4_ref()`, `requant_ref()`.
- `sw/c/bench/nnops_test.c`: 8 hand-computed `requant` results (checks the C reference too), 128 `max4` pairs and
  604 `requant` cases (edge accumulators x edge parameters, then pseudo-random). `make nnops-test` runs it on the core.

### U-Net block benchmark

`sw/c/bench/block.c` runs one encoder block on a small tile: 3x3 convolution with bias → `requant` with ReLU →
2x2 max pooling, u8 activations and s8 weights in HWC layout, per-channel bias and scale. `sw/c/gen_block.py`
generates the data and the expected pooled output (using the golden model's `requant`). The three phases are separate
functions, and `sw/iss.py --profile <dump>` counts the instructions in each, with libgcc helpers (`__mulsi3`,
`__muldi3`) counted toward their caller. `make block-iss` builds five versions and profiles them; `make block-test`
runs all but `block_mul` on the core.

Golden-model instruction counts (2026-11-06), default tile: 32 input channels, 4x4 outputs, 8 output channels, 36,864 MACs:

| Build | Total | conv | requant | pool |
| --- | ---: | ---: | ---: | ---: |
| `block_ref` (RV32I) | 4,522,232 | 4,478,152 | 42,678 | 510 |
| `block_mul` (RV32IM, golden model only) | 276,558 | 269,797 | 5,359 | 510 |
| `block_dot4` (dot4) | 120,341 | 76,261 (63%) | 42,678 (35%) | 510 |
| `block_nn` (dot4 + requant + max4) | 78,503 | 76,261 (97%) | 1,144 | 206 |
| `block_rb` (`block_nn` + 2 x 4 register blocking) | 33,324 | 31,080 (93%) | 1,146 | 206 |

![Golden-model instructions per build of the U-Net block, and the share of convolution, requant and pooling](docs/figures/block_instructions.svg)

- With dot4 alone, `requant` becomes 35% of the block: without the M extension, the 32 x 16-bit product goes through
  `__muldi3` (about 330 instructions per output). The `requant` instruction removes it, 1.5x on the whole block.
  The share shrinks as layers get deeper (conv grows with 9 x CIN, requant does not): with 64 input channels and
  4 output channels it is 23% (`block_dot4` 92,200 vs `block_nn` 71,173 instructions).
- An M extension would do most of the same job (5,359 instructions for requant in `block_mul`), so `requant` is
  mainly worth it on a core without a multiplier, like this one.
- `max4` saves about 300 instructions (under 0.5%); pooling is too small to need hardware.
- In the dot4 inner loop only 1 of 7 instructions is the `dot4` (two `lw`, two `addi` for the pointers, the `add`
  that accumulates, the `bne`). Accumulating into `rd`, post-increment loads and a hardware loop (as in PULP's Xpulp)
  would cut it to 3: the next bottleneck is loads and loop overhead, not multiplies.
- Register blocking, in software only, cuts the convolution 2.45x (76,261 to 31,080 instructions). `block_rb`
  computes 2 output pixels x 4 output channels at a time, so one iteration loads 2 activation and 4 weight words
  and runs 8 `dot4`s (6 loads instead of 16). Its inner loop is 25 instructions for 32 MACs (1.28 MACs per
  instruction, against 4 in 7 = 0.57 before), with no register spills; 8 of the 25 are the `add`s an accumulating
  `dot4` would remove.

The block can also run with the weights of a trained layer: `sw/export_layer.py` folds the BatchNorm into a
3x3 convolution of a PyTorch checkpoint, quantizes it per output channel to s8 and writes JSON, and
`make block-iss BLOCK_WEIGHTS=<file>` (or `block-test`) builds the same five programs from it. The input tile
stays random, so no image is needed. With the dental U-Net's `head.0.block.3` (32 to 32 channels at 512 x 512,
one of its most expensive layers; first 8 output channels) all five builds pass on the golden model, with
instruction counts within 1% of the random-weight ones. The exported weights stay out of the repository.
The deployed slim-decoder version of the model (since 2026-11-18) has no `head.0.block.3`; its layer with the same
32-to-32 3x3 shape is `decoders.3.block.3` at 256 x 256 (`--conv decoders.3.block.3 --bn decoders.3.block.4`).
With its fold-0 weights all five builds pass; `block_nn` and `block_rb` run exactly as many instructions as with
random weights, `block_ref` 5.0% and `block_dot4` 4.6% more, because their software multiplies (`__mulsi3` for
the products in `block_ref`, `__muldi3` for requant in both) loop a number of times that depends on the values.
A tile file from the dental side (a real 8 x 16 input tile of that layer with its halo, 16 output channels and the
layer's calibrated requant scales) also carries the requantized outputs computed there in PyTorch; `gen_block.py`
stops unless the golden model's `requant` gives the same 2,048 values, and it does. On that tile `block_dot4`,
`block_nn` and `block_rb` pass in 2,000,053, 1,263,101 and 528,851 instructions. The core's `requant` (bias
rounded to an integer, shift up to 31) matches the dental integer model without fractional bias exactly; against
the dental fixed-point spec of 2026-11-11 (bias with 8 fractional bits, one rounding, up to a 34-bit shift) 0.023%
of the layer's outputs on 8 real ROIs differ by 1.
`sw/tile_plan.py --board nexys_a7 --mapping build/map_nexys_a7.json` writes the tile chosen for a board to a
mapping file, and `make block-iss MAPPING=build/map_nexys_a7.json` builds that tile.

Golden-model instruction counts (2026-10-27): `conv_ref` 554,542, `conv_mul` 33,779, `conv_dot4` 9,587,
so dot4 executes 3.5x fewer instructions than RV32IM and 58x fewer than plain RV32I. Cycle counts on the core
come from `make bench` once dot4 is in the RTL.

<sub>[↑ Contents](#contents)</sub>

## hls4ml baseline

For the other side of the trade-off in [docs/design-notes.md](docs/design-notes.md), a fixed-function circuit
generated by a tool, the same layer was built with hls4ml 1.3.0 and Vitis HLS / Vivado 2020.2 (2026-11-21): one
6x6x32 input tile, all 32 output channels of the dental U-Net's `head.0.block.3` (147,456 MACs), `io_stream`
(line buffer). Vivado out-of-context synthesis for the Nexys A7 part (`xc7a100tcsg324-1`), 10 ns clock, no I/O
and no AXI wrapper:

| Reuse factor | LUT | FF | DSP | BRAM tiles | Latency per tile (cycles) | Fmax estimate |
| --- | ---: | ---: | ---: | ---: | --- | ---: |
| 32 | 16,365 (26%) | 14,830 | 240 (100%) | 58 | 1,486 - 1,513 | ~127 MHz |
| 72 | 8,309 (13%) | 10,823 | 152 (63%) | 40.5 | 2,817 - 2,881 | ~116 MHz |
| 144 | 7,040 (11%) | 11,163 | 80 (33%) | 33.5 | 5,342 - 5,473 | ~103 MHz |

- All designs are bit-exact with the expected output in C simulation and in RTL co-simulation (output files
  compared, not only the report's "Pass").
- The numbers come from Vitis HLS 2020.2: the `io_stream` RTL that Vitis HLS 2025.2.1 builds for this design gives
  wrong outputs although its C simulation is right.
- 2:4 sparse weights save area only in a fully unrolled design (8-channel tile, reuse factor 1: LUT -31%), where the zero weights
  become constants; with a reuse factor above 1 the weights sit in an array and zeros cost the same.
- The circuit handles one layer shape with its weights built in; the core is programmable. The cycle comparison
  with the core waits for the core's cycle counts.

Full results (the 8-channel and Basys3 design points, the ZedBoard part, HLS estimates against synthesis) and the
scripts are on the [`hls4ml` branch](https://github.com/CHIAYU-max/riscv/blob/hls4ml/docs/hls4ml-baseline.md).
The exported weights stay out of the repository.

<sub>[↑ Contents](#contents)</sub>

## Related work

A packed INT8 dot product in a RISC-V core is not new: PULP's Xpulp extension and the draft P extension have packed
8-bit dot-product instructions, Intel VNNI `vpdpbusd` uses the same u8 x s8 split as `dot4`, and Google's CFU
Playground adds custom units to RISC-V cores on FPGAs for INT8 models. What this project adds is the link to one
workload: the `dot4` signedness and the `requant` format come from the INT8 U-Net I use for dental X-rays, and the
benchmark measures a block of that network.

<sub>[↑ Contents](#contents)</sub>

## Future work

- Cycle counts, LUT / FF / DSP and Fmax on the FPGA with and without each instruction.
- An accumulating `dot4` and post-increment loads, with LLVM support so that C code uses them.
- A comparison with a small memory-mapped convolution coprocessor on the same layer.

The limits of this approach, when a loosely-coupled accelerator fits better, and the detailed plan are in
[docs/design-notes.md](docs/design-notes.md).

<sub>[↑ Contents](#contents)</sub>

## Credits

The ALU, register file and control FSM in `rtl/` are my own, and the core and the `dot4`
RTL will be. The verification environment (`tb/tb_core.v`, `sw/`, CI), the golden model, the C runtime and test
programs, the FPGA top levels, build and programming scripts (`fpga/`), the `dot4` tests and benchmark, and the hls4ml scripts (`hls/` on the `hls4ml` branch) were
written with an AI assistant (Claude).

<sub>[↑ Contents](#contents)</sub>
