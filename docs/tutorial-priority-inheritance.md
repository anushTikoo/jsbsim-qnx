# Find a missed deadline with JSBSim and QNX 8.0

A flight controller can get the right answer too late. In this lab you
will run a flight requirement, build a replacement controller, and use
QNX scheduling evidence to explain a deadline miss. Budget approximately
30 minutes once the SDK and guest are ready.

## 1. Build and establish a flight baseline

Follow the [quickstart](../README.md#quickstart) to start an x86_64 QNX 8.0
guest with at least two vCPUs and connect over SSH. Install Python 3 on the
Linux host for the analysis. The optional trace exercise requires an
instrumented guest with `sudo -n tracelogger` access. You can use the
published trace markers for that exercise.

```sh
./quickstart.sh --verify
```

Find the local results directory printed at the end. In it,
`baseline/verdict.txt` should show about **+9.23 ft/s** at 16 s.
`reduced-throttle/verdict.txt` should show about **−8.64 ft/s** at the same
time and report an expected failure. Both used a separate
[requirement file](../demo/flight/requirements/climb.xml).

**Try a variation.** Copy the climb requirement and change its threshold
from 0 to 10 ft/s. In the deployed guest bundle, run the baseline against
the stricter threshold. The flight should complete and return exit 3
because the new requirement fails.

```sh
sed 's/value="0"/value="10"/' flight/requirements/climb.xml > stricter-climb.xml
sh run.sh --scenario flight/scripts/climb-baseline.xml --headless \
    --requirements stricter-climb.xml --results stricter-results
echo "$?"
```

**Check your result.** The verdict should report the same measured value
for the baseline flight. Only the requirement changed.

## 2. Drive the simulator from a different process

Follow [Run your own controller](controller-protocol.md#run-your-own-controller)
to build the sample client as a separate executable. Change its
`target_airspeed` from 80 to 81 kt. Keep the service and the 76–84 kt
requirements unchanged. Run the client for 1,440 commands, then check the
result from the guest bundle.

```sh
flight/JSBSim-check-scenario --requirements controller \
    flight/requirements/controller.xml controller-run
```

Use the results directory you passed to the service if it differs from
`controller-run`. The archived [81 kt result](evidence/controller-81kt.txt)
shows an acknowledgement after 12 simulated seconds and two passing
checks. Each command advances one fixed 1/120-second step. This client is
driven by replies. The next exercise uses a separate wall-clock-paced
benchmark.

**Try a variation.** Build a second client targeting 70 kt and run it with
a fresh service. In the recorded exercise, the lowest airspeed in the
check window was 74.50 kt. The lower bound failed, with exit 3. The 81 kt
client passed under the same requirements.
[Both controller results](evidence/controller-target-comparison.txt)

## 3. Apply contention and measure against a budget

At 120 updates per second, a reply has about 8.333 ms from its scheduled
release until the next update is due. Run the paired priority trials
from the host.

```sh
./quickstart.sh --benchmark
```

The benchmark pins the client (FIFO P20), server (P12) and competing
task (P16) to one guest CPU. The contender is released before each send.
QNX channels inherit sender priority by default. The fixed mode passes
`_NTO_CHF_FIXED_PRIORITY` to suppress it. Compare the two modes in the
printed output. The exact timings depend on your guest and host load.
[QNX channel flags](https://www.qnx.com/developers/docs/8.0/com.qnx.doc.neutrino.lib_ref/topic/c/channelcreate.html)

To check the original and rerun datasets without repeating the benchmark:

```sh
python3 demo/tools/inspect_evidence.py
```

**Find one miss.** In original fixed-priority trial 3, step 345 took
2.717 ms before sending and 6.203 ms from send to reply. Add the two to
get 8.920 ms from scheduled release. The round trip fit the budget.
The elapsed time from release exceeded it. Read
[the underlying samples](evidence/priority-original/) and compare the
`dispatch_ns`, `round_trip_ns`, and `completion_ns` columns for this row.

## 4. Confirm the run order

On an instrumented guest, capture a separate trace.

```sh
./quickstart.sh --benchmark trace-priority
```

Follow the [trace decoding instructions](qnx-latency.md#trace-a-late-flight-step).
Find events 700 (dispatch), 701 (reply) and 703 (competing task) for step 100
on CPU 1. Use the [archived markers](evidence/trace/) if tracing is
unavailable. With fixed priority, the competing task marker comes first.
With inheritance, the reply marker comes first. Compare all 360 requests
in each trace with the evidence script.

The dynamics run at a fixed simulated timestep on each accepted command,
so seconds spent waiting for CPU time and seconds advanced in the model
are separate quantities. The benchmark checks that every stored flight
state agrees. The deadline calculation checks when a controller actually
received it.

**Try another variation.** From an unpacked guest bundle, run
`sh benchmark.sh priority-longer 12 4 priority` and compare the new
distribution and miss count. Report the sample count and guest setup
with the result. Use untraced trials for latency and the separate
instrumented run to explain the execution order.
