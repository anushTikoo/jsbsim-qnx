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

## Flight verdict and controller

| QNX run | Observed result |
| --- | --- |
| C172 climb baseline at 16 s | +553.8 ft/min, PASS, exit 0 |
| C172 reduced-throttle climb at 16 s | −518.7 ft/min, FAIL, exit 3 |
| Runway takeoff and landing | Measurements through 55 s, exit 0 |
| Native QNX launcher | Showed PASS and FAIL from the headless buttons, showed the same baseline PASS after live 3D flight, and reported Incomplete when Esc closed a running flight |
| Separate controller | Opened at step 0 and used its own flight-control loop for 1,440 acknowledged steps over 12 simulated seconds. It finished at 79.39 kt and 481.23 ft MSL |
| Controller protocol rejections | Short packet, short reply buffer, wrong version, step before open, repeated or skipped step, NaN control input, out-of-range input and rival client all rejected. Two accepted commands advanced exactly two steps |
| Controller departure without close | Service exited with an error and preserved the initial state and last completed step in the CSV |

[Reproduce the flights](../README.md#check-a-flight-requirement) · [Build a separate controller](controller-protocol.md)

[QNX latency benchmarks and scheduler traces](qnx-latency.md)
