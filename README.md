# JSBSim on QNX 8.0

This port builds the standalone JSBSim executable and static flight dynamics
library for QNX 8.0 x86_64.

## Build

Use Git, CMake, Ninja, and the QNX SDP. The build uses bundled Expat with the Python module and documentation build disabled.

```sh
git clone https://github.com/JSBSim-Team/jsbsim.git jsbsim-upstream
git -C jsbsim-upstream switch --detach 66f7fafc07fe13e7ede9db20873030fed2881713
git -C jsbsim-upstream apply ../patches/0001-support-qnx-sockets.patch
git -C jsbsim-upstream apply ../patches/0002-use-posix-strerror-on-qnx.patch

source /path/to/qnx800/qnxsdp-env.sh
cmake -S jsbsim-upstream -B build/qnx -G Ninja \
  --toolchain "$PWD/cmake/qnx-x86_64.cmake" \
  -DCMAKE_BUILD_TYPE=Release -DBUILD_PYTHON_MODULE=OFF -DBUILD_DOCS=OFF
cmake --build build/qnx --target JSBSim --parallel
```

The pinned revision is upstream release v1.3.3. The patches include socket declarations explicitly, link against QNX's libsocket, and select the POSIX `strerror_r` implementation. [Upstream JSBSim](https://github.com/JSBSim-Team/jsbsim)

## Run a Cessna 172 scenario

Start your QNX 8.0 x86_64 guest and set `QNX_SSH` to its SSH address.

```sh
QNX_SSH=qnxuser@192.168.122.146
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

The scenario simulates 200 seconds of Cessna 172 flight and reports changes in calibrated airspeed and altitude above ground.

## Verification

Tested with QNX SDP 8.0.6 and QNX GCC 12.2.0, targeting QNX 8.0.0 x86_64 in QEMU. Two runs of the initial build and one run from a clean, patched rebuild produced byte-identical CSVs with 2,001 samples each, from 0 to 200 simulated seconds.

The same scenario and source revision built natively on Fedora with GCC 16.2.1 produced the same sample times. The figures below are maximum observed differences across those samples. Angular differences use the shortest distance around the 360° wrap.

| Flight output | Maximum difference |
| --- | ---: |
| Altitude above ground | 0.238 ft |
| Total speed | 0.084 ft/s |
| Roll | 0.869° |
| Pitch | 0.0705° |
| Heading | 0.838° |

These results cover the C172 scenario defined in `scripts/c1723.xml`.

## License

[License](LICENSE) · [Third-party notices](THIRD_PARTY_NOTICES.md)
