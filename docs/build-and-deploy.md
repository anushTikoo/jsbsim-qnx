# Manual build and deployment

These steps show how to build the pinned port and run it on QNX without
the [quickstart script](../README.md#quickstart).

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
shows sampled flight data. [Flight demo guide](flight-demo.md)
