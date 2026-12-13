#!/usr/bin/env python3
import argparse
import csv
import math
from pathlib import Path


RATE = 120
STATE = (
    "step", "time_s", "airspeed_kt", "altitude_ft", "latitude_deg",
    "longitude_deg", "roll_deg", "pitch_deg", "heading_deg",
)
TIMING = ("dispatch_ns", "round_trip_ns", "completion_ns")
MODES = {
    "ipc": (("udp", "UDP"), ("native", "QNX messages")),
    "timers": (("native", "Sleep"), ("native-pulse", "Timer pulse")),
    "priority": (("priority-fixed", "Fixed priority"), ("priority-inherit", "Inheritance")),
}


def load_trial(path, expected_steps):
    with path.open(newline="", encoding="ascii") as file:
        reader = csv.DictReader(file)
        if reader.fieldnames != [*STATE, *TIMING]:
            raise ValueError(f"{path}: unexpected CSV header")
        state = []
        timing = []
        for i, row in enumerate(reader):
            if None in row or any(value is None for value in row.values()):
                raise ValueError(f"{path}: invalid CSV row at step {i}")
            sample = tuple(row[key] for key in STATE)
            if int(sample[0]) != i or not all(math.isfinite(float(x)) for x in sample[1:]):
                raise ValueError(f"{path}: invalid state at step {i}")
            dispatch, exchange, completion = (int(row[key]) for key in TIMING)
            if min(dispatch, exchange) < 0 or dispatch + exchange != completion:
                raise ValueError(f"{path}: invalid timing at step {i}")
            state.append(sample)
            timing.append((dispatch, exchange, completion))
    if len(state) != expected_steps:
        raise ValueError(f"{path}: expected {expected_steps} steps, got {len(state)}")
    return state, timing[RATE:]


def percentile_ms(values, percent):
    ordered = sorted(values)
    return ordered[math.ceil(len(ordered) * percent / 100) - 1] / 1e6


def summarize(directory):
    config = dict(line.split(": ", 1) for line in
                  (directory / "environment.txt").read_text().splitlines() if ": " in line)
    experiment = config.get("Experiment", "ipc")
    if experiment not in MODES:
        raise ValueError("Expected results from the ipc, timers or priority experiment")
    seconds = int(config["Seconds per trial"])
    expected_steps = seconds * RATE
    reference = None
    print("Load      Mode            Samples   RTT p50   RTT p99   Wake p50   Wake p99   Reply p99  Late replies")
    conditions = ("loaded",) if experiment == "priority" else ("idle", "loaded")
    for load in conditions:
        for mode, label in MODES[experiment]:
            timing = []
            for trial in range(1, 4):
                path = directory / f"{load}-{trial}-{mode}.csv"
                state, samples = load_trial(path, expected_steps)
                if reference is None:
                    reference = state
                if state != reference:
                    step = next(i for i, (a, b) in enumerate(zip(state, reference)) if a != b)
                    raise ValueError(f"{path}: aircraft state differs at step {step}")
                timing.extend(samples)
            dispatch, exchange, completion = zip(*timing)
            late = sum(value * RATE > 1_000_000_000 for value in completion)
            rtt_p50, rtt_p99 = (percentile_ms(exchange, p) for p in (50, 99))
            wake_p50, wake_p99 = (percentile_ms(dispatch, p) for p in (50, 99))
            reply_p99 = percentile_ms(completion, 99)
            print(f"{load:9} {label:15} {len(timing):7} {rtt_p50:9.3f} {rtt_p99:9.3f}"
                  f" {wake_p50:10.3f} {wake_p99:10.3f} {reply_p99:11.3f}"
                  f" {late:6} ({late / len(timing):6.2%})")
    print("Times in milliseconds. The first second of each trial is excluded from timing.")
    print(f"All recorded aircraft state fields match exactly across the {6 * len(conditions)} trials.")


def main():
    parser = argparse.ArgumentParser(description="Validate and summarize a QNX flight benchmark.")
    parser.add_argument("results", type=Path)
    args = parser.parse_args()
    try:
        summarize(args.results)
    except (OSError, ValueError, KeyError, TypeError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
