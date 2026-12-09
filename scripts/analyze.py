#!/usr/bin/env python3
"""Turn results/*.csv into results/summary.md and PNG plots.
Usage: analyze.py [results_dir]"""
import csv
import os
import sys

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

D = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "results")


def load(name):
    with open(os.path.join(D, name)) as f:
        rows = list(csv.DictReader(f))
    for r in rows:
        for k, v in r.items():
            try:
                r[k] = float(v)
            except (TypeError, ValueError):
                pass
    return rows


area, timing, power, func = load("area.csv"), load("timing.csv"), load("power.csv"), load("functional.csv")
archs = sorted({int(r["arch"]) for r in area})
name = {int(r["arch"]): r["name"] for r in area}
depth = int(area[0]["depth"])
period = power[0]["period_ns"]
cycles = int(power[0]["cycles"])
workloads = ["idle", "idle_noisy", "sleep_noisy", "read_seq", "read_rand", "write_seq",
             "write_rand", "write_partial", "mixed_rand", "mixed_local"]
workloads = [w for w in workloads if any(r["workload"] == w for r in power)]
P = {(int(r["arch"]), r["workload"]): r for r in power}
A = {int(r["arch"]): r for r in area}
T = {int(r["arch"]): r for r in timing}
COL = {0: "#8a8f98", 1: "#2f7fb5", 2: "#e0883a"}

L = []
w = L.append
w(f"{depth} words x 64 bit ({depth * 64 // 1024} Kbit), sky130_fd_sc_hd tt 25 C 1.8 V. "
  f"Power at {1000 / period:.0f} MHz, {cycles} measured cycles per workload.\n")

# ---- architecture table
w("### Area and timing\n")
w("| architecture | area (um2) | vs baseline | flip-flops | clock gates | min period (ns) | fmax (MHz) | worst setup path | worst hold slack (ns) | slew/cap violations |")
w("|---|---:|---:|---:|---:|---:|---:|---|---:|---:|")
for a in archs:
    r, t = A[a], T[a]
    w(f"| {a}: {name[a]} | {r['area_um2']:,.0f} | {100 * (r['area_um2'] / A[archs[0]]['area_um2'] - 1):+.1f}% "
      f"| {int(r['flops']):,} | {int(r['icgs']):,} | {t['tmin_ns']:.2f} | {t['fmax_mhz']:.0f} "
      f"| `{t['setup_all_path']}` | {t['hold_all_slack']:.3f} | {int(t['drc_violators'])} |")
w("")
w("Slack per path class at the timing period "
  f"({T[archs[0]]['period_ns']:.1f} ns), ns:\n")
w("| architecture | input to register | register to register | register to output | clock-gate enable |")
w("|---|---:|---:|---:|---:|")
for a in archs:
    t = T[a]
    g = f"{t['gating_slack']:.3f}" if "gating_slack" in t and t["gating_slack"] == t["gating_slack"] and t.get("gating_slack") != "" else "n/a"
    w(f"| {a}: {name[a]} | {t['in2reg_slack']:.3f} | {t['reg2reg_slack']:.3f} | {t['reg2out_slack']:.3f} | {g} |")
w("")

# ---- power table
w("### Power by workload (mW)\n")
w("| workload | " + " | ".join(f"{a}: {name[a]}" for a in archs) + " | " +
  " | ".join(f"{a} vs 0" for a in archs[1:]) + " |")
w("|---|" + "---:|" * (len(archs) + len(archs) - 1))
for wl in workloads:
    vals = [P[(a, wl)]["total_mw"] for a in archs]
    ratios = [f"{vals[0] / v:.1f}x" if v > 0 else "-" for v in vals[1:]]
    w(f"| `{wl}` | " + " | ".join(f"{v:.4f}" if v < 0.1 else f"{v:.3f}" for v in vals) + " | " + " | ".join(ratios) + " |")
