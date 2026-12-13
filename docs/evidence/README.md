# Inspect the QNX evidence

These are recorded results from the QNX 8.0.0 x86_64 Quick Start guest in
QEMU/KVM. The benchmark environment is recorded alongside each set. A later [verification rerun](priority-verification-rerun.txt) recorded one late reply at fixed priority and zero with inheritance.

| Evidence | What to inspect |
| --- | --- |
| [Climb baseline](climb-baseline/) and [reduced throttle](climb-reduced-throttle/) | Scenario and requirement XML, 10 Hz measurement CSVs, and verdicts |
| [Original priority trials](priority-original/) and [rerun](priority-rerun/) | Three paired trials each, with 720 recorded steps per trial and timing columns in ns |
| [Instrumented trace markers](trace/) | Dispatch, reply and competing-load events for 360 requests per mode |
| [Independent controller output](controller-81kt.txt) | A separately compiled client with an 81 kt target and the unchanged 76–84 kt envelope |
| [Controller target comparison](controller-target-comparison.txt) | Independently rebuilt 70 kt and 81 kt clients against the same airspeed checks |
| [Orbit check](orbit/) | QNX and Fedora CLI results for the upstream v1.3.3 orbit scenario |
| [QNX verification output](qnx-verify.txt) | Fresh build and headless regression run |
| [Climb chart](../media/climb-comparison-3-2.png) and [timing chart](../media/priority-benchmark-3-2.png) | Figures generated from these CSVs |

From the repository root, Python 3 is enough to confirm the verdict inputs,
missed deadlines, trace order, and timing statistics. The summarizer
compares every recorded aircraft state field before removing warm-up.

```sh
python3 demo/tools/inspect_evidence.py
```

Open the [interactive replay of recorded QNX experiments](https://anushtikoo.github.io/jsbsim-qnx/evidence/replay.html)
in your browser. Drag the time slider to compare both flights. Select a
missed step to see the wait before send, round trip and time from the
scheduled release.

For an offline copy, run the command below from the repository root and
open `http://127.0.0.1:8000/evidence/replay.html`.

```sh
python3 -m http.server 8000 --bind 127.0.0.1 --directory docs
```

The trace CSVs contain events 700 (dispatch), 701 (reply), and 703
(competing task), read from CPU 1 in the corresponding QNX `traceprinter`
output. Times are in microseconds, relative to the first dispatch in each
trace. Step 100 is annotated in the
[trace explanation](../qnx-latency.md#step-100-in-the-kernel-trace). Use
the uninstrumented priority CSVs for latency statistics.

Read the [codelab validation record](tutorial-validation.md) and the decoded
step-100 [fixed](trace/step-100-fixed.txt) and [inheritance](trace/step-100-inherit.txt)
scheduler excerpts. The [Python timing gate](../../demo/tools/check_deadlines.py)
can fail a CI job when valid measurements contain deadline violations.


To verify the orbit CSVs, point the same tool at the
[v1.3.3 upstream reference](https://github.com/JSBSim-Team/jsbsim/blob/v1.3.3/check_cases/orbit/logged_data/BallOut.csv).
The verifier checks sample times, headers and the upstream check's
1e-5 absolute tolerance across the archived output columns.

```sh
python3 demo/tools/inspect_evidence.py --orbit-reference     /path/to/jsbsim/check_cases/orbit/logged_data/BallOut.csv
```

With Matplotlib installed, `python3 demo/tools/plot_evidence.py` regenerates
both 1800 × 1200 figures. To collect fresh evidence on QNX, use
[Verification](../qnx-validation.md) and the
[tutorial](../tutorial-priority-inheritance.md).
