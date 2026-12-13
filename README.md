# JSBSim on QNX 8.0

A port of [JSBSim](https://github.com/JSBSim-Team/jsbsim), the open-source
flight dynamics engine, to **QNX 8.0 x86_64**. Run a flight test, check its
measurements against a requirement, or connect your own controller process.
The project builds the JSBSim CLI and static library. JSBSim and the Godot
viewer both run inside the QNX guest.

JSBSim accepted the QNX portability changes upstream. This repository builds
the pinned v1.3.3 release with the documented patches for reproducibility.
[Merged JSBSim PR #1568](https://github.com/JSBSim-Team/jsbsim/pull/1568) ·
[Upstream validation](docs/upstream-validation.md)

![Cessna 172 climbing past Runway 20 during the live JSBSim scenario on QNX](docs/media/runway-cover-3-2.jpg)

*Live Runway 20 scenario captured on QNX 8.0 in QEMU.*
[Takeoff and landing](docs/flight-demo.md#watch-a-runway-flight)

**Can a flight pass while the controller misses its deadline?** In a
controlled QEMU workload, the flight state matched across all six timing
trials. With fixed server priority, **5 of 1,800** replies arrived late.
With QNX priority inheritance, **0 of 1,800** did.

[Quickstart](#quickstart) · [Interactive replay of recorded QNX experiments](https://anushtikoo.github.io/jsbsim-qnx/evidence/replay.html) ·
[Recorded evidence](docs/evidence/README.md) ·
[Guided QNX codelab](https://anushtikoo.github.io/jsbsim-qnx/codelab.html) · [QNX Codelabs PR #149](https://github.com/qnx/codelabs/pull/149) · [Markdown tutorial](docs/tutorial-priority-inheritance.md) · [Controller protocol](docs/controller-protocol.md)

- [Run a flight regression](#run-a-flight-regression)
- [Try the features](#try-the-features)
- [Verification](#verification)
- [QNX technologies and benchmark results](#qnx-technologies-and-benchmark-results)
- [License](#license)

## Quickstart

Install QNX SDP 8.0 on an x86_64 Linux host and start a QNX 8.0 x86_64 guest.
You'll need Git, CMake, Ninja, Bash, GNU tar and coreutils, OpenSSH, and
`flock` from util-linux. Benchmarks that print a summary also need Python 3.

QNX SDP 8.0.6 officially supports Ubuntu Desktop 22.04 and 24.04 LTS and
RHEL 9 on x86_64 Linux. We tested this project on Fedora 44.
[QNX SDP host support](https://developers.qnx.com/developers/docs/relnotes8.0/com.qnx.doc.release_notes/topic/8.0.6_prod_release_notes/8.0.6_rn.html)

1. Start the [QNX Quick Start image](docs/flight-demo.md#quick-start-image-and-demo-build).
   The guest's address appears on the desktop.
2. From the repository, set the guest address and check your setup. Use an
   existing SSH key and establish trust with a regular SSH connection first.

   ```sh
   git clone https://github.com/anushTikoo/jsbsim-qnx.git
   cd jsbsim-qnx
   export QNX_SSH=qnxuser@GUEST_IP
   ssh "$QNX_SSH" uname -a
   ./quickstart.sh --doctor
   ```

3. Build, deploy, and open the launcher on the QNX desktop.

   ```sh
   ./quickstart.sh
   ```

The script uses a sourced SDP or looks in `~/qnx800`. Set `QNX_SDP` if yours
is elsewhere and use `--ssh-port PORT` for a forwarded port. If the guest is
missing Godot, install `godot-templates` on QNX for the desktop demo.
[QNX launcher screenshot](docs/flight-demo.md#qnx-launcher) · [Manual build and deployment](docs/build-and-deploy.md) · [Architecture](docs/architecture.md)

## Run a flight regression

Can the C172 still climb at 16 seconds after a throttle reduction? Run
`./quickstart.sh --verify` to compare two scenarios against the same
requirement, **climb rate above 0 at 16 s**. The reduced-throttle case
first recorded a descent at 13.1 s. At 16 s it was still above its
altitude at the throttle change. [Climb-rate comparison](docs/media/climb-comparison-3-2.png)

| Scenario | Measured climb rate | Verdict |
| --- | ---: | --- |
| [Baseline](demo/flight/scripts/climb-baseline.xml) | +553.8 ft/min | PASS |
| [Throttle reduced to 75% of the trim setting at 8 s](demo/flight/scripts/climb.xml) | −518.7 ft/min | FAIL |

Use **Run live** to watch either case on QNX, or run it headlessly and
use the exit code, CSV and verdict in a regression suite. A team can also
run its own QNX controller process and check the recorded response.
[Scenario workflow](docs/flight-demo.md#run-a-flight-requirement-in-ci-or-on-the-qnx-desktop) ·
[Requirements XML](demo/flight/requirements/climb.xml) ·
[Connect your controller](docs/controller-protocol.md#run-your-own-controller)

## Try the features

| Try | Command or action |
| --- | --- |
| Watch a full flight | In the launcher, select **Runway 20 takeoff and landing** → **Run live**. Press **V** to switch cameras. |
| Fly manually | `./quickstart.sh --manual` or choose **Start manual flight**. Press **H** for controls. |
| Import a flight and set requirements | Use **Import XML…** and **Requirements XML…** for guest files, then **Run live** or **Run for logs**. [Scenario and requirements guide](docs/flight-demo.md) |
| Check the port and sample controller over SSH | `./quickstart.sh --verify` runs the upstream flight, runway flight, baseline pass, expected reduced-throttle failure, invalid XML check, separate controller, and protocol rejection and disconnect tests. Godot is optional for this mode. |
| Measure QNX priority inheritance | `./quickstart.sh --benchmark` prints the latency comparison and checks that the two modes produce the same flight state. |
| Run all timing comparisons | `./quickstart.sh --benchmark all` also compares native messages with UDP and timer pulses with sleep. Allow about three minutes for the trials. |
| Capture kernel traces | `./quickstart.sh --benchmark trace-priority` requires an instrumented QNX guest with access to `sudo -n tracelogger`. [Latency and trace guide](docs/qnx-latency.md) |
| Build a separate controller | [Controller interface and pass/fail checks](docs/controller-protocol.md) |

The script reuses the cross-build under `build/quickstart/`. For verification
and benchmark runs, it prints the local directory containing the output,
including CSVs, verdicts, and logs. The guest bundle stays available at the
path printed during deployment. Benchmark timings vary with the guest
configuration and host load.

## Verification

Tested on **QNX 8.0.0 x86_64 in QEMU**, built with **QNX SDP 8.0.6** and
**QNX GCC 12.2.0**. Three runs of the upstream C172 scenario produced
byte-identical CSVs with 2,001 samples. The separate controller completed
**1,440 steps** over 12 simulated seconds and passed both airspeed checks.
The QNX build also passed JSBSim's unchanged **10,000-second orbital
reference case**. The maximum difference across 115 output columns was
about **1.0 × 10⁻⁸**, within the upstream tolerance of **1 × 10⁻⁵**.
[Captured QNX output and validation results](docs/qnx-validation.md#captured-verification-output)

## QNX technologies and benchmark results

These comparisons ran under CPU load in a four-vCPU QEMU guest at 120 Hz.
Every comparison produced identical recorded flight state across its modes.
A reply is late when it arrives after the next step is due.

| QNX technology | Measured result |
| --- | --- |
| [Native message passing](docs/qnx-latency.md#qnx-messages-versus-loopback-udp) exchanges controls and flight state with a separate controller. | Compared with loopback UDP, median round trip fell from 3.234 to 1.046 ms (**67.7% lower**), p99 round trip from 7.999 to 4.947 ms (**38.2% lower**), and late replies from 92 to 67 (**27.2% fewer**) in the original loaded test. |
| [Message-driven priority inheritance](docs/qnx-latency.md#message-driven-priority-inheritance) lets the server handle a request at the higher-priority controller's priority. | In the fixed-priority comparison, median round trip fell from 6.259 to 0.218 ms (**96.5% lower**), p99 round trip from 6.652 to 0.568 ms (**91.5% lower**), and p99 scheduled-release-to-reply time from 7.788 to 2.193 ms (**71.8% lower**). Late replies fell from 5 to 0. |
| [Timer pulses](docs/qnx-latency.md#timer-pulses-versus-sleep) tested a different way to wake the controller for each step. | In the original loaded test, p99 scheduled-release-to-reply time rose from 7.972 to 8.651 ms (**8.5% higher**) and late replies rose from 24 to 49. Results varied on rerun, so sleep remains the default. |

A kernel trace shows the cause of the priority result. At step 100, the
fixed-priority server waited behind the load thread and replied in
6.258 ms. With inheritance, JSBSim ran at the controller's priority and
replied in 0.272 ms before the load thread ran.
[Controller reply timing from the QNX kernel trace](docs/qnx-latency.md#step-100-in-the-kernel-trace)

A later run reproduced the priority-inheritance gains. Native messaging
still cut the median round trip, while late replies and tail latency varied.
The scheduler trace uses QNX kernel instrumentation to verify the execution
order of the three FIFO threads pinned to one guest CPU.
Run `./quickstart.sh --benchmark all` to compare the three on your guest.
[Benchmark methods, rerun results, and kernel traces](docs/qnx-latency.md)

## License

The port and demo source are available under LGPL 2.1. Build the target bundle
locally with the QNX SDK and the pinned JSBSim checkout. [License](LICENSE) · [Third-party notices](THIRD_PARTY_NOTICES.md)
