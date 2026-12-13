# QNX 8.0 flight and controller validation

The target was the QNX 8.0.0 x86_64 Quick Start image with four guest
vCPUs on QEMU/KVM. The host was Fedora 44 on an Intel Core i7-8650U.
The build used QNX SDP 8.0.6, QNX GCC 12.2.0, and JSBSim v1.3.3 at
`66f7fafc07fe13e7ede9db20873030fed2881713`. The viewer uses the QNX
Screen Godot template `4.4.2.rc.qnx_self_hosted`.

## Core port verification

Two runs of the initial build and one run from a clean, patched rebuild produced byte-identical CSVs with 2,001 samples each, from 0 to 200 simulated seconds.

The same scenario and source revision built natively on Fedora with GCC 16.2.1 produced the same sample times. The figures below are maximum observed differences across those samples. Angular differences use the shortest distance around the 360° wrap.

| Flight output | Maximum difference |
| --- | ---: |
| Altitude above ground | 0.238 ft |
| Total speed | 0.084 ft/s |
| Roll | 0.869° |
| Pitch | 0.0705° |
| Heading | 0.838° |

These results cover the C172 scenario defined in `scripts/c1723.xml`.

The CLI also ran the unchanged upstream v1.3.3 orbit check on QNX and
Fedora. Both matched the reference's 11 sample times through 10,000 s and
115 columns. The maximum absolute numeric difference from the upstream
reference was about 1.0012e-8 on each platform, within the upstream
check's 1e-5 tolerance.
[Archived orbit CSVs and verification command](evidence/README.md)

The separate upstream portability branch passed 17 of 21 C++ suite
executables on QNX. [Method, passing suites and numerical failures](upstream-validation.md)

## Flight verdict and controller

| QNX run | Observed result |
| --- | --- |
| C172 climb baseline at 16 s | +553.8 ft/min, PASS, exit 0 |
| C172 reduced-throttle climb at 16 s | −518.7 ft/min, FAIL, exit 3 |
| Runway takeoff and landing | Liftoff at 24.15 s, peak 78.87 ft AGL, main-wheel touchdown at 39.20 s, sustained stop from 48.65 s, exit 0 |
| Native QNX launcher | Showed PASS and FAIL from the headless buttons, showed the same baseline PASS after live 3D flight, and reported Incomplete when Esc closed a running flight |
| Separate controller | Opened at step 0 and used its own flight-control loop for 1,440 acknowledged steps over 12 simulated seconds. It finished at 79.39 kt and 481.23 ft MSL |
| Controller protocol rejections | Short packet, short reply buffer, wrong version, step before open, repeated or skipped step, NaN control input, out-of-range input and rival client all rejected. Two accepted commands advanced exactly two steps |
| Controller departure without close | Service exited with an error and preserved the initial state and last completed step in the CSV |

[Reproduce the flights](../README.md#try-the-features) · [Build a separate controller](controller-protocol.md)

## Captured verification output

From `./quickstart.sh --verify` on the QNX 8.0.0 x86_64 guest.
Build messages and temporary paths are omitted.

```text
Guest: QNX 8.0.0 x86_64
OK upstream C172 flight produced 2,001 samples through 200 s.
Complete — Measurements recorded through 55 s.
OK runway matched the expected exit 0.
OK runway: liftoff 24.15 s, peak 78.87 ft AGL, touchdown 39.20 s, stop 48.65 s.
PASS — 1 of 1 requirements passed.
PASS | climb_ft_s at 16 s: 9.22943155 (required > 0)
OK baseline matched the expected exit 0.
FAIL — 0 of 1 requirements passed.
FAIL | climb_ft_s at 16 s: -8.644311415 (required > 0)
OK reduced-throttle matched the expected exit 3.
In file malformed.xml: line 2
XML parse error: no element found
OK malformed XML was rejected.
Initial airspeed 80.00 kt
Step 1440 | 12.000 s | 79.39 kt | 481.23 ft MSL | roll 0.16° | pitch 6.33°
PASS — 2 of 2 requirements passed.
PASS | airspeed_kt at 7.341666667 s: 78.94084068 (required >= 76 throughout 7–12 s)
PASS | airspeed_kt at 12 s: 79.39140691 (required <= 84 throughout 7–12 s)
OK controller rejected invalid requests without advancing the flight.
OK controller disconnect preserved the initial state and last completed step.
PASS all headless flight and controller checks.
```

The deliberately reduced throttle caused a descent at the 16-second check.
The verification suite expects exit 3 for that case, so an unexpected
pass would fail the suite.

## Separately built controller

The sample's target airspeed was changed from 80 to 81 kt in an independent
client executable. It drove the existing QNX service for 1,440 steps and
passed the bundled 76–84 kt check. The final airspeed changed from
79.39 to 79.84 kt. [Build and run your own controller](controller-protocol.md#run-your-own-controller)

```text
Initial airspeed 80.00 kt
Step 1440 | 12.000 s | 79.84 kt | 488.58 ft MSL | roll 0.25° | pitch 6.75°
PASS — 2 of 2 requirements passed.
PASS | airspeed_kt at 7.675 s: 79.56476662 (required >= 76 throughout 7–12 s)
PASS | airspeed_kt at 12 s: 79.83648457 (required <= 84 throughout 7–12 s)
```

A further run compared two external clients against the same requirement.
The client targeting 70 kt completed all 1,440 steps but dipped below 76 kt
and failed with exit 3. The client targeting 81 kt passed with exit 0.
[Recorded results](evidence/controller-target-comparison.txt)

[QNX latency benchmarks and scheduler traces](qnx-latency.md)

[Archived flight and timing data, verification output, and interactive replay](evidence/README.md)
