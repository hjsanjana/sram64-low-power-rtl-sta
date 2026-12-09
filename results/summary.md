128 words x 64 bit (8 Kbit), sky130_fd_sc_hd tt 25 C 1.8 V. Power at 100 MHz, 400 measured cycles per workload.

### Area and timing

| architecture | area (um2) | vs baseline | flip-flops | clock gates | min period (ns) | fmax (MHz) | worst setup path | worst hold slack (ns) | slew/cap violations |
|---|---:|---:|---:|---:|---:|---:|---|---:|---:|
| 0: baseline | 323,228 | +0.0% | 8,256 | 0 | 3.54 | 282 | `addr[2] -> _25_/D` | 0.751 | 0 |
| 1: row-gated | 259,528 | -19.7% | 8,256 | 1,025 | 3.56 | 281 | `addr[2] -> _25_/D` | 0.681 | 0 |
| 2: banked | 261,098 | -19.2% | 8,256 | 1,029 | 4.34 | 230 | `sleep -> _37_/D` | 0.700 | 0 |

Slack per path class at the timing period (3.0 ns), ns:

| architecture | input to register | register to register | register to output | clock-gate enable |
|---|---:|---:|---:|---:|
| 0: baseline | -0.543 | 1.009 | 2.105 | n/a |
| 1: row-gated | -0.561 | 1.078 | 2.105 | 0.869 |
| 2: banked | -1.340 | 1.388 | 2.105 | 0.377 |

### Power by workload (mW)

| workload | 0: baseline | 1: row-gated | 2: banked | 1 vs 0 | 2 vs 0 |
|---|---:|---:|---:|---:|---:|
| `idle` | 38.173 | 2.718 | 0.0134 | 14.0x | 2858.1x |
| `idle_noisy` | 49.472 | 12.056 | 0.0170 | 4.1x | 2918.2x |
| `sleep_noisy` | 48.852 | 11.422 | 0.0170 | 4.3x | 2874.8x |
| `read_seq` | 45.657 | 10.506 | 2.351 | 4.3x | 19.4x |
| `read_rand` | 45.982 | 10.876 | 3.698 | 4.2x | 12.4x |
| `write_seq` | 49.131 | 11.892 | 2.150 | 4.1x | 22.9x |
| `write_rand` | 49.222 | 12.048 | 2.631 | 4.1x | 18.7x |
| `write_partial` | 49.399 | 12.105 | 2.641 | 4.1x | 18.7x |
| `mixed_rand` | 47.011 | 11.234 | 3.764 | 4.2x | 12.5x |
| `mixed_local` | 46.558 | 10.748 | 2.984 | 4.3x | 15.6x |

### Energy per cycle (pJ) = power x clock period

| workload | 0: baseline | 1: row-gated | 2: banked |
|---|---:|---:|---:|
| `idle` | 381.73 | 27.18 | 0.13 |
| `idle_noisy` | 494.72 | 120.56 | 0.17 |
| `sleep_noisy` | 488.52 | 114.22 | 0.17 |
| `read_seq` | 456.57 | 105.06 | 23.51 |
| `read_rand` | 459.82 | 108.76 | 36.98 |
| `write_seq` | 491.31 | 118.92 | 21.50 |
| `write_rand` | 492.22 | 120.48 | 26.31 |
| `write_partial` | 493.99 | 121.05 | 26.41 |
| `mixed_rand` | 470.11 | 112.34 | 37.64 |
| `mixed_local` | 465.58 | 107.48 | 29.84 |

### Where the power goes (mW)

| workload | architecture | storage array | read mux | output register, gates, glue | clock group | leakage (uW) |
|---|---|---:|---:|---:|---:|---:|
| `idle` | 0: baseline | 37.913 | 0.000 | 0.261 | 0.000 | 0.097 |
| `idle` | 1: row-gated | 2.715 | 0.000 | 0.003 | 2.718 | 0.102 |
| `idle` | 2: banked | 0.011 | 0.000 | 0.003 | 0.013 | 0.100 |
| `idle_noisy` | 0: baseline | 41.170 | 7.868 | 0.433 | 0.000 | 0.098 |
| `idle_noisy` | 1: row-gated | 4.178 | 7.868 | 0.010 | 2.718 | 0.107 |
| `idle_noisy` | 2: banked | 0.014 | 0.000 | 0.003 | 0.013 | 0.100 |
| `read_rand` | 0: baseline | 37.944 | 7.604 | 0.433 | 0.000 | 0.100 |
| `read_rand` | 1: row-gated | 2.796 | 7.604 | 0.477 | 2.758 | 0.105 |
| `read_rand` | 2: banked | 0.011 | 3.211 | 0.477 | 0.054 | 0.101 |
| `write_rand` | 0: baseline | 41.169 | 7.613 | 0.441 | 0.000 | 0.098 |
| `write_rand` | 1: row-gated | 4.418 | 7.613 | 0.018 | 2.800 | 0.108 |
| `write_rand` | 2: banked | 2.602 | 0.026 | 0.003 | 1.132 | 0.101 |
| `mixed_rand` | 0: baseline | 38.994 | 7.581 | 0.437 | 0.000 | 0.098 |
| `mixed_rand` | 1: row-gated | 3.322 | 7.581 | 0.331 | 2.772 | 0.108 |
| `mixed_rand` | 2: banked | 1.098 | 2.337 | 0.329 | 0.400 | 0.101 |
| `mixed_local` | 0: baseline | 38.947 | 7.181 | 0.430 | 0.000 | 0.098 |
| `mixed_local` | 1: row-gated | 3.243 | 7.181 | 0.324 | 2.772 | 0.108 |
| `mixed_local` | 2: banked | 1.027 | 1.634 | 0.323 | 0.397 | 0.101 |

### Gate-level check

| architecture | result | reference-model checks |
|---|---|---:|
| 0: baseline | PASS | 1,403 |
| 1: row-gated | PASS | 3,081 |
| 2: banked | PASS | 3,081 |
