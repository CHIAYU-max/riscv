# Ideas: Cost models and memory systems

Notes on other work, moved here from `docs/design-notes.md` on 2026-12-20 without changes to their text. Each
section records what was taken when that work was reviewed; dates inside a section are the dates of that review,
and [design-notes.md](../design-notes.md), "Next steps", decides when anything happens. Measured results are indexed
in [results.md](../results.md).

Status as of 2026-12-20: **done** (implemented, measured or checked), **scheduled** (in Next steps, main line or
after it), **backlog** (no date: "If time allows", the research direction, or later), **note** (background, no
action), **not taken**.

| Section | Item | Idea | Status |
| --- | --- | --- | --- |
| ReaLLM and Chiplet Cloud | 1 | Per-layer cost model up to a whole X-ray | backlog |
| ReaLLM and Chiplet Cloud | 2 | One final metric plus a design sweep | backlog |
| ReaLLM and Chiplet Cloud | 3 | Weights in on-chip SRAM, 2:4 for capacity | backlog |
| Merrimac and Imagine | 1 | References per level | done |
| Merrimac and Imagine | 2 | Command queue with dependency bits | backlog |
| Merrimac and Imagine | 3 | Tiles sized for three buffers | backlog |
| Merrimac and Imagine | 4 | Skip connections as long-range traffic | done |
| Merrimac and Imagine | 5 | One bank per lane | backlog |
| Merrimac and Imagine | 6 | DMA address modes | backlog |
| Merrimac and Imagine | 7 | Balance by marginal gain | backlog |
| HPS | 1 | Three tiers as the coupling frame | note |
| HPS | 2 | Non-blocking long-latency instructions | backlog |
| HPS | 3 | Check at the retire point | note |
| Sequoia | 1 | Memory tree and mapping file per board | done (Nexys A7, Basys3; ZedBoard after its bring-up) |
| Sequoia | 2 | Coupling points as leaf variants | backlog |
| Sequoia | 3 | Call-by-value-result command semantics | backlog |
| Sequoia | 4 | Halo tiles as blocks | backlog |
| Sequoia | 5 | Double buffering as a mapping option | backlog |
| Sequoia | 6 | Time split three ways | scheduled |
| Sequoia | 7 | Tunables as a search space | backlog |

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
