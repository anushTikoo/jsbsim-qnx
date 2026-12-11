# JSBSim on QNX 8.0

- [Overview](#overview)
- [Build the port](#build-the-port)
- [Smoke-test JSBSim over SSH](#smoke-test-jsbsim-over-ssh)
- [Launch the demo on QNX](#launch-the-demo-on-qnx)
- [Check a flight requirement](#check-a-flight-requirement)
- [Connect a controller](#connect-a-controller)
- [Verification](#verification)
- [License](#license)

## Overview

A port of [JSBSim](https://github.com/JSBSim-Team/jsbsim), the open-source
flight dynamics engine, to **QNX 8.0 x86_64**. Build the CLI and static library,
run a Cessna 172 flight test, or connect your own local controller. The demo
runs JSBSim and its Godot viewer inside the QNX guest.

Start with the SSH smoke test to verify the port itself. Use the desktop demo
to watch a takeoff and landing or compare two scenarios against the same
flight requirement. [Architecture and data flow](docs/architecture.md)

## Build the port

On the build host, install Git, CMake, Ninja, and QNX SDP 8.0. From this
repository, fetch the pinned JSBSim v1.3.3 source and apply the two patches.

```sh
git clone https://github.com/JSBSim-Team/jsbsim.git jsbsim-upstream
git -C jsbsim-upstream switch --detach 66f7fafc07fe13e7ede9db20873030fed2881713
git -C jsbsim-upstream apply ../patches/0001-support-qnx-sockets.patch
git -C jsbsim-upstream apply ../patches/0002-use-posix-strerror-on-qnx.patch
```

Adjust the SDK path for your installation, then build.

```sh
source "$HOME/qnx800/qnxsdp-env.sh"
cmake -S jsbsim-upstream -B build/qnx -G Ninja \
  --toolchain "$PWD/cmake/qnx-x86_64.cmake" \
  -DCMAKE_BUILD_TYPE=Release -DBUILD_PYTHON_MODULE=OFF -DBUILD_DOCS=OFF
cmake --build build/qnx --target JSBSim --parallel
```

The outputs are `build/qnx/src/JSBSim` and `build/qnx/src/libJSBSim.a`.
The patches add QNX socket headers and linkage and select the POSIX
`strerror_r` implementation.

## Smoke-test JSBSim over SSH

Start your QNX 8.0 x86_64 guest. For the QNX Quick Start image in QEMU, run
`mkqnximage --run` from its image directory after sourcing the SDP.

From this repository on your build host, replace `GUEST_IP` with the address
shown in the QNX guest. Then copy the CLI and the upstream C172 scenario.

```sh
QNX_SSH=qnxuser@GUEST_IP
ssh "$QNX_SSH" uname -a

mkdir -p build/c172-data/aircraft build/c172-data/scripts
cp -R jsbsim-upstream/aircraft/c172x build/c172-data/aircraft/
cp -R jsbsim-upstream/engine jsbsim-upstream/systems build/c172-data/
cp jsbsim-upstream/scripts/c1723.xml build/c172-data/scripts/
cp build/qnx/src/JSBSim build/c172-data/

qnx_flight_dir=$(ssh "$QNX_SSH" 'mktemp -d /tmp/jsbsim.XXXXXX')
scp -r build/c172-data/. "$QNX_SSH:$qnx_flight_dir/"
ssh "$QNX_SSH" "cd '$qnx_flight_dir' && ./JSBSim --root=. --script=scripts/c1723.xml --nohighlight"
```

A successful run completes 200 simulated seconds and writes `JSBout172B.csv`
on the guest.

## Launch the demo on QNX

With the QNX desktop running, check the Godot Screen template on the guest.

```sh
ssh "$QNX_SSH" /system/bin/godot-template-release-qnxscreen --version
```

If the template is missing, install `godot-templates` on the guest with
`sudo apk add godot-templates`. [QNX Godot setup](https://qnx.github.io/codelabs/godot-codelab/index.html)

Package and deploy the demo from the build host.

```sh
bash demo/build.sh
qnx_demo_dir=$(ssh "$QNX_SSH" 'mktemp -d "$HOME/jsbsim-demo.XXXXXX"')
scp build/jsbsim-qnx-demo.tar.gz "$QNX_SSH:$qnx_demo_dir/"
ssh "$QNX_SSH" "cd '$qnx_demo_dir' && tar -xzf jsbsim-qnx-demo.tar.gz"
ssh -t "$QNX_SSH" "cd '$qnx_demo_dir' && sh run.sh"
```

On the QNX desktop, select **Runway 20 takeoff and landing**, then **Run live**.
Press **V** to change cameras or **Esc** to return to the launcher. Use
**Run for logs** to skip the 3D view, **Import XML…** to open a scenario file
on the guest, or **Start manual flight** to fly with keyboard controls.
Inside the launcher, **Console** shows events and errors, and **Measurements CSV**
shows sampled flight data. [Flight demo guide](docs/flight-demo.md)

## Check a flight requirement

Choose **Climb check · baseline** and **Climb check · reduced throttle** in
the launcher to compare two runs. Both ask the same question. Is the C172
still climbing at 16 simulated seconds?

To run the same checks without the desktop, use the unpacked bundle on QNX.

```sh
sh run.sh --scenario flight/scripts/climb-baseline.xml --headless --require-climb
sh run.sh --scenario flight/scripts/climb.xml --headless --require-climb
```

The baseline passed at **+553.8 ft/min**. The reduced-throttle flight failed
at **−518.7 ft/min**, as expected. Each run saves the input, measurements,
verdict, and run provenance. [Write your own requirements](docs/flight-demo.md#set-your-own-flight-requirements)

## Connect a controller

From two QNX terminals in the unpacked bundle, start the service and give
the sample client the PID and channel ID printed by the service.

```sh
# Terminal 1
flight/JSBSim-controller flight controller-run

# Terminal 2
flight/JSBSim-controller-client SERVER_PID CHANNEL_ID 1440
```

The sample flies 12 simulated seconds and the service saves
`controller-run/controller.csv`. [Build your own client and check its results](docs/controller-protocol.md)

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
