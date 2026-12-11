# JSBSim on QNX 8.0

- [Overview](#overview)
- [Quickstart](#quickstart)
- [Try the features](#try-the-features)
- [Verification](#verification)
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

In a controlled QEMU contention test, QNX message-driven priority inheritance
reduced p99 scheduled-release-to-reply time from **7.788 ms to 2.193 ms**.
Both modes produced identical flight state. [Benchmark setup, results, and kernel traces](docs/qnx-latency.md)

## License

The port and demo source are available under LGPL 2.1. Build the target bundle
locally with the QNX SDK and the pinned JSBSim checkout. [License](LICENSE) · [Third-party notices](THIRD_PARTY_NOTICES.md)
