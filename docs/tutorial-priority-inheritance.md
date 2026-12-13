# Find a missed deadline with JSBSim and QNX 8.0

A flight controller can get the right answer too late. In this lab you
will run a flight requirement, build a replacement controller, and use
QNX scheduling evidence to explain a deadline miss. Budget approximately
30 minutes once the SDK and guest are ready. The opening exercise takes
about two minutes and works in any browser.

[Open the guided codelab](https://anushtikoo.github.io/jsbsim-qnx/codelab.html)

## 0. Find a missed deadline in your browser

[Open the replay of the recorded QNX experiments](https://anushtikoo.github.io/jsbsim-qnx/evidence/replay.html).
Under **What made a reply late?**, select **Trial 3, step 345**.
The controller runs at 120 Hz, so it has 8.333 ms per update. The
round trip took 6.203 ms. **Did the controller meet its deadline?**
Check **Before send** before opening the answer.

<details>
<summary>Check your answer</summary>
<p>The controller had already used <strong>2.717 ms</strong> before sending. The reply
arrived <strong>8.920 ms</strong> after the scheduled release, about <strong>0.587 ms late</strong>.
The round trip measures the exchange. The deadline includes the time
before sending, too.</p>
</details>

Try the other four misses. Does each round trip fit the budget?
In the next exercises, you will reproduce the benchmark and use QNX kernel
tracing to explain the run order.

## 1. Build and establish a flight baseline

Follow the [quickstart](https://github.com/anushTikoo/jsbsim-qnx#quickstart) to start an x86_64 QNX 8.0
guest with at least two vCPUs and connect over SSH. Install Python 3 on the
Linux host for the analysis. The optional trace exercise requires an
instrumented guest with `sudo -n tracelogger` access. You can use the
published trace markers for that exercise.

**Linux host, in the repository root**

```sh
./quickstart.sh --verify
```

Find the local results directory printed at the end. In it,
`baseline/verdict.txt` should show about **+9.23 ft/s** at 16 s.
`reduced-throttle/verdict.txt` should show about **−8.64 ft/s** at the same
time and report an expected failure. Both used a separate
[requirement file](https://github.com/anushTikoo/jsbsim-qnx/blob/main/demo/flight/requirements/climb.xml).

**Try a variation.** Copy the climb requirement and change its threshold
from 0 to 10 ft/s. In the deployed guest bundle, run the baseline against
the stricter threshold. The flight should complete and return exit 3
because the new requirement fails.

**QNX guest, in the deployed bundle**

```sh
sed 's/value="0"/value="10"/' flight/requirements/climb.xml > stricter-climb.xml
sh run.sh --scenario flight/scripts/climb-baseline.xml --headless \
    --requirements stricter-climb.xml --results stricter-results
echo "$?"
```

**Check your result.** The verdict should report the same measured value
for the baseline flight. Only the requirement changed.

## 2. Drive the simulator from a different process

Follow [Run your own controller](https://github.com/anushTikoo/jsbsim-qnx/blob/main/docs/controller-protocol.md#run-your-own-controller)
to build the sample client as a separate executable. Change its
`target_airspeed` from 80 to 81 kt. Keep the service and the 76–84 kt
requirements unchanged. Run the client for 1,440 commands, then check the
result from the guest bundle.

**QNX guest, in the deployed bundle**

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
release until the next update is due. The benchmark pins the client (FIFO P20), server (P12) and
competing task (P16) to one guest CPU. The contender is released before
each send.

The [benchmark source](https://github.com/anushTikoo/jsbsim-qnx/blob/main/demo/flight/ipc-benchmark.cpp)
passes `fixed ? _NTO_CHF_FIXED_PRIORITY : 0` into `transport.open()`.
In the native transport, that argument becomes `ChannelCreate(channel_flags)`.
With flags set to 0, QNX can run the receiver at the sender's priority.
With `_NTO_CHF_FIXED_PRIORITY`, the server keeps its configured priority.
The client blocks in `MsgSend()` until the server replies. Both modes
advance JSBSim by the same fixed timestep for each command.
[QNX channel flags](https://www.qnx.com/developers/docs/8.0/com.qnx.doc.neutrino.lib_ref/topic/c/channelcreate.html)

**Predict the result.** After the P20 controller blocks, who gets the
CPU first, the P12 server or the P16 competing task? Write down your
prediction for each mode before running it.

**Linux host, in the repository root**

```sh
./quickstart.sh --benchmark
```

**Expected output.** Compare the p99 round trip, p99 release-to-reply
time, and late reply count across the two modes. The published experiment
recorded 5 late replies with fixed priority and 0 with inheritance, out
of 1,800 timed updates in each mode. The flight states matched. Your
timing and miss count will depend on the guest and host load.

To check the original and rerun datasets without repeating the benchmark:

```sh
python3 demo/tools/inspect_evidence.py
```

**Find one miss.** In original fixed-priority trial 3, step 345 took
2.717 ms before sending and 6.203 ms from send to reply. Add the two to
get 8.920 ms from scheduled release. The round trip fit the budget.
The elapsed time from release exceeded it. Read
[the underlying samples](https://github.com/anushTikoo/jsbsim-qnx/tree/main/docs/evidence/priority-original) and compare the
`dispatch_ns`, `round_trip_ns`, and `completion_ns` columns for this row.

## 4. Confirm the run order

On an instrumented guest, capture a separate trace.

**Linux host, with the guest running**

```sh
./quickstart.sh --benchmark trace-priority
```

Follow the [trace decoding instructions](https://github.com/anushTikoo/jsbsim-qnx/blob/main/docs/qnx-latency.md#trace-a-late-flight-step).
Find events 700 (dispatch), 701 (reply) and 703 (competing task) for step 100
on CPU 1. Use the [archived markers](https://github.com/anushTikoo/jsbsim-qnx/tree/main/docs/evidence/trace) if tracing is
unavailable. With fixed priority, the competing task marker comes first.
With inheritance, the reply marker comes first. Compare all 360 requests
in each trace with the evidence script. The archived trace showed the
reply first in 360 of 360 steps with inheritance and 0 of 360 with
fixed priority.

![Kernel trace at step 100. The competing task precedes the reply with fixed priority. With inheritance, the reply precedes the competing task.](media/qnx-controller-reply-timing.png)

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


## 5. Troubleshoot

| Symptom | Check |
| --- | --- |
| SSH fails | Confirm the guest IP and login. Set `QNX_SSH` to `user@address`, then run `ssh -o BatchMode=yes "$QNX_SSH" uname -a`. Connect interactively first if the host key or login needs setup. |
| `qcc` or the SDK environment is missing | On Linux, source `qnxsdp-env.sh` from your QNX SDP installation and run `./quickstart.sh --doctor`. Check `QNX_HOST` and `QNX_TARGET` in that same shell. |
| Priority benchmark fails to set CPU affinity | Run `pidin syspage=cpuinfo` in the guest. Start the VM with at least two vCPUs. The experiment pins its participants to CPU 1. |
| Trace capture fails | Check `command -v tracelogger` in the guest, confirm the guest boots an instrumented kernel and verify permission to run the logger with `sudo -n`. Use the archived trace markers to finish the exercise if capture is unavailable. |
| A separate controller cannot connect | Start the service first, wait for its endpoint file, and pass that current file to the client on the same QNX guest. Check the service log and use a fresh results directory for a new run. |
| Both modes show zero misses | Compare release-to-reply p99 and the long tail of the samples, and check the trace for run order. Zero misses means those replies fit the budget in this run. If the timing distributions also overlap, repeat the paired trials under the same workload and report what you measured. |

## 6. Knowledge check

<details>
<summary>Can flight-state checks pass while a deadline check fails?</summary>
<p>Yes. Every accepted command advances the same simulated timestep.
Scheduling can delay a correct reply past the budget without changing
the recorded state.</p>
</details>

<details>
<summary>Why was priority inheritance relevant here?</summary>
<p>Once the client blocked, the P16 contender could run ahead of the
fixed P12 server. On the default channel, the server could run at P20
while handling the request, so it could reply before the contender ran.
Use the trace to check whether that order occurred in your run.</p>
</details>

<details>
<summary>Which clock interval would you report to a controller developer?</summary>
<p>Use scheduled release to reply for the deadline check. Also report the
round trip to help distinguish pre-send delay from the time spent waiting
for the exchange.</p>
</details>
