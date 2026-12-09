#!/usr/bin/env python3
"""Full flow: synthesize each architecture, check the gate-level netlist against
the reference model, run OpenSTA timing, then run every workload through the
netlist and get activity-based power from OpenSTA.

  scripts/run_flow.py --depth 256 --n 1000 --jobs 2
Outputs (results/): area.csv timing.csv power.csv functional.csv
"""
import argparse
import csv
import os
import re
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "scripts"))
import gen_vectors  # noqa: E402

ARCH_NAMES = {0: "baseline", 1: "row-gated", 2: "banked"}
FLOAT = r"[-+]?\d+\.\d+(?:[eE][-+]?\d+)?"


def run(cmd, env=None, cwd=ROOT, log=None, check=True):
    e = dict(os.environ, **(env or {}))
    r = subprocess.run(cmd, cwd=cwd, env=e, capture_output=True, text=True)
    if log:
        open(log, "w").write(r.stdout + r.stderr)
    if check and r.returncode != 0:
        sys.exit(f"command failed: {' '.join(map(str, cmd))}\n{r.stdout[-2000:]}\n{r.stderr[-2000:]}")
    return r.stdout + r.stderr


def parse_stat(path):
    t = open(path).read()
    tail = t[t.rindex("design hierarchy"):] if "design hierarchy" in t else t
    area = float(re.findall(r"Chip area for top module '[^']*': (\S+)", t)[-1])
    seq = float(re.findall(r"of which used for sequential elements: (\S+)", t)[-1])
    counts = {}
    for n, _, cell in re.findall(r"^\s+(\d+)\s+(\S+)\s+(sky130_fd_sc_hd__\w+)\s*$", tail, re.M):
        counts[cell] = counts.get(cell, 0) + int(n)
    return area, seq, counts


