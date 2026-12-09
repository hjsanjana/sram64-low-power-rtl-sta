# sram64-low-power-rtl-sta

A 64-bit-wide synchronous SRAM in Verilog, built three ways to measure what each low-power technique buys and what it costs. Every variant is synthesized to the SkyWater 130 nm standard-cell library, re-simulated at gate level, timed with OpenSTA, and power-analyzed from real switching activity.

[![ci](https://github.com/hjsanjana/sram64-low-power-rtl-sta/actions/workflows/ci.yml/badge.svg)](https://github.com/hjsanjana/sram64-low-power-rtl-sta/actions/workflows/ci.yml)

## Headline results

128 words x 64 bit (8 Kbit), `sky130_fd_sc_hd` typical corner (25 °C, 1.8 V), power at 100 MHz.

| | 0: baseline | 1: row-gated | 2: banked |
|---|---:|---:|---:|
| Cell area (µm²) | 323,228 | 259,528 (-19.7%) | 261,098 (-19.2%) |
| fmax (MHz) | 282 | 281 | 230 |
| Power, idle with quiet bus (mW) | 38.17 | 2.72 | 0.013 |
| Power, idle with toggling bus (mW) | 49.47 | 12.06 | 0.017 |
| Power, random reads (mW) | 45.98 | 10.88 | 3.70 |
| Power, random writes (mW) | 49.22 | 12.05 | 2.63 |
| Power, 70/30 random read/write (mW) | 47.01 | 11.23 | 3.76 |

- **Clock gating (0 → 1)** cuts power about 4x under traffic and also *reduces* area by about 20%, because plain flip-flops plus one gate per byte replace flip-flops with a built-in enable.
- **Banking and operand isolation (1 → 2)** cuts mixed-traffic power about another 3x for under 1% more area, but loses about 18% of fmax: the isolation logic sits in the read path.

All tables: [results/summary.md](results/summary.md).

![Power by workload](results/power_by_workload.png)

![Power by block](results/power_breakdown.png)

## Architecture

```mermaid
flowchart LR
    in["ce, we, sleep, be, addr, wdata"] --> ctl["decode<br/>wr / rd"]
    ctl --> iso["write-side isolation<br/>(arch 2)"]
    iso --> bcg["bank clock gates x4<br/>(arch 2)"]
    bcg --> rcg["clock gate per row and byte<br/>(arch 1, 2)"]
    rcg --> arr["storage array<br/>DEPTH x 64 flip-flops"]
    arr --> mux["read mux<br/>flat (0, 1) or banked + isolated (2)"]
    ctl --> mux
    mux --> out["output register<br/>clock-gated in 1, 2"]
    out --> rdata
```

| `ARCH` | Write side | Read side |
|---|---|---|
| 0 baseline | flip-flops with enable, clocked every cycle | flat mux; output register loads every cycle |
| 1 row-gated | one integrated clock gate (`dlclkp`) per row and byte lane | flat mux; output register clock-gated |
| 2 banked | as 1, plus a clock gate per bank, per-bank write-data isolation, and write-address isolation | 4-bank mux; only the addressed bank sees the address, and only during a read |

Interface: `ce`/`we` select read or write, `be[7:0]` are byte enables, `rdata` is registered (valid the cycle after a read), and `sleep` ignores all operations while keeping the data.

## One thing worth knowing: synthesis can delete your isolation

The first version of the banked read mux gated the address with a plain `addr & {N{select}}`. Logically that AND is redundant, because the bank's output is masked afterwards too, so the optimizer removed it and the address kept toggling the whole mux tree. The fix is to put the gate in its own module ([rtl/sram_iso.v](rtl/sram_iso.v)) and keep the hierarchy during synthesis. The write address needed the same treatment.

In 64-word development runs, idle-with-toggling-bus power for arch 2 went from about 1.9 mW to 0.16 mW with the read-side fix and to 0.016 mW with the write-side fix.

## Verification

- Self-checking testbench with a reference model: fill and read back every word, every byte-lane mask, retention through sleep, then 20,000 random operations. Run in both Verilator and Icarus Verilog.
- The **synthesized netlist** of each architecture is simulated again against the same reference model. Cell models are generated from the liberty file ([scripts/lib2v.py](scripts/lib2v.py)).
- Every power run also checks its read data, so no power number comes from a broken simulation.

## Flow

```mermaid
flowchart LR
    rtl["RTL"] --> syn["Yosys + ABC<br/>sky130 netlist"]
    syn --> gls["Icarus gate-level sim<br/>10 workloads → VCD"]
    syn --> sta["OpenSTA timing"]
    gls --> pwr["OpenSTA power<br/>from VCD activity"]
    sta --> rep["tables and plots"]
    pwr --> rep
```

Workloads ([scripts/gen_vectors.py](scripts/gen_vectors.py)) are deterministic: idle (quiet and noisy bus), sleep with a noisy bus, sequential and random reads, sequential, random and partial writes, and two 70/30 read/write mixes (uniform and localized).

## Run it

Needs Yosys, Icarus Verilog, Verilator, Python 3 with matplotlib, [OpenSTA](https://github.com/parallaxsw/OpenSTA) (`sta` on `PATH`; [scripts/build_opensta.sh](scripts/build_opensta.sh) builds the pinned revision), and the liberty file `sky130_fd_sc_hd__tt_025C_1v80.lib` from [OpenROAD-flow-scripts](https://github.com/The-OpenROAD-Project/OpenROAD-flow-scripts/tree/master/flow/platforms/sky130hd/lib) placed in `pdk/`.

```bash
python3 scripts/run_flow.py --depth 64 --n 300 --jobs 2
```

```bash
python3 scripts/analyze.py results
```

The 64-word run takes under 10 minutes in CI. The 128-word run behind the numbers above took about 36 minutes. A 256-word run did not finish within a 150-minute CI limit.

## Limitations

- This is a **standard-cell, flip-flop-based memory**, not a 6T bitcell array with sense amplifiers. A compiled SRAM macro would be far smaller and lower power. The comparison between the three architectures is the point, not the absolute numbers.
- Pre-layout: ideal clocks (no clock tree, no clock-gate insertion delay) and no wire parasitics. Real clock-tree power would raise all figures, and the very large idle ratios for arch 2 (only a handful of gates still see the clock) would shrink.
- One process corner. Leakage is about 0.1 µW at 25 °C and would matter much more when hot.
- `sleep` is clock gating and input isolation only; there is no power gating or retention voltage.
- Zero-delay gate simulation, so glitch power is not captured.
- Yosys and OpenSTA stand in for commercial synthesis and sign-off tools.

## License

MIT
