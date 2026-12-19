#!/usr/bin/env python3
"""Summarise output of tests/dps_test.tscn.

Reads stdout logs (lines starting "DPS ") or the --out .jsonl files, and prints one table per character and
slot: damage per scenario for every branch / evo combination, plus each combination's ratio to the median.

Usage: python tools/dps_report.py dps_ninja.jsonl dps_cowboy.log ...
       python tools/dps_report.py "out/dps_*.jsonl"
"""
import collections
import glob
import json
import statistics
import sys

SCENARIOS = ("single", "swarm_still", "swarm_move")


def load(path):
    rows = []
    with open(path, encoding="utf-8", errors="replace") as fh:
        for line in fh:
            line = line.strip()
            if line.startswith("DPS "):
                line = line[4:]
            if not line.startswith("{"):
                continue
            try:
                rows.append(json.loads(line))
            except json.JSONDecodeError:
                pass
    return rows


def main(args):
    paths = []
    for a in args:
        paths += sorted(glob.glob(a)) or [a]
    if not paths:
        print(__doc__)
        return 1
    for path in paths:
        rows = load(path)
        if not rows:
            continue
        print("=====", rows[0]["char"], f"({len(rows)} rows, {path})")
        for slot in ("weapon", "passive"):
            sub = [r for r in rows if r["slot"] == slot]
            if not sub:
                continue
            by = collections.defaultdict(dict)
            for r in sub:
                key = (r["wb"], r["we1"], r["we2"]) if slot == "weapon" else (r["pb"], r["pe1"], r["pe2"])
                by[key][r["scn"]] = r["dps"]
                by[key]["evo"] = "+".join(r["wevo"] if slot == "weapon" else r["pevo"])
            med = {s: statistics.median([v.get(s, 0.0) for v in by.values()]) or 1.0 for s in SCENARIOS}
            print(" ", slot, "  (branch, evo1, evo2)   x = ratio to the median of the 8 combinations")
            for key, v in sorted(by.items()):
                cells = "  ".join(f"{s}={v.get(s, 0):8.0f} ({v.get(s, 0) / med[s]:4.1f}x)" for s in SCENARIOS)
                print("   ", key, v["evo"].ljust(38), cells)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
