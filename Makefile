# make test      build riscv-tests (rv32ui) and run them on rv32i_core (Icarus Verilog)
# make progress  rv32ui grouped into bring-up stages by the instructions each test needs, with pass / fail
#                on rv32i_core and the next test to work on; PLAN=1 prints the stages without a core
# make test-one T=add [VCD=1]   run one test; VCD=1 writes build/add.vcd
# make selftest  check the testbench with a stand-in core (needs only iverilog)
# make c-test    build the C programs in sw/c/programs and run them on rv32i_core
# make c-one P=fib [VCD=1]      run one C program
# make trace T=add | P=fib [RETIRE=1]   run the core and the golden model (sw/iss.py) and compare
#                stores; RETIRE=1 also compares every retired instruction (needs the retire_* ports)
# make iss-test  run all tests and C programs on the golden model alone (checks sw/iss.py)
# make random-test [RAND_COUNT=50] [RAND_SEED=1] [CUSTOM=1] [RETIRE=1]   random programs, core vs golden model
# make random-iss  the same random programs on the golden model alone (checks the generator)
# make spike-check [RAND_COUNT=50] [RAND_SEED=1]   the golden model against Spike, every retired instruction
#                and store: rv32ui, the C programs and random programs (base RV32I only; docs/spike.md)
# make fuzz [FUZZ_POLICY=random] [FUZZ_TESTS=1600] [RAND_SEED=1]   coverage-guided differential fuzzing (sw/fuzz.py):
#                golden model vs Spike, ISA-level functional coverage in build/fuzz/; policies random, rr, ucb,
#                exp3, ucb-dep (docs/ideas/verification.md, "Ideas taken from TheHuzz, HyPFuzz and MABFuzz")
# make fuzz-eval  compare the policies: coverage and tests-to-detection of ten injected golden-model bugs
# make dot4-iss  run the dot4 and max4 / requant tests and both convolution benchmarks on the golden model (--dot4)
# make dot4-test run the dot4 test and conv_dot4 on rv32i_core (needs dot4 in the RTL)
# make nnops-test run the max4 / requant test on rv32i_core (needs both in the RTL)
# make block-iss instructions per phase of the U-Net block benchmark (conv, requant, pool) on the golden model
# make block-test the U-Net block benchmark on rv32i_core (cycles)
# make bench     cycles (core) and instructions (golden model) for conv_ref vs conv_dot4
# make bit P=demo [BOARD=nexys_a7] [MHZ=25] [MEM_KIB=32]   Vivado bitstream with program P in memory;
#                BOARD = nexys_a7 (main board), basys3 or zedboard (build only for now; PL only, needs the
#                Zynq-7000 devices in Vivado) (fpga/boards.tcl, docs/nexys-a7.md)
#                (output in build/fpga/<board>/; Vivado from PATH, else /Xilinx/2025.2.1, see VIVADO below)
# make fmax P=demo [BOARD=nexys_a7] [FMAX_MHZ=50] [MEM_KIB=32] [CORE=...]   place and route, report Fmax and
#                the core's LUT / FF / DSP (no bitstream; output in build/fmax/<board>/)
#                bit and fmax also take CORE=<files> (default: the core in rtl/) and HEX=<image> (default: program P)
# make prog [BOARD=nexys_a7]    program the board over JTAG with the bitstream from make bit; attaches the
#                board's USB to WSL first if needed (fpga/attach_usb.sh). Build and program in one go:
#                make bit prog P=demo BOARD=nexys_a7
# make xsim     top_processor demo, Vivado simulator (source Vivado's settings64.sh first)
# make sim       top_processor demo, Icarus Verilog
# make lint [WIP=1]  Verilator lint of the core sources (rtl/*.sv and rtl/*.v); WIP=1 hides unused-signal and
#                unused-parameter warnings while the core is half written (the CI and the final check use plain lint)
# SIM=verilator  every target that runs the core (test, c-test, trace, random-test, block-test, bench, selftest, ...)
#                uses a Verilator build of the same testbench instead of Icarus (build/vl/; faster on long programs,
#                slower to compile), e.g. make test SIM=verilator, make random-test SIM=verilator RETIRE=1
# Tools (WSL): sudo apt install iverilog verilator gcc-riscv64-unknown-elf

