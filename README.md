# JSBSim on QNX 8.0

- [Overview](#overview)
- [Quickstart](#quickstart)
- [Try the features](#try-the-features)
- [Verification](#verification)
- [QNX technologies and benchmark results](#qnx-technologies-and-benchmark-results)
- [License](#license)

## Overview

A port of [JSBSim](https://github.com/JSBSim-Team/jsbsim), the open-source
flight dynamics engine, to **QNX 8.0 x86_64**. Build the CLI and static library,
run a Cessna 172 flight test, or connect your own local controller. The demo
runs JSBSim and its Godot viewer inside the QNX guest.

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
[Manual build and deployment](docs/build-and-deploy.md) · [Architecture](docs/architecture.md)

## Try the features

| Try | Command or action |
| --- | --- |
| Watch a full flight | In the launcher, select **Runway 20 takeoff and landing** → **Run live**. Press **V** to switch cameras. |
| Fly manually | `./quickstart.sh --manual` or choose **Start manual flight**. Press **H** for controls. |
| Import a flight and set requirements | Use **Import XML…** and **Requirements XML…** for guest files, then **Run live** or **Run for logs**. [Scenario and requirements guide](docs/flight-demo.md) |
| Check the port and sample controller over SSH | `./quickstart.sh --verify` runs the upstream flight, runway flight, baseline pass, expected reduced-throttle failure, invalid XML check, and separate controller. Godot is optional for this mode. |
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
byte-identical CSVs with 2,001 samples. [Flight and controller validation](docs/qnx-validation.md)

## QNX technologies and benchmark results

These comparisons ran under CPU load in a four-vCPU QEMU guest at 120 Hz.
Every comparison produced identical recorded flight state across its modes.
A reply is late when it arrives after the next step is due.

| QNX technology | Measured result |
| --- | --- |
| [Native message passing](docs/qnx-latency.md#qnx-messages-versus-loopback-udp) exchanges controls and flight state with a separate controller. | Compared with loopback UDP, median round trip fell from 3.234 to 1.046 ms (**67.7% lower**), p99 round trip from 7.999 to 4.947 ms (**38.2% lower**), and late replies from 92 to 67 (**27.2% fewer**) in the original loaded test. |
| [Message-driven priority inheritance](docs/qnx-latency.md#message-driven-priority-inheritance) lets the server handle a request at the higher-priority controller's priority. | In the fixed-priority comparison, median round trip fell from 6.259 to 0.218 ms (**96.5% lower**), p99 round trip from 6.652 to 0.568 ms (**91.5% lower**), and p99 scheduled-release-to-reply time from 7.788 to 2.193 ms (**71.8% lower**). Late replies fell from 5 to 0. |
| [Timer pulses](docs/qnx-latency.md#timer-pulses-versus-sleep) tested a different way to wake the controller for each step. | In the original loaded test, p99 scheduled-release-to-reply time rose from 7.972 to 8.651 ms (**8.5% higher**) and late replies rose from 24 to 49. Results varied on rerun, so sleep remains the default. |

A later run reproduced the priority-inheritance gains. Native messaging
still cut the median round trip, while late replies and tail latency varied.
Run `./quickstart.sh --benchmark all` to compare the three on your guest.
[Benchmark methods, rerun results, and kernel traces](docs/qnx-latency.md)

## License

The port and demo source are available under LGPL 2.1. Build the target bundle
locally with the QNX SDK and the pinned JSBSim checkout. [License](LICENSE) · [Third-party notices](THIRD_PARTY_NOTICES.md)
