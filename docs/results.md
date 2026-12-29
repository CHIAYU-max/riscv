# Measured results

Index of the results this project has measured or computed so far, newest first. The full text, with the setup and
the criteria set before each run, stays in the section named in the last column; this table only says what was found
and where. "Golden model" means instruction counts from `sw/iss.py`, not cycles on the core; "analytical" means a
model, not a board. Add a row here whenever a result is written into one of the `docs/ideas/` sections.

| Date | What | Main numbers | How | Full text |
| --- | --- | --- | --- | --- |
| 2026-12-11 | riscv-arch-test (ACT4) on a core without CSRs | 39 / 39 RV32I tests pass on the golden model with 256 KiB RAM; ACT4 catches 9 of the 10 planted bugs, rv32ui all 10 | ACT4 `4e22036`, config in `~/tools/act4-config/rv32i-dot4` | [verification](ideas/verification.md), ca2026-mycpu item 1 |
| 2026-11-29 | Conversion ratio of 2:4 (removed work that becomes saved time) | 0% on CPU, hls4ml and `sdot4`; 55% for `sdot8`; 81% for the analytical array with a 2x-wide input buffer | existing results, no new runs | [research-groups](ideas/research-groups.md), UC Irvine item 1 |
| 2026-11-29 | Do the weights fit in BRAM? | whole model 21.5 MiB against 630 KiB (Z-7020) and 607.5 KiB (Nexys A7); 38 of 45 layers fit alone | dental layer table | [research-groups](ideas/research-groups.md), UC Irvine item 8 |
| 2026-11-28 | Instructions per class after each step | convolution 4,478,152 (`block_ref`) -> 269,797 (`block_mul`) -> 76,261 (`block_dot4`, `block_nn`) -> 31,080 (`block_rb`); whole block 78,504 for `block_nn`, 33,325 for `block_rb` | `make block-mix` | [research-groups](ideas/research-groups.md), NC State item 9 |
| 2026-11-27 | Hardware feature to measurement table | one row per feature, golden-model and analytical numbers | collected from the rows here | [research-groups](ideas/research-groups.md), UT Dallas item 6 |
| 2026-11-27 | HLS estimates against Vivado | Vivado / HLS 0.47 for LUT (0.35 to 0.91), 0.54 for FF over 22 projects; DSPs underestimated 1.33x to 2.50x | `hls/hls_est_vs_vivado.py`, branch `hls4ml` | [research-groups](ideas/research-groups.md), UT Dallas item 1 |
| 2026-11-27 | Held-out layer `decoders.3.block.0` (golden-model preview) | instructions per output = 15.2 + 7.62 x CIN; `block_rb` 760,797 measured against 762,137 predicted (+0.2%) | `sw/tile_plan.py`, golden model | [research-groups](ideas/research-groups.md), ASU item 4 |
| 2026-11-27 | Activation bandwidth sets the 2:4 ceiling (analytical) | INT8 2:4 42.1 / 26.9 ms at 1x / 2x read width against 45.3 ms dense; 1.08x at 1x | dental `accel_onchip_bw.py` | [research-groups](ideas/research-groups.md), ASU item 3 |
| 2026-11-25 | Coverage fuzzer policies | bins after 1,600 tests: random 1,233, ucb 764, ucb-dep 763, rr 745, exp3 707; random finds all ten bugs, 9 of 10 faster | `sw/fuzz_bugs.py` | [verification](ideas/verification.md), TheHuzz section, "Evaluation" |
| 2026-11-22 | Memory tree and mapping file | 8 x 16 x 16 tile on the Nexys A7: 530,288 instructions predicted, 528,851 measured | `sw/tile_plan.py --mapping` | [cost-models-and-memory](ideas/cost-models-and-memory.md), Sequoia item 1 |
| 2026-11-22 | References per level | `block_nn` 2.05 B loaded per MAC, `block_rb` 0.81 B; about 90% of references stay in the register file | `make block-refs` | [cost-models-and-memory](ideas/cost-models-and-memory.md), Merrimac item 1 |
| 2026-11-22 | Skip-connection traffic (analytical) | one 512 x 512 ROI moves 109.4 MB with 512 KB of SRAM and 44.1 MB with 8 MB; keeping all on chip needs 8.91 MB | dental `skip_traffic.py --tiling v2` | [cost-models-and-memory](ideas/cost-models-and-memory.md), Merrimac item 4 |
| 2026-11-22 | Register table skeleton | `make regs-test`: Verilator lint clean, testbench checks pass | `sw/regs/regtool.py` | [socs-and-accelerators](ideas/socs-and-accelerators.md), Chipyard item 1 |
| 2026-11-21 | Sparse dot-product instruction (golden model) | convolution 76,261 (`dot4`), 76,261 (`sdot4`), 55,426 (`sdot8`, 1.38x), 31,080 (`block_rb`, no new hardware) | `make sparse-iss`, branch `sparse-dot` | [research-groups](ideas/research-groups.md), UT Austin item 2 |
| 2026-11-21 | Tile sizes from a memory predictor | predictions within 20 B of the linked programs; 8 x 16 x 16 moves 45 MB for `head.0.block.3` | `sw/tile_plan.py`, branch `tile-plan` | [research-groups](ideas/research-groups.md), UT Austin item 4 |
| 2026-11-21 | One N:M level per layer (dental model) | 1:4 with fine-tuning: -0.18 points of hit rate for 48.5% fewer effective MACs, both against the 2:4 model (about 74% fewer MACs than dense); 2:4 stays the main candidate | dental `nm_sensitivity.py`, `nm_followup.py` | [research-groups](ideas/research-groups.md), UT Austin item 3 |
| 2026-11-10 | INT4 `dot8` (golden model) | 1.71x to 1.76x fewer instructions than the INT8 block | branch `int4` (not merged) | branch `int4`, `docs/design-notes.md`, "INT4 experiment"; quoted in [research-groups](ideas/research-groups.md), Duet / MFSA item 1 |

Results before the reviews of other work (the U-Net block benchmark, Fmax of the memory) are in the README and
`docs/nexys-a7.md`.
