# QNX 8.0 flight and controller validation

The target was the QNX 8.0.0 x86_64 Quick Start image with four guest
vCPUs on QEMU/KVM. The host was Fedora 44 on an Intel Core i7-8650U.
The build used QNX SDP 8.0.6, QNX GCC 12.2.0, and JSBSim v1.3.3 at
`66f7fafc07fe13e7ede9db20873030fed2881713`. The viewer uses the QNX
Screen Godot template `4.4.2.rc.qnx_self_hosted`.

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

[Reproduce the flights](../README.md#run-a-flight-requirement-in-ci-or-on-the-qnx-desktop) · [Build a separate controller](controller-protocol.md)

## Message-driven priority inheritance

All three participants were pinned to guest CPU 1 using FIFO scheduling.
The server's base priority was 12, the contender's was 16, and the controller's
was 20. Immediately before each request the controller released the contender's
six-millisecond elapsed-time busy loop. Both modes executed the same 120 Hz C172
sequence. The comparison changed the native channel's `_NTO_CHF_FIXED_PRIORITY`
flag. [QNX priority inheritance](https://www.qnx.com/developers/docs/8.0/com.qnx.doc.neutrino.sys_arch/topic/ipc_Priority_inheritance_messages.html)

Each condition ran three paired six-second trials with alternating order.
The first second of each trial was excluded from the timing statistics.
The summarizer checked all 720 recorded steps in each trial before excluding
warm-up. The recorded state fields matched exactly across all six trials.
A late reply exceeded 8.333 ms from scheduled release.

| Mode | Timed samples | p99 round trip | p99 release to reply | Late replies |
| --- | ---: | ---: | ---: | ---: |
| Fixed server priority | 1,800 | 6.652 ms | 7.788 ms | 5 |
| Message-driven inheritance | 1,800 | 0.568 ms | 2.193 ms | 0 |

Per-pair p99 release-to-reply values in ms were 7.679 to 2.109,
7.821 to 2.758, and 7.548 to 1.671. The pooled improvement was 71.8%
under this deliberately synchronized load.

The separate three-second wide traces captured all 360 dispatch, reply
and load markers per mode on CPU 1. The load marker preceded every reply
with fixed priority. It followed every reply with inheritance enabled.
For example, the kernel recorded this order at step 100. Times are
relative to each trace's dispatch marker.

| Fixed priority | Inheritance enabled |
| --- | --- |
| +0 µs · Client dispatches at priority 20 | +0 µs · Client dispatches at priority 20 |
| +9 µs · Load thread runs at priority 16 | +20 µs · JSBSim thread runs at priority 20 |
| +6,025 µs · JSBSim thread runs at priority 12 | +272 µs · Client records the reply |
| +6,258 µs · Client records the reply | +281 µs · Load thread runs at priority 16 |

The timing experiment measures the native exchange and JSBSim step.
The reusable service adds per-step CSV logging outside this experiment.
These results characterize contention in the tested guest and schedule.
[Reproduction commands](../README.md#measure-qnx-message-driven-priority-inheritance)

## Updated UDP comparison

With the shared controller payload and step function, the six-second
transport rerun produced the following across 1,800 timed samples per
row. All 12 trials recorded identical aircraft state at every step.
These trials used the guest's default process priorities.

| Guest load | Transport | p99 round trip | p99 release to reply | Late replies |
| --- | --- | ---: | ---: | ---: |
| No added load | UDP | 1.022 ms | 2.080 ms | 0 |
| No added load | QNX messages | 0.631 ms | 2.746 ms | 0 |
| Four CPU workers | UDP | 7.984 ms | 10.595 ms | 50 |
| Four CPU workers | QNX messages | 4.931 ms | 8.069 ms | 14 |

The original twelve-second transport and timer-pulse results are retained
in the build guide. [Benchmark and prior results](../README.md#measure-qnx-controller-latency)
