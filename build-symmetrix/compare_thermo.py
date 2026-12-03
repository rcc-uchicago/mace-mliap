#!/usr/bin/env python3
"""Compare thermo output of a LAMMPS log against a reference log.

usage: compare_thermo.py REF_LOG TEST_LOG [--steps 0 20] [--pe-tol 0.05] [--fnorm-tol 1e-6]

Checks, per requested step:
  * PotEng agrees with the reference within --pe-tol eV (absolute; the
    5184-atom water box has PE ~ -3.59e6 eV, so 0.05 eV ~ 1e-8 relative)
  * net force norm v_fnorm < --fnorm-tol (Newton's 3rd law / momentum)
  * no NaN/inf anywhere in the thermo block
Exit status 0 on pass, 1 on fail.
"""
import argparse
import math
import sys


def read_thermo(path):
    rows, cols = {}, None
    with open(path) as f:
        for line in f:
            tok = line.split()
            if tok and tok[0] == "Step":
                cols = tok
                continue
            if cols is None:
                continue
            if tok and tok[0] == "Loop":
                cols = None
                continue
            if len(tok) == len(cols):
                try:
                    vals = [float(t) for t in tok]
                except ValueError:
                    continue
                rows[int(vals[0])] = dict(zip(cols, vals))
    return rows


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("ref")
    ap.add_argument("test")
    ap.add_argument("--steps", type=int, nargs="+", default=[0, 20])
    ap.add_argument("--pe-tol", type=float, default=0.05)
    ap.add_argument("--fnorm-tol", type=float, default=1e-6)
    a = ap.parse_args()

    ref, test = read_thermo(a.ref), read_thermo(a.test)
    ok = True
    if not test:
        print("FAIL: no thermo rows in", a.test)
        return 1
    for step, row in test.items():
        if any(not math.isfinite(v) for v in row.values()):
            print("FAIL: non-finite thermo value at step", step)
            ok = False
    for s in a.steps:
        if s not in ref or s not in test:
            print("FAIL: step %d missing (ref=%s test=%s)" % (s, s in ref, s in test))
            ok = False
            continue
        dpe = test[s]["PotEng"] - ref[s]["PotEng"]
        fn = abs(test[s].get("v_fnorm", 0.0))
        good = abs(dpe) <= a.pe_tol and fn <= a.fnorm_tol
        ok &= good
        print("%s step %3d  PE %.6f  ref %.6f  dPE %+.2e eV  fnorm %.1e"
              % ("ok  " if good else "FAIL", s, test[s]["PotEng"], ref[s]["PotEng"], dpe, fn))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
