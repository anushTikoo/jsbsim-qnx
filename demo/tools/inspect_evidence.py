#!/usr/bin/env python3
"""Read the archived QNX climb results, deadline misses, and trace markers."""

import argparse
import csv
import math
from pathlib import Path
import sys

from summarize_ipc import RATE, load_trial, summarize

EVIDENCE = Path(__file__).resolve().parents[2] / "docs" / "evidence"


def climb(name):
    with (EVIDENCE / f"climb-{name}" / "measurements.csv").open(newline="") as file:
        return [{key: float(value) for key, value in row.items()}
                for row in csv.DictReader(file)]


def deadline_misses(directory, mode):
    for trial in range(1, 4):
        _, timing = load_trial(directory / f"loaded-{trial}-priority-{mode}.csv", 6 * RATE)
        for step, (dispatch, exchange, reply) in enumerate(timing, start=RATE):
            if reply * RATE > 1_000_000_000:
                yield trial, step, dispatch, exchange, reply


def trace_order(mode):
    with (EVIDENCE / "trace" / f"{mode}.csv").open(newline="") as file:
        rows = list(csv.DictReader(file))
    if [int(row["step"]) for row in rows] != list(range(360)):
        raise ValueError(f"Unexpected {mode} trace step numbering")
    return sum(int(row["reply_us"]) < int(row["load_us"]) for row in rows), len(rows)


def check_orbit(reference):
    def read(path):
        with path.open(newline="") as file:
            header, *samples = csv.reader(file)
        numeric = [tuple(map(float, row)) for row in samples]
        if any(len(row) != len(header) or not all(map(math.isfinite, row)) for row in numeric):
            raise ValueError(f"{path}: invalid orbit sample")
        return header, numeric

    header, expected = read(reference)
    if len(expected) != 11 or len(header) != 115 or expected[-1][0] != 10000:
        raise ValueError("Expected the v1.3.3 orbit reference through 10,000 s")
    for target in ("qnx", "fedora"):
        fields, actual = read(EVIDENCE / "orbit" / f"{target}.csv")
        if fields != header or [row[0] for row in actual] != [row[0] for row in expected]:
            raise ValueError(f"{target}: orbit header or sample times differ")
        largest = max(abs(a - b) for row, ref in zip(actual, expected)
                      for a, b in zip(row, ref))
        if largest > 1e-5:
            raise ValueError(f"{target}: maximum orbit difference {largest:g} exceeds 1e-5")
        print(f"{target}: 11 orbit samples through 10,000 s, max error {largest:.6g}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--orbit-reference", type=Path,
                        help="upstream JSBSim v1.3.3 check_cases/orbit/logged_data/BallOut.csv")
    args = parser.parse_args()
    if args.orbit_reference:
        check_orbit(args.orbit_reference)
        return

    for name in ("baseline", "reduced-throttle"):
        rows = climb(name)
        at_check = next(row for row in rows if row["Time"] == 16)
        print(f"{name} at 16 s: {at_check['climb_ft_s']:+.2f} ft/s")
        if name == "reduced-throttle":
            at_change = next(row for row in rows if row["Time"] == 8)
            first_descent = next(row for row in rows
                                 if row["Time"] >= 8 and row["climb_ft_s"] < 0)
            print(f"First sampled descent: {first_descent['Time']:g} s. "
                  f"AGL at 8 s and 16 s: {at_change['agl_ft']:.1f}, {at_check['agl_ft']:.1f} ft.")

    for dataset in ("priority-original", "priority-rerun"):
        directory = EVIDENCE / dataset
        print(f"\n{dataset}")
        summarize(directory)
        for mode in ("fixed", "inherit"):
            for trial, step, dispatch, exchange, reply in deadline_misses(directory, mode):
                print(f"{mode} trial {trial} step {step}: "
                      f"{dispatch / 1e6:.3f} ms to send + {exchange / 1e6:.3f} ms RTT "
                      f"= {reply / 1e6:.3f} ms from scheduled release")

    print("\nInstrumented kernel trace")
    for mode in ("fixed", "inherit"):
        before, total = trace_order(mode)
        print(f"{mode}: reply precedes competing load in {before}/{total} requests")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, StopIteration) as error:
        sys.exit(f"Invalid archived evidence: {error}")