RISCV_PREFIX ?= riscv64-unknown-elf-
CC      := $(RISCV_PREFIX)gcc
OBJCOPY := $(RISCV_PREFIX)objcopy
OBJDUMP := $(RISCV_PREFIX)objdump
CFLAGS  := -march=rv32i -mabi=ilp32 -static -nostdlib -nostartfiles -T sw/env/link.ld

ISA_DIR := third_party/riscv-tests/isa
# Not included: fence_i (self-modifying code; a pipelined core needs to flush for it)
# and ma_data (misaligned accesses, which RV32I may trap on instead of supporting).
RV32UI ?= simple add addi and andi auipc beq bge bgeu blt bltu bne jal jalr \
          lb lbu lh lhu lw lui or ori sb sh sw sll slli slt slti sltiu sltu \
          sra srai srl srli sub xor xori ld_st st_ld
TEST_HEX := $(addprefix build/tests/,$(addsuffix .hex,$(RV32UI)))

# Core sources: everything in rtl/ except the top_processor demo. SystemVerilog packages (rtl/*_pkg.sv)
# come first so that the modules importing them compile.
CORE_RTL := $(wildcard rtl/*_pkg.sv) $(filter-out rtl/%_pkg.sv,$(wildcard rtl/*.sv)) $(filter-out rtl/top_processor.v,$(wildcard rtl/*.v))

# top_processor demo
DEMO_RTL := $(wildcard rtl/*.v)
DEMO_TB  := tb/tb_reg32x32.v
DEMO_TOP := tb_top_processor

# Simulator for the core testbench (tb/tb_core.v): icarus (default) or verilator. RUN_SIM runs a compiled image
# in the Makefile; the scripts in sw/ tell the two kinds apart themselves (sw/simcmd.sh, sw/simcmd.py).
SIM ?= icarus
ifeq ($(SIM),verilator)
SIM_DIR := build/vl
RUN_SIM :=
else
SIM_DIR := build
RUN_SIM := vvp -n
endif
SIM_CORE        := $(SIM_DIR)/sim_core
SIM_CORE_RETIRE := $(SIM_DIR)/sim_core_retire
# Lint is make lint's job, so the simulation build hides lint and style warnings; --trace for +VCD
VERILATOR_SIM := verilator --binary --timing --trace -O2 -Wno-lint -Wno-style --top-module tb_core

# C programs (sw/c): crt0 + libgcc for multiply / divide; main's return value goes to TOHOST
C_CFLAGS := -march=rv32i -mabi=ilp32 -O2 -ffreestanding -nostdlib -nostartfiles -T sw/c/link.ld -Wl,--no-warn-rwx-segments
C_PROGS  ?= sum fib sort muldiv putc
C_HEX    := $(addprefix build/c/,$(addsuffix .hex,$(C_PROGS)))
MHZ      ?= 25
BOARD    ?= nexys_a7
# RAM on the board: 32 KiB (Nexys A7, the main board), 8 KiB on the Basys3 (its distributed-RAM limit;
# build-only, the C programs link for 32 KiB and do not run there)
MEM_KIB  ?= $(if $(filter basys3,$(BOARD)),8,32)
# USB-JTAG id that make prog attaches to WSL. The ZedBoard's is a guess (FTDI 0403:6014, not checked):
# confirm with usbipd list when the board is plugged in and override with USB_ID=vendor:product.
USB_ID   ?= $(if $(filter zedboard,$(BOARD)),0403:6014,0403:6010)
# Vivado: the one in PATH (after sourcing settings64.sh), else the WSL install; bin/vivado sets up its own
# environment, so sourcing is not needed for bit / fmax / prog
VIVADO   ?= $(or $(shell command -v vivado 2>/dev/null),/Xilinx/2025.2.1/Vivado/bin/vivado)

test: $(SIM_CORE) $(TEST_HEX)
	sw/run_tests.sh $(SIM_CORE) $(TEST_HEX)

c-test: $(SIM_CORE) $(C_HEX)
	sw/run_tests.sh $(SIM_CORE) $(C_HEX)

c-one: $(SIM_CORE) build/c/$(P).hex
	$(RUN_SIM) $(SIM_CORE) +HEX=build/c/$(P).hex +NAME=$(P) $(if $(VCD),+VCD)

build/c/%.elf: sw/c/programs/%.c sw/c/crt0.S sw/c/link.ld sw/c/mmio.h
	mkdir -p build/c
	$(CC) $(C_CFLAGS) sw/c/crt0.S $< -lgcc -o $@

build/c/%.hex: build/c/%.elf
	$(OBJCOPY) -O binary $< $(@:.hex=.bin)
	python3 sw/bin2hex.py $(@:.hex=.bin) $@
	$(OBJDUMP) -d $< > $(@:.hex=.dump)

# CORE overrides the core sources, e.g. CORE=tb/selftest_core.v to check the scripts without rv32i_core.v
# HEX overrides the memory image, e.g. HEX=tb/selftest.hex (what the stand-in core expects at address 0)
CORE    ?= $(CORE_RTL)
BIT_HEX  = $(or $(HEX),build/c/$(P).hex)
bit: $(BIT_HEX)
	$(VIVADO) -mode batch -nojournal -log build/fpga_build.log -source fpga/build.tcl \
	    -tclargs $(BOARD) $(BIT_HEX) $(MHZ) $(MEM_KIB) $(CORE)

FMAX_MHZ ?= 50
fmax: $(BIT_HEX)
	$(VIVADO) -mode batch -nojournal -log build/fmax.log -source fpga/fmax.tcl \
	    -tclargs $(BOARD) $(BIT_HEX) $(FMAX_MHZ) $(MEM_KIB) $(CORE) | grep FMAX_DONE

# Program the board over JTAG with build/fpga/<board>/<top>.bit (from make bit). In WSL the board's USB is
# attached with usbipd-win first if it is not visible (the one-time usbipd bind is manual; docs/nexys-a7.md).
prog:
	@if grep -qi microsoft /proc/version 2>/dev/null; then bash fpga/attach_usb.sh $(USB_ID); fi
	$(VIVADO) -mode batch -nojournal -log build/program.log -source fpga/program.tcl \
	    -tclargs $(BOARD) > build/program.out 2>&1 || true
	@grep -E '^(PROGRAM_DONE|PROGRAM_ERROR|ERROR)' build/program.out; grep -q '^PROGRAM_DONE' build/program.out

progress: $(if $(PLAN),,$(SIM_CORE)) $(TEST_HEX)
	@python3 sw/progress.py $(if $(PLAN),,--sim $(SIM_CORE)) $(TEST_HEX)

test-one: $(SIM_CORE) build/tests/$(T).hex
	$(RUN_SIM) $(SIM_CORE) +HEX=build/tests/$(T).hex +NAME=$(T) $(if $(VCD),+VCD)

TRACE_NAME = $(or $(T),$(P))
TRACE_HEX  = $(if $(T),build/tests/$(T).hex,build/c/$(P).hex)
TRACE_SIM  = $(if $(RETIRE),$(SIM_CORE_RETIRE),$(SIM_CORE))

# The simulator and the golden model may both report FAIL; the comparison decides
trace: $(TRACE_SIM) $(TRACE_HEX)
	mkdir -p build/trace
	-$(RUN_SIM) $(TRACE_SIM) +HEX=$(TRACE_HEX) +NAME=$(TRACE_NAME) +TRACE=build/trace/$(TRACE_NAME).core $(if $(VCD),+VCD)
	-python3 sw/iss.py $(TRACE_HEX) --trace build/trace/$(TRACE_NAME).ref
	python3 sw/trace_diff.py build/trace/$(TRACE_NAME).ref build/trace/$(TRACE_NAME).core --dump $(TRACE_HEX:.hex=.dump)

# Random programs (sw/gen_random.py): random-iss checks the generator on the golden model alone,
# random-test compares the core with the golden model (RETIRE=1 also compares every retired instruction).
# CUSTOM=1 adds dot4, max4 and requant. Failing programs stay in build/random/ for debugging.
RAND_SEED  ?= 1
RAND_COUNT ?= 50
RAND_LEN   ?= 300
RAND_ARGS   = --seed $(RAND_SEED) --count $(RAND_COUNT) --length $(RAND_LEN) $(if $(CUSTOM),--custom)

random-iss:
	sw/run_random.sh $(RAND_ARGS)

random-test: $(TRACE_SIM)
	sw/run_random.sh --sim $(TRACE_SIM) $(RAND_ARGS)

# Golden model against Spike (docs/spike.md): Spike is an independent RV32I reference, so a bug shared
# by sw/iss.py and the core shows up here. Base RV32I only (no CUSTOM).
spike-check: $(TEST_HEX) $(C_HEX)
	sw/spike_check.sh $(TEST_HEX:.hex=.elf) $(C_HEX:.hex=.elf)
	sw/run_random.sh --spike --seed $(RAND_SEED) --count $(RAND_COUNT) --length $(RAND_LEN)

FUZZ_POLICY ?= random
FUZZ_TESTS  ?= 1600
fuzz:
	python3 sw/fuzz.py --policy $(FUZZ_POLICY) --tests $(FUZZ_TESTS) --seed $(RAND_SEED)

fuzz-eval:
	python3 sw/fuzz_bugs.py

iss-test: $(TEST_HEX) $(C_HEX)
	@fail=0; for hex in $^; do python3 sw/iss.py $$hex || fail=1; done; exit $$fail

tests: $(TEST_HEX)

# dot4 custom instruction (README "dot4 custom instruction"). Kept out of c-test: a core
# without dot4 must still pass everything else. dot4 is u8 x s8; DOT4_ACT=signed builds the
# programs for s8 x s8 instead (also set DOT4_RS1_SIGNED = True in sw/iss.py).
DOT4_HEX    := build/c/dot4_test.hex build/c/nnops_test.hex build/c/conv_ref.hex build/c/conv_dot4.hex
BENCH_STEPS ?= 3000000
DOT4_ACT    ?= unsigned

build/c/conv_data.h: sw/c/gen_conv.py
	mkdir -p build/c
	python3 $< --out $@ $(if $(filter unsigned,$(DOT4_ACT)),--unsigned-act)

build/c/dot4_test.elf: sw/c/bench/dot4_test.c sw/c/dot4.h sw/c/crt0.S sw/c/link.ld
	mkdir -p build/c
	$(CC) $(C_CFLAGS) $(if $(filter signed,$(DOT4_ACT)),-DDOT4_RS1_SIGNED=1) sw/c/crt0.S $< -lgcc -o $@

# max4 and requant (sw/c/nnops.h)
build/c/nnops_test.elf: sw/c/bench/nnops_test.c sw/c/nnops.h sw/c/crt0.S sw/c/link.ld
	mkdir -p build/c
	$(CC) $(C_CFLAGS) sw/c/crt0.S $< -lgcc -o $@

build/c/conv_ref.elf: sw/c/bench/conv.c build/c/conv_data.h sw/c/crt0.S sw/c/link.ld
	$(CC) $(C_CFLAGS) -Ibuild/c sw/c/crt0.S $< -lgcc -o $@

# Baseline with a hardware multiplier (RV32IM, mul only): golden model only, rv32i_core has no M extension
build/c/conv_mul.elf: sw/c/bench/conv.c build/c/conv_data.h sw/c/crt0.S sw/c/link.ld
	$(CC) $(subst -march=rv32i ,-march=rv32im ,$(C_CFLAGS)) -Ibuild/c sw/c/crt0.S $< -lgcc -o $@

build/c/conv_dot4.elf: sw/c/bench/conv.c build/c/conv_data.h sw/c/dot4.h sw/c/crt0.S sw/c/link.ld
	$(CC) $(C_CFLAGS) -Ibuild/c -DUSE_DOT4 sw/c/crt0.S $< -lgcc -o $@

# U-Net block benchmark (conv -> requant + ReLU -> 2x2 max pool), five builds of sw/c/bench/block.c
BLOCK_HEX   := build/c/block_ref.hex build/c/block_mul.hex build/c/block_dot4.hex build/c/block_nn.hex build/c/block_rb.hex
BLOCK_STEPS ?= 10000000
BLOCK_DEPS  := sw/c/bench/block.c build/c/block_data.h sw/c/dot4.h sw/c/nnops.h sw/c/crt0.S sw/c/link.ld

# BLOCK_WEIGHTS=<layer.json> (sw/export_layer.py) uses a trained layer instead of random weights; block_args
# changes whenever the generator arguments do, so switching back and forth rebuilds the data
# BLOCK_SHAPE="--oh 8 --ow 8 --cout 8" sets the tile shape (sw/tile_plan.py uses it); BLOCK_SPARSE=1 forces 2:4
# on random weights (sparse-iss)
# MAPPING=<file> (sw/tile_plan.py --mapping) takes the tile shape from a board's mapping file
ifdef MAPPING
BLOCK_SHAPE := $(shell python3 -c "import json; print(json.load(open('$(MAPPING)'))['block_shape'])")
endif
BLOCK_GEN_ARGS := $(if $(BLOCK_WEIGHTS),--weights $(BLOCK_WEIGHTS)) $(BLOCK_SHAPE) $(if $(BLOCK_SPARSE),--sparse24)
build/c/block_args: FORCE
	@mkdir -p build/c; echo '$(BLOCK_GEN_ARGS)' | cmp -s - $@ || echo '$(BLOCK_GEN_ARGS)' > $@

build/c/block_data.h: sw/c/gen_block.py sw/iss.py build/c/block_args $(BLOCK_WEIGHTS)
	mkdir -p build/c
	python3 $< --out $@ $(BLOCK_GEN_ARGS)

build/c/block_ref.elf: $(BLOCK_DEPS)
	$(CC) $(C_CFLAGS) -Ibuild/c sw/c/crt0.S $< -lgcc -o $@

build/c/block_mul.elf: $(BLOCK_DEPS)
	$(CC) $(subst -march=rv32i ,-march=rv32im ,$(C_CFLAGS)) -Ibuild/c sw/c/crt0.S $< -lgcc -o $@

build/c/block_dot4.elf: $(BLOCK_DEPS)
	$(CC) $(C_CFLAGS) -Ibuild/c -DUSE_DOT4 sw/c/crt0.S $< -lgcc -o $@

build/c/block_nn.elf: $(BLOCK_DEPS)
	$(CC) $(C_CFLAGS) -Ibuild/c -DUSE_NNOPS sw/c/crt0.S $< -lgcc -o $@

# block_nn with a 2 x 4 register block in the convolution (software only)
build/c/block_rb.elf: $(BLOCK_DEPS)
	$(CC) $(C_CFLAGS) -Ibuild/c -DUSE_RB sw/c/crt0.S $< -lgcc -o $@

# 2:4 sparse convolutions (golden model only; need 2:4 weights: BLOCK_WEIGHTS of a 2:4 model, or random weights
# with BLOCK_SPARSE=1). sparse-iss counts instructions per phase for block_nn, block_sa and block_sb.
build/c/block_sa.elf: $(BLOCK_DEPS) sw/c/sdot.h
	$(CC) $(C_CFLAGS) -Ibuild/c -DUSE_SDOT4 sw/c/crt0.S $< -lgcc -o $@

build/c/block_sb.elf: $(BLOCK_DEPS) sw/c/sdot.h
	$(CC) $(C_CFLAGS) -Ibuild/c -DUSE_SDOT8 sw/c/crt0.S $< -lgcc -o $@

sparse-iss: build/c/block_nn.hex build/c/block_sa.hex build/c/block_sb.hex
	@fail=0; for hex in $^; do \
	    python3 sw/iss.py --dot4 --max-steps $(BLOCK_STEPS) --profile $${hex%.hex}.dump $$hex || fail=1; \
	done; exit $$fail

# Instructions per phase on the golden model (--mul only matters for block_mul)
block-iss: $(BLOCK_HEX)
	@fail=0; for hex in $^; do \
	    python3 sw/iss.py --dot4 --mul --max-steps $(BLOCK_STEPS) --profile $${hex%.hex}.dump $$hex || fail=1; \
	done; exit $$fail

# Register-file and data-memory references per build on the golden model (sw/iss.py --refs; Merrimac-style
# references per level, docs/ideas/cost-models-and-memory.md "Ideas taken from Merrimac and Imagine", item 1)
block-refs: $(BLOCK_HEX)
	@fail=0; for hex in $^; do \
	    out=$$(python3 sw/iss.py --dot4 --mul --refs --profile $${hex%.hex}.dump --max-steps $(BLOCK_STEPS) $$hex) || fail=1; \
	    echo "$$out" | grep -E '^(refs|FAIL|TIMEOUT|ILLEGAL|BADADDR)'; \
	done; exit $$fail

# Executed instructions per class (sw/iss.py --mix: mac, alu, load, store, control, nnop) per build and phase
# (docs/ideas/research-groups.md, "Ideas taken from NC State work", item 9: one row per acceleration step)
block-mix: $(BLOCK_HEX)
	@fail=0; for hex in $^; do \
	    out=$$(python3 sw/iss.py --dot4 --mul --mix --profile $${hex%.hex}.dump --max-steps $(BLOCK_STEPS) $$hex) || fail=1; \
	    echo "$$out" | grep -E '^(mix|FAIL|TIMEOUT|ILLEGAL|BADADDR)'; \
	done; exit $$fail

# On rv32i_core: block_ref needs only RV32I, block_dot4 also dot4, block_nn and block_rb all three custom instructions
block-test: $(SIM_CORE) build/c/block_ref.hex build/c/block_dot4.hex build/c/block_nn.hex build/c/block_rb.hex
	@for p in block_ref block_dot4 block_nn block_rb; do \
	    $(RUN_SIM) $(SIM_CORE) +HEX=build/c/$$p.hex +NAME=$$p +MAX_CYCLES=$(BLOCK_STEPS) | grep -E '^(PASS|FAIL|TIMEOUT|BADADDR|ERROR)'; \
	done

dot4-iss: $(DOT4_HEX)
	@fail=0; for hex in $^; do python3 sw/iss.py --dot4 --max-steps $(BENCH_STEPS) $$hex || fail=1; done; exit $$fail

dot4-test: $(SIM_CORE) build/c/dot4_test.hex build/c/conv_dot4.hex
	sw/run_tests.sh $(SIM_CORE) build/c/dot4_test.hex build/c/conv_dot4.hex

nnops-test: $(SIM_CORE) build/c/nnops_test.hex
	sw/run_tests.sh $(SIM_CORE) build/c/nnops_test.hex

bench: $(SIM_CORE) build/c/conv_ref.hex build/c/conv_mul.hex build/c/conv_dot4.hex
	@python3 sw/iss.py --mul --max-steps $(BENCH_STEPS) build/c/conv_mul.hex
	@for p in conv_ref conv_dot4; do \
	    $(RUN_SIM) $(SIM_CORE) +HEX=build/c/$$p.hex +NAME=$$p +MAX_CYCLES=$(BENCH_STEPS) | grep -E '^(PASS|FAIL|TIMEOUT|BADADDR|ERROR)'; \
	    python3 sw/iss.py --dot4 --max-steps $(BENCH_STEPS) build/c/$$p.hex; \
	done

# Lint the core with Verilator (catches latches, width mismatches and unused signals that Icarus accepts)
# WIP=1: unused signals / parameters are expected while the decoder and datapath are being filled in
LINT_WIP := $(if $(WIP),-Wno-UNUSEDSIGNAL -Wno-UNUSEDPARAM)
# Register table (DRAFT until the 2/20 session): sw/regs/regs.json -> build/regs/soc_regs.{sv,h,md}
REGS_OUT := build/regs/soc_regs.sv build/regs/soc_regs.h build/regs/soc_regs.md
$(REGS_OUT) &: sw/regs/regs.json sw/regs/regtool.py
	python3 sw/regs/regtool.py sw/regs/regs.json --out build/regs
regs: $(REGS_OUT)
regs-test: $(REGS_OUT) tb/tb_soc_regs.sv
	verilator --lint-only -Wall --top-module soc_regs build/regs/soc_regs.sv
	iverilog -g2012 -Wall -s tb_soc_regs -o build/regs/sim_soc_regs tb/tb_soc_regs.sv build/regs/soc_regs.sv
	vvp -n build/regs/sim_soc_regs | grep -E '^(PASS|FAIL)'; vvp -n build/regs/sim_soc_regs | grep -q '^PASS'

lint:
	verilator --lint-only -Wall -Wno-DECLFILENAME $(LINT_WIP) --top-module rv32i_core $(CORE_RTL)

build/sim_core: tb/tb_core.v $(CORE_RTL)
	mkdir -p build
	iverilog -g2012 -Wall -s tb_core -o $@ tb/tb_core.v $(CORE_RTL)

build/sim_core_retire: tb/tb_core.v $(CORE_RTL)
	mkdir -p build
	iverilog -g2012 -Wall -DRETIRE_TRACE -s tb_core -o $@ tb/tb_core.v $(CORE_RTL)

build/vl/sim_core: tb/tb_core.v $(CORE_RTL)
	mkdir -p build/vl
	$(VERILATOR_SIM) -Mdir build/vl/obj_core -o ../sim_core tb/tb_core.v $(CORE_RTL)

build/vl/sim_core_retire: tb/tb_core.v $(CORE_RTL)
	mkdir -p build/vl
	$(VERILATOR_SIM) -DRETIRE_TRACE -Mdir build/vl/obj_core_retire -o ../sim_core_retire tb/tb_core.v $(CORE_RTL)

build/tests/%.elf: $(ISA_DIR)/rv32ui/%.S sw/env/riscv_test.h sw/env/link.ld
	mkdir -p build/tests
	$(CC) $(CFLAGS) -Isw/env -I$(ISA_DIR)/macros/scalar $< -o $@

build/tests/%.hex: build/tests/%.elf
	$(OBJCOPY) -O binary $< $(@:.hex=.bin)
	python3 sw/bin2hex.py $(@:.hex=.bin) $@
	$(OBJDUMP) -d $< > $(@:.hex=.dump)

selftest:
	mkdir -p $(SIM_DIR)
ifeq ($(SIM),verilator)
	$(VERILATOR_SIM) -Mdir build/vl/obj_selftest -o ../sim_selftest tb/tb_core.v tb/selftest_core.v
else
	iverilog -g2012 -Wall -s tb_core -o build/sim_selftest tb/tb_core.v tb/selftest_core.v
endif
	sw/run_tests.sh $(SIM_DIR)/sim_selftest tb/selftest.hex

xsim:
	mkdir -p build && cp tb/init.dat build/
	cd build && xvlog $(addprefix ../,$(DEMO_RTL) $(DEMO_TB)) && xelab -debug typical $(DEMO_TOP) -s sim && xsim sim -runall

sim:
	mkdir -p build && cp tb/init.dat build/
	iverilog -g2012 -o build/sim $(DEMO_RTL) $(DEMO_TB)
	cd build && vvp sim

clean:
	rm -rf build

.PHONY: FORCE regs regs-test lint progress random-iss random-test spike-check fuzz fuzz-eval test test-one tests c-test c-one trace iss-test dot4-iss dot4-test nnops-test block-iss block-refs block-mix block-test bench bit fmax prog selftest xsim sim clean
.PRECIOUS: build/tests/%.elf build/c/%.elf
