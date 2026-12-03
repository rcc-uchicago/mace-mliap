#!/usr/bin/env python3
"""Numerically compare two symmetrix model JSON files (e.g. a re-extracted
model vs. the one shipped with the benchmark).

usage: compare_model_json.py A.json B.json [--rtol 1e-6] [--atol 1e-9]
"""
import argparse
import json
import math
import sys


def walk(a, b, path, rtol, atol, diffs):
    if isinstance(a, dict) and isinstance(b, dict):
        for k in sorted(set(a) | set(b)):
            if k not in a or k not in b:
                diffs.append("%s/%s: only in %s" % (path, k, "B" if k not in a else "A"))
            else:
                walk(a[k], b[k], path + "/" + k, rtol, atol, diffs)
    elif isinstance(a, list) and isinstance(b, list):
        if len(a) != len(b):
            diffs.append("%s: length %d vs %d" % (path, len(a), len(b)))
            return
        for i, (x, y) in enumerate(zip(a, b)):
            walk(x, y, "%s[%d]" % (path, i), rtol, atol, diffs)
    elif isinstance(a, (int, float)) and isinstance(b, (int, float)) \
            and not isinstance(a, bool) and not isinstance(b, bool):
        if not math.isclose(a, b, rel_tol=rtol, abs_tol=atol):
            diffs.append("%s: %r vs %r" % (path, a, b))
    elif a != b:
        diffs.append("%s: %r vs %r" % (path, a, b))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("a")
    ap.add_argument("b")
    ap.add_argument("--rtol", type=float, default=1e-6)
    ap.add_argument("--atol", type=float, default=1e-9)
    args = ap.parse_args()
    with open(args.a) as f:
        a = json.load(f)
    with open(args.b) as f:
        b = json.load(f)
    diffs = []
    walk(a, b, "", args.rtol, args.atol, diffs)
    for d in diffs[:20]:
        print(d)
    print("%d differences" % len(diffs))
    return 1 if diffs else 0


if __name__ == "__main__":
    sys.exit(main())
