#!/usr/bin/env python3
"""Check a complete set of loaded QNX priority benchmark trials."""
import argparse
from fractions import Fraction
from pathlib import Path

from summarize_ipc import RATE, load_trial


def check(results, mode, rate, max_misses):
    config = dict(line.split(": ", 1) for line in
                  (results / "environment.txt").read_text().splitlines() if ": " in line)
    seconds = int(config["Seconds per trial"])
    if config.get("Experiment") != "priority" or seconds < 2:
        raise ValueError("Expected a priority benchmark with at least two seconds per trial.")

    samples = []
    for trial in range(1, 4):
        _, timing = load_trial(results / f"loaded-{trial}-priority-{mode}.csv", seconds * RATE)
        samples.extend((completion, trial, step)
                       for step, (_, _, completion) in enumerate(timing, start=RATE))

    misses = sum(completion * rate > 1_000_000_000 for completion, _, _ in samples)
    worst, trial, step = max(samples)
    lateness = max(0, worst - Fraction(1_000_000_000, rate))
    passed = misses <= max_misses
    print(f"Deadline: {1000 / rate:.6f} ms (1/{rate} s)\n"
          f"Samples evaluated: {len(samples)}\n"
          f"Deadline violations: {misses} (allowed: {max_misses})\n"
          f"Worst completion: {worst / 1e6:.3f} ms (trial {trial}, step {step})\n"
          f"Maximum lateness: {float(lateness) / 1e6:.3f} ms\n"
          f"{'PASS' if passed else 'FAIL'}")
    return 0 if passed else 3


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--results", required=True, type=Path)
    parser.add_argument("--mode", required=True, choices=("fixed", "inherit"))
    parser.add_argument("--rate", type=int, default=RATE, help="deadline as 1/rate seconds")
    parser.add_argument("--max-misses", type=int, default=0)
    args = parser.parse_args()
    if args.rate <= 0 or args.max_misses < 0:
        parser.error("rate must be positive and max-misses must be nonnegative")
    try:
        return check(args.results, args.mode, args.rate, args.max_misses)
    except (OSError, ValueError, KeyError, TypeError) as error:
        parser.exit(2, f"INVALID EVIDENCE: {error}\n")


if __name__ == "__main__":
    raise SystemExit(main())
