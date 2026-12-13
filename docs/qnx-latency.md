# QNX latency benchmarks

The measurements use the QNX 8.0.0 x86_64 Quick Start image with four guest
vCPUs in QEMU/KVM on Fedora 44 with an Intel Core i7-8650U. [Target and toolchain](qnx-validation.md)

- [Message-driven priority inheritance](#message-driven-priority-inheritance)
- [Step 100 in the kernel trace](#step-100-in-the-kernel-trace)
- [QNX messages versus loopback UDP](#qnx-messages-versus-loopback-udp)
- [Timer pulses versus sleep](#timer-pulses-versus-sleep)
- [Quickstart rerun](#quickstart-rerun)
- [Trace a late flight step](#trace-a-late-flight-step)

## Message-driven priority inheritance

All three participants were pinned to guest CPU 1 using FIFO scheduling.
The server's base priority was 12, the contender's was 16, and the controller's
was 20. Immediately before each request the controller released the contender's
six-millisecond elapsed-time busy loop. Both modes executed the same 120 Hz C172
sequence. QNX message-driven priority inheritance is enabled by default. The fixed
mode suppresses it with `_NTO_CHF_FIXED_PRIORITY`. [QNX priority inheritance](https://www.qnx.com/developers/docs/8.0/com.qnx.doc.neutrino.sys_arch/topic/ipc_Priority_inheritance_messages.html)

Each condition ran three paired six-second trials with alternating order.
The first second of each trial was excluded from the timing statistics.
The summarizer checked all 720 recorded steps in each trial before excluding
warm-up. The recorded state fields matched exactly across all six trials.
A late reply exceeded 8.333 ms from scheduled release.

| Mode | Timed samples | Median round trip | p99 round trip | p99 release to reply | Late replies |
| --- | ---: | ---: | ---: | ---: | ---: |
| Fixed server priority | 1,800 | 6.259 ms | 6.652 ms | 7.788 ms | 5 |
| Message-driven inheritance | 1,800 | 0.218 ms | 0.568 ms | 2.193 ms | 0 |

Per-pair p99 release-to-reply values in ms were 7.679 to 2.109,
7.821 to 2.758, and 7.548 to 1.671. Under this synchronized load, inheritance
reduced the pooled median round trip by 96.5%, p99 round trip by 91.5%,
and p99 release-to-reply time by 71.8%.


All five original misses had round trips shorter than the 8.333 ms
budget. At trial 3, step 345, **2.717 ms before send** and **6.203 ms
round trip** totaled **8.920 ms from scheduled release**. The controller
had already used part of its budget before sending the request.
[Raw trials and host-only analysis](evidence/README.md)

![Original benchmark p99 round trip and a missed update broken into before-send and exchange time](media/priority-benchmark-3-2.png)

The separate three-second wide traces captured all 360 dispatch, reply
and load markers per mode on CPU 1. The load marker preceded every reply
with fixed priority. It followed every reply with inheritance enabled.

### Step 100 in the kernel trace

At fixed priority, JSBSim waited for the competing thread to run.
With inheritance, JSBSim ran at the controller's priority and replied first.
The bars show how long the controller waited in each mode for this step.
The table lists the individual events, timed from the controller's request.

![At step 100, the controller waited 6.258 ms with fixed priority and 0.272 ms with priority inheritance. With inheritance, JSBSim replied before the competing thread ran.](media/qnx-controller-reply-timing.png)

| Fixed priority | Inheritance enabled |
| --- | --- |
| +0 µs · Client dispatches at priority 20 | +0 µs · Client dispatches at priority 20 |
| +9 µs · Load thread runs at priority 16 | +20 µs · JSBSim thread runs at priority 20 |
| +6,025 µs · JSBSim thread runs at priority 12 | +272 µs · Client records the reply |
| +6,258 µs · Client records the reply | +281 µs · Load thread runs at priority 16 |

The timing experiment measures the native exchange and JSBSim step.
The reusable service adds per-step CSV logging outside this experiment.
These results characterize contention in the tested guest and schedule.

### Reproduce the priority experiment

Use a QNX guest with at least two vCPUs. Run from the unpacked demo bundle,
with a fresh directory name for each experiment.

```sh
sh benchmark.sh priority-results 6 4 priority
sh benchmark.sh priority-traces 3 4 trace-priority
```

Priority mode uses a single synchronized load thread. The worker-count
argument is used by the general load experiments. The trace mode needs an
instrumented guest and access to `sudo -n tracelogger`.

Copy the timing results to the build host and summarize them:

```sh
scp -r "$QNX_SSH:$qnx_demo_dir/priority-results" build/
python3 demo/tools/summarize_ipc.py build/priority-results
```

Use the untraced run for latency comparisons and the trace to inspect
scheduling order. Decode `priority-fixed.kev` and `priority-inherit.kev`
with the [traceprinter command below](#trace-a-late-flight-step). For step
100, find events 700 and 701 with `d0:0x00000064` on CPU 1 and compare the
server and load thread's `THRUNNING` events around them. Event 703
identifies the load thread with the same step number.

## QNX messages versus loopback UDP

The demo bundle includes a test program that sends throttle commands to a
separate JSBSim process and reads the resulting aircraft state. It compares
QNX native send/receive/reply with UDP over the QNX loopback interface. Both
transports use the same C172 model, time step, command sequence and state
fields. The native service and benchmark share the C172 initialization,
protocol payload and engine step. The benchmark measures the exchange
and simulation without the service's per-step CSV write.

Run the benchmark in the unpacked guest directory, using a new directory
for the results. This example uses 12 seconds per trial and four background
CPU workers for a four-vCPU guest.

```sh
sh benchmark.sh ipc-results 12 4
```

Copy the results directory to the host and summarize it in the project
workspace.

```bash
scp -r "$QNX_SSH:$qnx_demo_dir/ipc-results" build/
python3 demo/tools/summarize_ipc.py build/ipc-results
```

The benchmark runs three trials per transport on an idle guest and three
trials with CPU load. The summary checks the recorded aircraft state
at every step and excludes the first second of each trial from timing.
Round-trip time includes sending the command, calculating one flight step
and receiving the new state. A reply is late if it arrives after the next
step is due, about 8.33 ms after the current step's scheduled start. The
wake-up column shows how late the client started the exchange.

Use a consistent VM and host workload for comparisons. The processes
use the guest's default scheduling policy and priority. The measurements
describe this QEMU setup. [QNX native message passing](https://www.qnx.com/developers/docs/8.0/com.qnx.doc.neutrino.sys_arch/topic/ipc_Priority_inheritance_messages.html)

### Original transport measurements

QEMU/KVM ran with four vCPUs on a Fedora 44 host with an Intel Core
i7-8650U. The QNX desktop and launcher were open. Each row has 3,960
timed steps from three 12-second trials. The load condition added four
CPU workers to the guest.

| Guest load | Transport | Median round trip | 99th percentile | Late replies |
| --- | --- | ---: | ---: | ---: |
| No added load | UDP | 0.436 ms | 1.429 ms | 1 |
| No added load | QNX messages | 0.224 ms | 0.781 ms | 0 |
| Four CPU workers | UDP | 3.234 ms | 7.999 ms | 92 |
| Four CPU workers | QNX messages | 1.046 ms | 4.947 ms | 67 |

With CPU load, native messages reduced median round-trip time by 67.7%,
p99 round-trip time by 38.2%, and late replies by 27.2% in this run.
All 1,440 recorded aircraft states per trial matched exactly across all 12 trials.

### Updated transport measurements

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

## Timer pulses versus sleep

Both timing modes use native QNX messages and the same 120 Hz release
schedule. The sleep mode waits with `std::this_thread::sleep_until`. The
pulse mode arms a one-shot `CLOCK_MONOTONIC` timer for each absolute release
time and waits for a `SIGEV_PULSE` on a private channel. A step whose release
time has already passed starts immediately. Both modes execute every flight
step and count a reply after the next scheduled release as late. The guest
uses its ordinary timer settings and the benchmark runs as the regular user.
[QNX timers](https://www.qnx.com/developers/docs/8.0/com.qnx.doc.neutrino.lib_ref/topic/t/timer_settime.html)

Run from the unpacked QNX bundle.

```sh
sh benchmark.sh timer-results 12 4 timers
```

Copy and summarize the results on the host.

```sh
scp -r "$QNX_SSH:$qnx_demo_dir/timer-results" build/
python3 demo/tools/summarize_ipc.py build/timer-results
```

**Wake** is the delay from the scheduled release to sending the command.
**Reply** is the time from scheduled release to receiving the new flight
state. Compare these columns and the late reply count. The summary also
checks that the two pacing modes recorded identical flight state.

On the same four-vCPU QEMU setup, each row has 3,960 timed steps from
three 12-second trials. The QNX system clock tick was 1 ms.

| Guest load | Pacing | p99 wake delay | p99 reply time | Late replies |
| --- | --- | ---: | ---: | ---: |
| No added load | Sleep | 1.625 ms | 2.252 ms | 0 |
| No added load | Timer pulse | 2.355 ms | 2.709 ms | 0 |
| Four CPU workers | Sleep | 4.124 ms | 7.972 ms | 24 |
| Four CPU workers | Timer pulse | 4.591 ms | 8.651 ms | 49 |

All 1,440 recorded aircraft states per trial matched across all 12 trials.
Sleep had a lower p99 reply time in each loaded pair. In the pooled loaded
results, pulses increased p99 reply time by 8.5% and late replies from 24 to
49. The later rerun showed a smaller change in the other direction. Sleep
remains the default.

## Quickstart rerun

`./quickstart.sh --benchmark all` reran the three experiments in a
four-vCPU guest, with three six-second trials and 1,800 timed samples per
mode after warm-up. The table shows the loaded conditions. Flight state
matched exactly across all trials within each experiment.

| Comparison | Median round trip | p99 round trip | p99 release to reply | Late replies |
| --- | ---: | ---: | ---: | ---: |
| Fixed server priority → inheritance | 6.218 → 0.227 ms | 6.633 → 0.533 ms | 7.632 → 1.575 ms | 1 → 0 |
| Loopback UDP → QNX messages | 3.008 → 1.025 ms | 5.096 → 5.131 ms | 8.606 → 8.997 ms | 25 → 29 |
| Sleep → timer pulses | 1.023 → 1.039 ms | 5.041 → 4.981 ms | 8.876 → 8.401 ms | 26 → 20 |

The synchronized priority test again reduced p99 release-to-reply time
(79.4%). Native messages again reduced median round-trip time (65.9%),
while the loaded p99 and late-reply count were slightly higher than UDP.
Timer pulses reduced loaded p99 release-to-reply time by 5.4% in this run.
These are QEMU measurements under the documented workloads.

## Trace a late flight step

The diagnostic run saves a flight CSV and a QNX kernel event trace. Run it
on an instrumented QNX guest with `tracelogger` and access through
`sudo -n`. Only the trace logger runs with elevated privileges. Use
`trace-sleep` to capture the sleep baseline or `trace-pulse` for the pulse
timer. Each command uses four background CPU workers in this example.

```sh
sh benchmark.sh trace-results 4 4 trace-pulse
```

Copy the results to the host. Open `schedule.kev` in the QNX Momentics
System Profiler or decode it using the QNX SDP's host `traceprinter`.

```sh
scp -r "$QNX_SSH:$qnx_demo_dir/trace-results" build/
"$QNX_HOST/usr/bin/traceprinter" -n -p 't:%t CPU:%C %Z:%z ' \
  -f build/trace-results/schedule.kev -o build/trace-results/schedule.txt
```

Find a step in `flight.csv` with large `dispatch_ns` or `completion_ns`.
User events 700 and 701 bracket that step's request and reply. Their two
data fields hold the step number and the benchmark client PID. For that
client, look for a `THREADY` to `THRUNNING` gap before event 700 to see
how long the thread waited for CPU time. Compare events between 700 and
701 to inspect the time spent exchanging the command and state. The trace
run adds logging, so use the ordinary timing run for performance comparisons.
[QNX kernel tracing](https://www.qnx.com/developers/docs/8.0/com.qnx.doc.neutrino.utilities/topic/t/tracelogger.html)

In one loaded four-second pulse run, step 221 took 8.372 ms from
scheduled release to reply. The command went out 4.123 ms after its
scheduled release. The QNX trace showed that the client spent 3.921 ms
ready and waiting for a CPU immediately before sending. The exchange
including the flight calculation took another 4.250 ms. Both four-second
captures contained a request and reply marker for all 480 steps.