w("")
w("### Energy per cycle (pJ) = power x clock period\n")
w("| workload | " + " | ".join(f"{a}: {name[a]}" for a in archs) + " |")
w("|---|" + "---:|" * len(archs))
for wl in workloads:
    w(f"| `{wl}` | " + " | ".join(f"{P[(a, wl)]['energy_pj_per_cycle']:.2f}" for a in archs) + " |")
w("")

# ---- breakdown
w("### Where the power goes (mW)\n")
w("| workload | architecture | storage array | read mux | output register, gates, glue | clock group | leakage (uW) |")
w("|---|---|---:|---:|---:|---:|---:|")
for wl in ("idle", "idle_noisy", "read_rand", "write_rand", "mixed_rand", "mixed_local"):
    if wl not in workloads:
        continue
    for a in archs:
        r = P[(a, wl)]
        w(f"| `{wl}` | {a}: {name[a]} | {r['array_mw']:.3f} | {r['rdmux_mw']:.3f} | {r['other_mw']:.3f} "
          f"| {r['clock_mw']:.3f} | {r['leakage_uw']:.3f} |")
w("")

w("### Gate-level check\n")
w("| architecture | result | reference-model checks |")
w("|---|---|---:|")
for r in func:
    w(f"| {int(r['arch'])}: {r['name']} | {r['result']} | {int(r['checks']):,} |")
w("")
open(os.path.join(D, "summary.md"), "w").write("\n".join(L))

# ---- plots
fig, ax = plt.subplots(figsize=(11, 4.6))
n = len(archs)
bw = 0.8 / n
for i, a in enumerate(archs):
    xs = [j + (i - (n - 1) / 2) * bw for j in range(len(workloads))]
    ax.bar(xs, [P[(a, wl)]["total_mw"] for wl in workloads], bw, label=f"{a}: {name[a]}", color=COL[a])
ax.set_yscale("log")
ax.set_xticks(range(len(workloads)))
ax.set_xticklabels(workloads, rotation=30, ha="right")
ax.set_ylabel("total power (mW, log scale)")
ax.set_title(f"{depth} x 64 SRAM power by workload at {1000 / period:.0f} MHz")
ax.grid(axis="y", alpha=0.3, which="both")
ax.legend(loc="upper right")
fig.tight_layout()
fig.savefig(os.path.join(D, "power_by_workload.png"), dpi=140)
plt.close(fig)

sel = [wl for wl in ("idle", "read_rand", "write_rand", "mixed_rand", "mixed_local") if wl in workloads]
fig, ax = plt.subplots(figsize=(11, 4.6))
x, labels = 0, []
for wl in sel:
    for a in archs:
        r = P[(a, wl)]
        parts = [("storage array", r["array_mw"], "#3b6ea5"), ("read mux", r["rdmux_mw"], "#d9a441"),
                 ("output reg / gates / glue", r["other_mw"], "#8fae6b")]
        bottom = 0
        for lab, v, c in parts:
            ax.bar(x, v, 0.8, bottom=bottom, color=c, label=lab if (wl == sel[0] and a == archs[0]) else None)
            bottom += v
        labels.append(f"{a}\n{wl}" if a == archs[len(archs) // 2] else f"{a}")
        x += 1
    x += 0.6
ax.set_xticks([i for i in range(len(labels))] if False else [])
pos, k = [], 0
for wl in sel:
    for a in archs:
        pos.append(k)
        k += 1
    k += 0.6
ax.set_xticks(pos)
ax.set_xticklabels(labels, fontsize=8)
ax.set_ylabel("power (mW)")
ax.set_title("Power split by block (bars are architectures 0, 1, 2)")
ax.grid(axis="y", alpha=0.3)
ax.legend()
fig.tight_layout()
fig.savefig(os.path.join(D, "power_breakdown.png"), dpi=140)
plt.close(fig)
print("wrote", os.path.join(D, "summary.md"))
