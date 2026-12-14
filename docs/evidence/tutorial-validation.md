# Tutorial validation

Rehearsed on December 13, 2026, with Fedora 44, QNX SDP 8.0.6 and GCC 12.2.0. The guest was QNX OS 8.0.0 x86_64 on QEMU 10.2.2 with KVM, four vCPUs and 4 GiB RAM. Quickstart was exercised from a fresh clone at `7b1b0a2472d376434094102e4aed63deb140cbae`, the runtime revision used by this codelab.

| Route | Checkpoints |
| --- | --- |
| Recorded data | Exercised the opening prediction and reveal, faulty and corrected checks, percentile question, budget sweep, scheduling prediction, trace, CSV import, missing-sample question, rerun challenge, report export, reset, resume and climb threshold in Firefox 161. Checked desktop and an exact 390 × 844 viewport without horizontal page overflow. |
| Fresh QNX run | Ran SSH preflight, `--doctor`, `--verify`, `--benchmark` and `--benchmark trace-priority`. The headless flight and controller checks passed, including the deliberately failing throttle case. Build, deploy and all run commands took 4 min 26 s on this host, excluding guest setup and time spent on the exercises. |
| Fresh priority results | Compared 1,800 timed samples per mode. Flight states matched. Fixed priority missed 10 deadlines, inheritance missed zero, and release-to-reply p99 was 7.880 ms versus 1.759 ms. |
| Fresh traces | Decoded both `priority-*.kev` captures using the commands in the tutorial. Each had 360 complete marker sets. The reply preceded the competing marker in 0/360 fixed-priority and 360/360 inheritance requests. |
| Archived traces | Decoded both original captures with `traceprinter` and matched all 720 published marker rows. Compared the scheduler transitions for step 100 separately. |
| Replacement controller | Compiled the 81 kt and 70 kt clients with the SDK, deployed them over SSH, and completed 1,440 steps each. The 81 kt run passed both requirements and exited 0. The 70 kt run reached 74.50 kt at 9.325 s and exited 3. |

The fresh timing results differ from the original 5/0 and rerun 1/0 archived experiments. The exercises refer to the archives unless marked as a fresh or imported run. These command times describe one rehearsal, so allow additional time to work through the predictions and inspect results.

**Linux host · reproduce the recorded-data checks without QNX**

```sh
node --test demo/tools/test_codelab.mjs
python3 demo/tools/inspect_evidence.py
```

These checks cover the opening pair, clock arithmetic, threshold sweep, original and rerun misses, aircraft state comparison, trace order, and checker exit codes. See the [original measurements](priority-original/) and [rerun](priority-rerun/).

## Redesigned browser lab

On December 14, 2026, the redesigned lab was exercised in Firefox 161 on
Fedora 44 with WebGL 2, and again with WebGL and local storage disabled
and reduced motion enabled. Initial layouts were checked at
1920 × 1080, 1366 × 768, 1280 × 720, 1024 × 768, 768 × 1024,
390 × 844 and 360 × 800. All lesson panels fit the 360, 390 and
768 pixel-wide viewports without horizontal page overflow.

The walkthrough covered all eight lessons, including the keyboard-operated
opening prediction, timing reveal, sample grid, mode switch on the same
aircraft state, pause on lesson navigation, 13 µs trace separation, recorded
scheduler events, CSV import, challenge grading, report download and keyboard
focus restoration after closing the expanded aircraft view. The
climb comparison showed the recorded descent at 16 s and retained the
adjustable requirement. No recorded CSV is requested before the first
prediction on a fresh visit. The original QNX rehearsal above applies to
the runtime and evidence used by the redesigned lab.
