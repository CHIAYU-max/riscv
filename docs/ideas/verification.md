# Ideas: Verification

Notes on other work, moved here from `docs/design-notes.md` on 2026-12-20 without changes to their text. Each
section records what was taken when that work was reviewed; dates inside a section are the dates of that review,
and [design-notes.md](../design-notes.md), "Next steps", decides when anything happens. Measured results are indexed
in [results.md](../results.md).

Status as of 2026-12-20: **done** (implemented, measured or checked), **scheduled** (in Next steps, main line or
after it), **backlog** (no date: "If time allows", the research direction, or later), **note** (background, no
action), **not taken**.

| Section | Item | Idea | Status |
| --- | --- | --- | --- |
| TheHuzz, HyPFuzz and MABFuzz | eval | Fuzzer policies evaluated (2026-11-25) | done |
| TheHuzz, HyPFuzz and MABFuzz | 1 | Re-run with --ref core and Verilator coverage | backlog |
| TheHuzz, HyPFuzz and MABFuzz | 2 | Re-run the evaluation on the 5-stage core | backlog |
| TheHuzz, HyPFuzz and MABFuzz | 3 | HyPFuzz schedule for riscv-formal | backlog |
| ca2026-mycpu | 1 | riscv-arch-test (ACT4) on a core without CSRs | done |
| ca2026-mycpu | 2 | Mutation testing of the RTL | backlog |
| ca2026-mycpu | 3 | Region markers in the trace | scheduled |
| ca2026-mycpu | 4 | Identity check for event counters | scheduled |
| ca2026-mycpu | 5 | Predict, then measure | scheduled |
| ca2026-mycpu | 6 | Results tables checked by CI | backlog |
| ca2026-mycpu | 7 | Later, with a handshake | backlog |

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
