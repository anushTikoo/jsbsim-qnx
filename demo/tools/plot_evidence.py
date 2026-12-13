#!/usr/bin/env python3
"""Regenerate the 3:2 submission graphics from the archived QNX measurements."""


import matplotlib.pyplot as plt

from inspect_evidence import EVIDENCE, climb, deadline_misses
from summarize_ipc import RATE, load_trial, percentile_ms

MEDIA = EVIDENCE.parent / "media"
INK = "#152933"
MUTED = "#405664"
PAPER = "#f7faf9"
GREEN = "#117269"
RUST = "#a43f28"
BLUE = "#315f8d"
GRID = "#d6e1e2"


def figure(title, subtitle):
    fig = plt.figure(figsize=(12, 8), facecolor=PAPER)
    fig.text(0.09, 0.91, title, fontsize=29, color=INK, weight="bold")
    fig.text(0.09, 0.855, subtitle, fontsize=14, color=MUTED)
    return fig


def save(fig, filename):
    fig.savefig(MEDIA / filename, dpi=150, facecolor=PAPER,
                metadata={"Title": fig.texts[0].get_text()})
    plt.close(fig)


def clean(ax):
    ax.set_facecolor(PAPER)
    ax.spines[:].set_visible(False)
    ax.tick_params(length=0, colors=MUTED, labelsize=12, pad=8)
    ax.grid(axis="y", color=GRID, linewidth=1)
    ax.set_axisbelow(True)


def flight():
    fig = figure("Can it keep climbing?",
                 "C172 regression on QNX 8.0   |   Positive climb rate required at 16 s")
    ax = fig.add_axes([0.12, 0.19, 0.78, 0.58])
    clean(ax)
    for name, label, color in (
        ("baseline", "Baseline", GREEN),
        ("reduced-throttle", "Throttle reduced", RUST),
    ):
        rows = climb(name)
        ax.plot([row["Time"] for row in rows], [row["climb_ft_s"] for row in rows],
                color=color, linewidth=3, label=label)
        value = next(row["climb_ft_s"] for row in rows if row["Time"] == 16)
        ax.scatter(16, value, color=color, s=80, zorder=4)
        verdict = "PASS" if value > 0 else "FAIL"
        ax.annotate(f"{verdict}  {value:+.2f}", (16, value), (10, 0),
                    textcoords="offset points", va="center", fontsize=12,
                    fontweight="bold", color=color)
    for time, label in ((8, "Throttle change"), (16, "Requirement check")):
        ax.axvline(time, color=MUTED, linestyle="--", alpha=0.7)
        ax.text(time - 0.2, 13.5, label, ha="right", color=MUTED, fontsize=12)
    ax.axhline(0, color=MUTED, linewidth=1.4)
    ax.scatter(13.1, -0.15, color=RUST, s=45, zorder=4)
    ax.annotate("First sampled descent · 13.1 s", (13.1, -0.15), (7, -9),
                fontsize=12, color=RUST, arrowprops={"arrowstyle": "-", "color": RUST})
    ax.set(xlim=(0, 21), ylim=(-20, 16), xticks=range(0, 21, 4),
           ylabel="Climb rate (ft/s)", xlabel="Simulated time (s)")
    ax.legend(loc="lower left", bbox_to_anchor=(-0.02, -0.01), frameon=False, ncols=2, fontsize=12)
    fig.text(0.09, 0.055, "At 16 s, the reduced-throttle aircraft was still higher than at 8 s, but already descending.",
             fontsize=13, color=MUTED)
    save(fig, "climb-comparison-3-2.png")


def timing():
    folder = EVIDENCE / "priority-original"
    fig = figure("Same aircraft state. Fewer late replies.",
                 "QNX 8.0 in QEMU   |   1,800 timed steps per mode   |   One contended virtual CPU")
    ax = fig.add_axes([0.3, 0.46, 0.58, 0.28])
    clean(ax)
    for y, mode, label, color in ((1, "fixed", "Fixed server priority", RUST),
                                  (0, "inherit", "Priority inheritance", GREEN)):
        rows = [row for trial in range(1, 4) for row in
                load_trial(folder / f"loaded-{trial}-priority-{mode}.csv", 6 * RATE)[1]]
        p99 = percentile_ms([row[1] for row in rows], 99)
        late = sum(row[2] * RATE > 1_000_000_000 for row in rows)
        ax.barh(y, p99, height=0.42, color=color)
        ax.text(p99 + 0.13, y, f"{p99:.3f} ms", va="center", fontsize=16, color=color, weight="bold")
        fig.text(0.09, 0.49 + 0.14 * y, f"{late} late replies", color=color, fontsize=14, weight="bold")
        ax.text(-0.16, y, label, color=MUTED, fontsize=12, ha="right", va="center")
    ax.set(xlim=(0, 8.4), ylim=(-0.5, 1.5), yticks=[], xticks=range(0, 9, 2),
           xlabel="99th-percentile round trip (ms)")
    fig.text(0.09, 0.34, "91.5% lower p99 round trip in this workload", color=INK, fontsize=18, weight="bold")
    _, _, dispatch, exchange, reply = max(deadline_misses(folder, "fixed"), key=lambda row: row[-1])
    fig.text(0.09, 0.23, "One missed update   |   Trial 3, step 345", color=INK, fontsize=16, weight="bold")
    fig.text(0.09, 0.162, f"{dispatch/1e6:.3f} ms before send   +   {exchange/1e6:.3f} ms round trip   =   {reply/1e6:.3f} ms",
             color=RUST, fontsize=17)
    fig.text(0.09, 0.075, "The controller had 8.333 ms from scheduled release. Its round trip alone was within budget.",
             color=MUTED, fontsize=13)
    save(fig, "priority-benchmark-3-2.png")


if __name__ == "__main__":
    flight()
    timing()
