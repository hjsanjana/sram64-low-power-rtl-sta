#!/usr/bin/env python3
"""Generate the workload op files replayed by tb_sram.v (+vec=...).

Each line is one clock cycle, 24 hex digits: wdata[63:0] addr[15:0] be[7:0]
ctrl[7:0] with ctrl bit0=ce, bit1=we, bit2=sleep. Fully deterministic.
When a workload is not writing, wdata and be are held constant, so the
workloads differ only in the behaviour they are named for; the bus-noise cases
are explicit (idle_noisy, sleep_noisy).
"""
import argparse
import os
import random

W = 64


def line(ce, we, sl, be, addr, wd):
    ctrl = (ce & 1) | ((we & 1) << 1) | ((sl & 1) << 2)
    return f"{wd:016x}{addr:04x}{be:02x}{ctrl:02x}"


def workloads(depth, n, seed=1):
    rnd = random.Random(seed)
    bank = depth // 4
    r64 = lambda: rnd.getrandbits(W)
    out = {}

    out["idle"] = [line(0, 0, 0, 0, 0, 0)] * n
    out["idle_noisy"] = [line(0, rnd.getrandbits(1), 0, rnd.getrandbits(8),
                              rnd.randrange(depth), r64()) for _ in range(n)]
    out["sleep_noisy"] = [line(1, rnd.getrandbits(1), 1, rnd.getrandbits(8),
                               rnd.randrange(depth), r64()) for _ in range(n)]
    out["read_seq"] = [line(1, 0, 0, 0, i % depth, 0) for i in range(n)]
    out["read_rand"] = [line(1, 0, 0, 0, rnd.randrange(depth), 0) for _ in range(n)]
    out["write_seq"] = [line(1, 1, 0, 0xFF, i % depth, r64()) for i in range(n)]
    out["write_rand"] = [line(1, 1, 0, 0xFF, rnd.randrange(depth), r64()) for _ in range(n)]
    out["write_partial"] = [line(1, 1, 0, rnd.randrange(1, 256), rnd.randrange(depth), r64())
                            for _ in range(n)]

    def mixed(local):
        ops, win, wd, be = [], 0, 0, 0
        for i in range(n):
            if local and i % 64 == 0:                 # hop to a 16-word window in a random bank
                win = rnd.randrange(4) * bank + rnd.randrange(bank // 16) * 16
            addr = win + rnd.randrange(16) if local else rnd.randrange(depth)
            if rnd.random() < 0.3:
                wd, be = r64(), 0xFF
                ops.append(line(1, 1, 0, be, addr, wd))
            else:
                ops.append(line(1, 0, 0, be, addr, wd))   # bus held from the last write
        return ops
    out["mixed_rand"] = mixed(False)
    out["mixed_local"] = mixed(True)
    return out


def main_with(depth, n, out):
    os.makedirs(out, exist_ok=True)
    wl = workloads(depth, n)
    for name, ops in wl.items():
        assert len(ops) == n and all(len(o) == 24 for o in ops)
        open(os.path.join(out, name + ".hex"), "w").write("\n".join(ops) + "\n")
    print(f"{len(wl)} workloads x {n} cycles -> {out}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--depth", type=int, default=256)
    ap.add_argument("--n", type=int, default=1000)
    ap.add_argument("--out", default="build/vectors")
    a = ap.parse_args()
    main_with(a.depth, a.n, a.out)


if __name__ == "__main__":
    main()
