# Ideas: Research groups

Notes on other work, moved here from `docs/design-notes.md` on 2026-12-20 without changes to their text. Each
section records what was taken when that work was reviewed; dates inside a section are the dates of that review,
and [design-notes.md](../design-notes.md), "Next steps", decides when anything happens. Measured results are indexed
in [results.md](../results.md).

Status as of 2026-12-20: **done** (implemented, measured or checked), **scheduled** (in Next steps, main line or
after it), **backlog** (no date: "If time allows", the research direction, or later), **note** (background, no
action), **not taken**.

| Section | Item | Idea | Status |
| --- | --- | --- | --- |
| Duet, DICE, MFSA and CacheFlex | 1 | One datapath for INT8 and INT4 | backlog |
| Duet, DICE, MFSA and CacheFlex | 2 | Core-to-coprocessor microbenchmark | backlog |
| Duet, DICE, MFSA and CacheFlex | 3 | Energy split by structure | scheduled |
| Duet, DICE, MFSA and CacheFlex | 4 | One SRAM, two roles | backlog |
| UT Austin | 1 | 2:4 processing element in the coprocessor | backlog |
| UT Austin | 2 | Sparse dot-product instruction | done |
| UT Austin | 3 | One N:M level per layer | done |
| UT Austin | 4 | Tiles sized by a memory predictor | done |
| UT Austin | 5 | INT32 partial sums, one requant | note |
| UT Austin | 6 | Buffer sizes from an analytical model | backlog |
| UT Austin | 7 | Energy: compute against data movement | backlog |
| UT Austin | 8 | Coupling levels and the offload test | scheduled |
| ASU | 1 | Core moves data, array does MACs | backlog |
| ASU | 2 | Sparsity for capacity | backlog |
| ASU | 3 | Activation bandwidth sets the 2:4 ceiling | done |
| ASU | 4 | Calibrate on one layer, report held-out error | scheduled |
| ASU | 5 | One measurement boundary | note |
| ASU | 6 | Split MACs between DSP and LUT | backlog |
| ASU | 7 | Name coupling points by inference style | note |
| UT Dallas | 1 | HLS estimates are not implementation numbers | done |
| UT Dallas | 2 | Verify the HLS tool; minimal repro | scheduled |
| UT Dallas | 3 | Small synthesized reuse-factor sweep | scheduled |
| UT Dallas | 4 | Medical U-Net on FPGA as a reference | backlog |
| UT Dallas | 5 | Nsight Compute counters | backlog |
| UT Dallas | 6 | Hardware feature to measurement table | done |
| UT Dallas | 7 | Stages per cycle cost power | scheduled |
| NC State | 1 | Data-supply agent | backlog |
| NC State | 2 | Size the slower unit by width x clock ratio | backlog |
| NC State | 3 | Watchdog and disable switch | backlog |
| NC State | 4 | Power from real switching activity | scheduled |
| NC State | 5 | Frequency-independent power metric | scheduled |
| NC State | 6 | Separate setup from transfer cost | backlog |
| NC State | 7 | A mux in the memory path is not free | backlog |
| NC State | 8 | Register-file clock gating, third read port | scheduled |
| NC State | 9 | Re-profile after each step | done |
| NC State | 10 | Energy from access counts | scheduled |
| NC State | 11 | Configure once, start many | backlog |
| NC State | 12 | Flexibility has a measured price | note |
| NC State | 13 | Narrow cores spend power in the register file | scheduled |
| NC State | 14 | Disable unused lanes before the load | note |
| NC State | 15 | On-chip XADC sensors | backlog |
| UC Irvine | 1 | Conversion ratio of 2:4 | done |
| UC Irvine | 2 | Non-GEMM share | done |
| UC Irvine | 3 | Extension cost in mux / control rows | scheduled |
| UC Irvine | 4 | Register pairs for wide operands | backlog |
| UC Irvine | 5 | Two dataflows chosen per layer | backlog |
| UC Irvine | 6 | One table across levels | scheduled |
| UC Irvine | 7 | Local against shared memory, WFI against polling | backlog |
| UC Irvine | 8 | Do the weights fit on chip? | done |
| UC Irvine | 9 | Split by character: ARM against fabric | backlog |
| UC Irvine | 10 | Requant streamed at the coprocessor output | backlog |
| UC Irvine | 11 | The model also estimates resources | backlog |
| UC Irvine | 12 | Per-layer dense / 2:4 bit | backlog |
| UC Irvine | 13 | Precision-scaling throughput | backlog |
| UC Irvine | 14 | Layer fusion in the model | backlog |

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
   -0.010 mf Dice for 48.5% fewer effective MACs, passing (these changes are against the 2:4 model, 20.77 to 10.7 G;
   against the dense model's 40.91 G the cut is about 74%); the 15 tolerant layers alone end at -1.07 points (CI
   -2.33 to +0.18), just failing, which looks like single-seed noise. So a no-fine-tuning scan does not predict the
   fine-tuned result, and 1:4 has seed-0 FP32 support: the coprocessor keeps the dense, 2:4 and 1:4 modes of item 1
   (1:4 halves the effective MACs again on the same processing elements). 1:4 with INT8 QAT, over five seeds
   (2026-11-21, `run_nm14_int8.sh`, criterion set before the run), matches dense INT8 on the CV folds: -0.04 points
   of hit rate (CI -0.88 to +0.81) and -0.005 mf Dice (CI -0.011 to +0.001); against 2:4 with INT8 it is -0.54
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