def parse_power(out):
    d = {}
    for name in ("Sequential", "Combinational", "Clock", "Total"):
        m = re.search(r"^%s\s+(%s)\s+(%s)\s+(%s)\s+(%s)" % ((name,) + (FLOAT,) * 4), out, re.M)
        d[name] = [float(x) for x in m.groups()]            # internal switching leakage total
    blocks = {}
    for m in re.finditer(r"^\s*(%s)\s+(%s)\s+(%s)\s+(%s)\s+(\S+)\s*$" % ((FLOAT,) * 4), out, re.M):
        if m.group(5) in ("u_array", "u_rd"):
            blocks[m.group(5)] = float(m.group(4))
    return d, blocks


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--depth", type=int, default=256)
    ap.add_argument("--archs", default="0,1,2")
    ap.add_argument("--n", type=int, default=1000, help="cycles per power workload")
    ap.add_argument("--rand", type=int, default=2000, help="random ops in the gate-level check")
    ap.add_argument("--jobs", type=int, default=2)
    ap.add_argument("--period", type=float, default=10.0, help="clock period (ns) of the power runs")
    ap.add_argument("--tperiod", type=float, default=3.0, help="clock period (ns) used for the timing report")
    ap.add_argument("--build", default=os.path.join(ROOT, "build"))
    ap.add_argument("--out", default=os.path.join(ROOT, "results"))
    ap.add_argument("--lib", default=os.path.join(ROOT, "pdk", "sky130_fd_sc_hd__tt_025C_1v80.lib"))
    a = ap.parse_args()
    aw = a.depth.bit_length() - 1
    os.makedirs(a.out, exist_ok=True)
    vec = os.path.join(a.build, f"vec_d{a.depth}")
    gen_vectors.main_with(a.depth, a.n, vec)
    workloads = sorted(os.listdir(vec))
    env = dict(BUILD=a.build, LIB=a.lib)
    archs = [int(x) for x in a.archs.split(",")]

    area_rows, tim_rows, func_rows = [], [], []
    for arch in archs:
        b = os.path.join(a.build, f"arch{arch}_d{a.depth}")
        print(f"[arch {arch}] synthesize", flush=True)
        run([os.path.join(ROOT, "scripts", "synth.sh"), str(arch), str(a.depth)], env=env)
        area, seq, counts = parse_stat(os.path.join(b, "stat.txt"))
        area_rows.append(dict(arch=arch, name=ARCH_NAMES[arch], depth=a.depth, area_um2=area,
                              seq_area_um2=seq,
                              cells=sum(counts.values()),
                              flops=sum(counts.get(f"sky130_fd_sc_hd__{c}_1", 0) for c in ("dfxtp", "edfxtp")),
                              icgs=counts.get("sky130_fd_sc_hd__dlclkp_1", 0),
                              mux4=sum(v for k, v in counts.items() if "mux4" in k)))
        run([sys.executable, os.path.join(ROOT, "scripts", "lib2v.py"), a.lib,
             os.path.join(b, "netlist.v"), os.path.join(b, "models.v")])
        run(["iverilog", "-g2012", "-DGATE", f"-Ptb.DEPTH={a.depth}", f"-Ptb.AW={aw}",
             f"-Ptb.ARCH={arch}", "-o", os.path.join(b, "gl.vvp"),
             os.path.join(ROOT, "tb", "tb_sram.v"), os.path.join(b, "netlist.v"),
             os.path.join(b, "models.v")], check=True)

        print(f"[arch {arch}] gate-level functional check", flush=True)
        out = run(["vvp", os.path.join(b, "gl.vvp"), f"+rand={a.rand}"], check=False)
        m = re.search(r"TB PASS: (\d+) checks", out)
        func_rows.append(dict(arch=arch, name=ARCH_NAMES[arch], depth=a.depth,
                              result="PASS" if m else "FAIL", checks=m.group(1) if m else 0))
        if not m:
            sys.exit(f"gate-level check FAILED for arch {arch}:\n{out[-1500:]}")

        print(f"[arch {arch}] timing", flush=True)
        t = run(["sta", "-no_splash", "-exit", "scripts/timing.tcl"],
                env=dict(LIB=a.lib, NETLIST=os.path.join(b, "netlist.v"), PERIOD=str(a.tperiod)))
        row = dict(arch=arch, name=ARCH_NAMES[arch], depth=a.depth, period_ns=a.tperiod)
        for m in re.finditer(r"^TIMING (\w+) (\S+)(?: (\S+) (\S+))?$", t, re.M):
            cls, slack, st, en = m.groups()
            if slack == "none":
                continue
            row[cls + "_slack"] = float(slack)
            row[cls + "_path"] = f"{st} -> {en}"
        row["drc_violators"] = int(re.search(r"violators=(\d+)", t).group(1))
        row["tmin_ns"] = a.tperiod - row["setup_all_slack"]
        row["fmax_mhz"] = 1000.0 / row["tmin_ns"]
        tim_rows.append(row)

    print("[power] workloads", flush=True)
    jobs = [(arch, w[:-4]) for arch in archs for w in workloads]

    def one(job):
        arch, w = job
        b = os.path.join(a.build, f"arch{arch}_d{a.depth}")
        vcd = os.path.join(b, w + ".vcd")
        out = run(["vvp", os.path.join(b, "gl.vvp"), "+quick", f"+vec={os.path.join(vec, w + '.hex')}",
                   f"+n={a.n}", f"+vcd={vcd}"], check=False)
        if "TB PASS" not in out:
            sys.exit(f"workload {w} failed on arch {arch}:\n{out[-800:]}")
        p = run(["sta", "-no_splash", "-exit", "scripts/power.tcl"],
                env=dict(LIB=a.lib, NETLIST=os.path.join(b, "netlist.v"), PERIOD=str(a.period), VCD=vcd,
                         SCOPE="tb/dut"))
        os.remove(vcd)
        groups, blocks = parse_power(p)
        ann = int(re.search(r"Annotated (\d+) pin activities", p).group(1))
        tot = groups["Total"][3]
        r = dict(arch=arch, name=ARCH_NAMES[arch], depth=a.depth, workload=w, period_ns=a.period,
                 cycles=a.n, annotated_pins=ann,
                 total_mw=tot * 1e3, internal_mw=groups["Total"][0] * 1e3,
                 switching_mw=groups["Total"][1] * 1e3, leakage_uw=groups["Total"][2] * 1e6,
                 seq_mw=groups["Sequential"][3] * 1e3, comb_mw=groups["Combinational"][3] * 1e3,
                 clock_mw=groups["Clock"][3] * 1e3,
                 array_mw=blocks.get("u_array", 0.0) * 1e3, rdmux_mw=blocks.get("u_rd", 0.0) * 1e3)
        r["other_mw"] = r["total_mw"] - r["array_mw"] - r["rdmux_mw"]
        r["energy_pj_per_cycle"] = tot * a.period * 1e3          # W * ns = nJ -> pJ
        print(f"  arch{arch} {w:14s} {r['total_mw']:9.4f} mW", flush=True)
        return r

    with ThreadPoolExecutor(a.jobs) as ex:
        pow_rows = list(ex.map(one, jobs))

    def dump(name, rows):
        keys = []
        for r in rows:
            for k in r:
                if k not in keys:
                    keys.append(k)
        with open(os.path.join(a.out, name), "w", newline="") as f:
            w = csv.DictWriter(f, fieldnames=keys)
            w.writeheader()
            w.writerows(rows)
    dump("area.csv", area_rows)
    dump("timing.csv", tim_rows)
    dump("functional.csv", func_rows)
    dump("power.csv", pow_rows)
    print("done")


if __name__ == "__main__":
    main()
