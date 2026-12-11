# JSBSim on QNX 8.0

This port builds the standalone JSBSim executable and static flight dynamics
library for QNX 8.0 x86_64. Run Cessna 172 scenarios on QNX to compare how the
aircraft model responds to changes in controls and initial conditions. The
demo bundle supports headless and live flight tests on QNX, with saved
measurements and an example pass/fail requirement.

```mermaid
flowchart LR
    Host["Fedora · QNX SDP build"] -->|x86_64 bundle| Runner
    subgraph Guest["QNX 8.0 guest"]
        Runner["JSBSim scenario runner"] -->|FlightGear telemetry| Viewer["Godot flight display"]
        Runner --> CSV["Measurements and verdict"]
    end
```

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

## Open the flight launcher on QNX

The Godot viewer and JSBSim both run inside the QNX guest. The viewer launches
the QNX JSBSim executable and uses its existing FlightGear FDM v24 output over
loopback UDP. The aircraft position, attitude, propeller speed, and six
instrument readouts update from the live stream. The airfield and aircraft art
were made for this demo.

Start the QNX Quick Start image from a Fedora terminal and leave it running.
Adjust the SDK path to your installation.

```sh
source "$HOME/qnx800/qnxsdp-env.sh"
cd "$HOME/qnx800/images/qemu/qemu"
mkqnximage --run
```

From the repository directory in a second Fedora terminal, check the guest and
the Godot Screen template. Use the IP shown on your QNX desktop if it has changed.

```sh
QNX_SSH=qnxuser@192.168.122.146
ssh -o BatchMode=yes "$QNX_SSH" uname -a
ssh "$QNX_SSH" /system/bin/godot-template-release-qnxscreen --version
```

If the template is missing, install it on the guest with
`sudo apk add godot-templates`. [QNX Godot setup](https://qnx.github.io/codelabs/godot-codelab/index.html)

Build JSBSim as described above, then package and transfer the demo. The
packaging step uses the QNX SDP to build the demo helpers against the same
`libJSBSim.a` as the port. It uses the sourced SDK or looks for
`qnxsdp-env.sh` under `QNX_SDP` (default `$HOME/qnx800`). The guest's
Godot Screen template loads the bundled Godot project directly.

```sh
bash demo/build.sh
qnx_demo_dir=$(ssh "$QNX_SSH" 'mktemp -d "$HOME/jsbsim-demo.XXXXXX"')
scp build/jsbsim-qnx-demo.tar.gz "$QNX_SSH:$qnx_demo_dir/"
ssh "$QNX_SSH" "cd '$qnx_demo_dir' && tar -xzf jsbsim-qnx-demo.tar.gz"
ssh -t "$QNX_SSH" "cd '$qnx_demo_dir' && sh run.sh" | tee build/qnx-viewer.log
```

On the QNX desktop, select **Runway 20 takeoff and landing** and click
**Run live**. The short demo starts parked, releases the brakes, takes off,
climbs, lands straight ahead on the same runway, and rolls to a stop.
The QNX run reached about 79 ft AGL, touched down at 39.2 seconds, and
stopped at 48.4 seconds. The script ends at 55 simulated seconds.

- **Run for logs** runs the selected XML without the 3D scene.
- **Import XML…** selects a JSBSim run script on the guest. Browse folders or
  enter the full path and press Enter. If the file is on the Fedora host,
  copy it to the guest first, for example with `scp scenario.xml "$QNX_SSH:~/"`.
- **Start manual flight** opens the C172 cockpit with keyboard controls and
  its own starting conditions.
- **Console** shows JSBSim messages, scenario events and errors.
- **Measurements CSV** shows sampled numerical data such as airspeed,
  altitude and attitude. The full output files are in the directory shown
  below the preview.
- **Climb check · baseline** and **Climb check · reduced throttle** apply
  the same flight requirement in either run mode. The verdict appears in
  **Run results** and is saved in the result directory.

During a live flight, use **V** to cycle cameras. In the close chase view,
hold the left mouse button and drag to orbit the aircraft. Scroll to zoom.
**Esc** closes the flight window and returns to the launcher.

The same takeoff-and-landing scenario also works in an automated test
without the launcher. From the unpacked bundle, run
`sh run.sh --scenario flight/scripts/runway.xml --headless`.
The case records gear contact, position and speed in `runway.csv`.

### Upstream takeoff reference

Run `sh run.sh --takeoff` to launch the original takeoff reference.
The C172 starts on the runway at roughly 200° true and
begins its ground roll about three seconds in. Airspeed rises and JSBSim calls
for rotation at about 51 kt. The plane then lifts off and the height readout
climbs. Click the viewer window and press **V** to cycle through the chase,
runway and cockpit cameras. At the end of the 65-second scripted run the
viewer displays **Flight complete** and holds the final sample. Press **Esc**
to close it or rerun the last SSH command to start again.

The demo's original C172 meshes, panel, and fictional airfield were modeled using
Skyhawk cockpit and exterior photos, a general-aviation airfield, and FAA marking
diagrams as visual references. The bundled panorama and surface textures are
generated by `demo/tools/make_sky.py` and `demo/tools/make_surface_textures.py`.
Both generators use NumPy and Pillow. The demo loads the resulting assets directly.
[Skyhawk photos](https://cirrusaviation.com/fleet/cessna-172-skyhawk/) ·
[Airfield reference](https://www.newgardenflyingfield.com/about-n57) ·
[Airport marking diagrams](https://www.faa.gov/air_traffic/publications/aim_html/chap2_section_3.html)

The terminal log includes `First sample`, `Reached 50 ft AGL`, and
`JSBSim exited with code 0`. JSBSim writes `flight/JSBout172B.csv` in the
unpacked guest directory. The viewer listens on `127.0.0.1:5550` inside the
guest, so it needs no QEMU port forward. The stock runtime can report a global
script cache warning when loading a source project. The live readouts and
completion log confirm that the project ran.

This demo uses upstream `scripts/c1723.xml` with an alternate initial heading
to align the aircraft with the illustrated runway. The terrain is flat and
the aircraft follows the scripted controls throughout the run.

On QNX 8.0.0 x86_64 in QEMU with the Godot 4.4.2 QNX Screen template, the
viewer completed the scripted run at 1920×1080 and displayed a final height of
418.1 ft AGL. JSBSim's CSV recorded 418.108 ft AGL at 65.0 simulated seconds.

### Run your own scenario

From the unpacked bundle on QNX, run the same JSBSim scenario with or without
the live flight visualization.

```sh
sh run.sh --scenario flight/scripts/climb.xml --headless
sh run.sh --scenario flight/scripts/climb.xml
```

Both commands print a new results directory under `runs/`. Read
`console.log` for JSBSim events and errors, and `measurements.csv` for
throttle, calibrated airspeed, height above ground, climb rate and attitude at
10 samples per simulated second. The C172 model also writes its full
`JSBout172B.csv`. The headless command can run from SSH without Godot. The live
command runs at real-time pace and opens the viewer on the QNX desktop. Press
**Esc** to close the viewer after the flight. The live run also saves the
viewer's telemetry and exit messages in `viewer.log`.

### Run a flight requirement in CI or on the QNX desktop

The two scripts trim to the same initial climb. At 8 simulated seconds,
the baseline retains the throttle setting and the variant reduces it to 75%.
Both must still be climbing at 16 simulated seconds. On the guest:

```sh
sh run.sh --scenario flight/scripts/climb-baseline.xml --headless --require-climb
sh run.sh --scenario flight/scripts/climb.xml --headless --require-climb
```

On the tested QNX guest the baseline passed at **+553.8 ft/min**, and the
reduced-throttle case failed at **−518.7 ft/min**. Remove `--headless` for a
live 3D run, then close the viewer after the flight to return its verdict.
The exit status is 0 for pass or a complete unchecked run, 1 for a runtime
error, 2 for invalid arguments or XML, 3 for a failed requirement, and 4
for an incomplete run. Closing a live flight while the engine is running
stops it and reports an incomplete run.

The results hold the executed `scenario.xml`, `measurements.csv`,
`verdict.txt`, console log, and a provenance file recording the upstream
revision, target and SHA-256 sums of the engine, scenario, measurement
directive and bundled model data. If a custom scenario uses files outside
the bundle, archive those separately. The example assertion requires
coverage from 0 to 16 s at the CSV's output cadence and a finite climb
rate measurement at 16 s.

A scenario is a standard JSBSim XML run script. **Import XML…** checks the
file extension, reads the full XML, and checks the required `<runscript>`,
`<run>`, and `<use>` fields before adding it. If JSBSim encounters an error
when it loads the aircraft or starts the run, the launcher shows the Console
with the engine's diagnostic.

Edit the `<run>` duration, the `<use>` initial condition, and the `<event>`
time or state thresholds and control commands. The bundled `climb-start.xml` is under
`flight/aircraft/c172x/`. Relative script paths passed to the launcher start
from the calling directory. The viewer depicts a C172 and the local airfield,
so use that aircraft and start near the bundled runway for the live view.
[JSBSim run script and command-line documentation](https://jsbsim-team.github.io/jsbsim-reference-manual/quickstart/running-the-program/)

### Set your own flight requirements

Select or import a scenario in the launcher, then choose **Requirements XML…**
and open `flight/requirements/climb.xml` from the demo directory. Your checks
apply to that scenario in **Run live** and **Run for logs**. **Clear** restores
the scenario's default behavior.

The same requirements can be used in a headless run on QNX:

```sh
sh run.sh --scenario flight/scripts/climb-baseline.xml --headless \
  --requirements flight/requirements/climb.xml
```

Keep the requirements in their own XML file. For example:

```xml
<requirements>
  <check metric="climb_ft_s" at="16" op="gt" value="0"/>
  <check metric="airspeed_kt" from="10" through="16" op="ge" value="70"/>
</requirements>
```

Use a CSV column name for `metric` and its units for `value`. The comparisons
are `gt` (greater than), `ge` (at least), `lt` (less than), and `le` (at most).
`at` checks one recorded sample. `from` and `through` check **every recorded
sample** in an inclusive time window. Times are simulation seconds and must
match recorded samples within one microsecond. The bundled climb scripts
record at 10 Hz.

The run passes when all checks pass and fails when complete data violates a
check. Missing samples or an interrupted flight yield Incomplete. The Console
and `verdict.txt` give each measured value, or the worst measured value for a
window, alongside its threshold. The results directory also saves the exact
requirements XML and its SHA-256 hash. Exit codes are 0 for pass, 3 for fail,
4 for incomplete, and 2 for invalid input.

### Full HD on QEMU

For a 1920×1080 QNX Screen window, set
`video-mode = 1920 x 1080 @ 60` in the `begin display 1` section of the guest's
active Screen configuration. On the standard VirGL image this is
`/usr/share/screen/graphics-virtio-virgl.conf`. Keep a backup of the configuration
and restart the guest with the matching QEMU display device settings. With
`virtio-vga-gl`, use `-device virtio-vga-gl,xres=1920,yres=1080`. Use the
same `xres` and `yres` values if your existing command uses
`virtio-gpu-gl-pci`. The standard `sh run.sh` and `sh run.sh --manual` commands
work at either resolution. [QNX QEMU display setup](https://www.qnx.com/developers/docs/qnxeverywhere/com.qnx.doc.target_images/topic/qsti_qemu/additional_specs.html)

The launcher and flight HUD draw text directly at the QNX window resolution.
Use the 1920×1080 Screen mode for a full-HD interface.
The viewer starts rendering at the window's native resolution with a
1280×720 minimum target for the 3D scene. After the first few frames, if the
average drops below 30 FPS over four seconds, the 3D scene switches to
1280×720 in a 16:9 window. Other aspect ratios preserve the same minimum
width and height. The window and on-screen HUD keep their display resolution. A
QNX Screen mode of at least 1280×720 is needed to display the full detail
of the 720p render. Press **F** to switch between 720p and automatic mode.
Automatic mode tries native rendering again before measuring FPS.

## Fly the C172 yourself

Close any scripted viewer window, then start the manual mode using the same
unpacked guest directory. Manual flight opens in the pilot's seat at the runway
threshold with the engine running, throttle at idle, and the parking brake set.

```sh
ssh -t "$QNX_SSH" "cd '$qnx_demo_dir' && sh run.sh --manual"
```

Click the Godot window to give it keyboard focus. Press **H** to show or hide
the full control guide.

| Keys | Control |
| --- | --- |
| **W / S** | Hold to increase or decrease throttle. The setting stays where you leave it. |
| **↓ / ↑** | Pull back to raise the nose or push forward to lower it. |
| **← / →** | Roll with the ailerons to tilt the wings and bank left or right. |
| **A / D** | Move the rudder to swing the nose left or right in flight. Steer the nosewheel on the ground. |
| **B** | Toggle the parking brake. |
| **Space** | Apply the wheel brakes while held. |
| **R** | Return to the runway with idle throttle and the parking brake set. |
| **V / Esc** | Cycle cockpit, chase and runway views, or exit. |
| **F** | Switch between 720p and automatic 3D resolution. |

Release the parking brake, hold **W** until the throttle reads 100%, and use
short rudder inputs to stay on the runway. Around 55 kt, hold **↓** briefly to
raise the nose. In the climb, try a short **←** input and then level the wings.
The pilot input strip shows the sent commands. The cockpit's airspeed, attitude,
altitude, true heading, vertical speed and RPM instruments read live JSBSim
telemetry. The attitude dial shows pitch and bank in degrees. The windshield
view moves with the aircraft, and chase and runway views show its height above
ground. The cockpit geometry and instrument graphics are part of the bundled
Godot project.

The external ailerons, flaps, elevator, and rudder follow JSBSim's reported
control-surface positions. On contact, the visual wheels follow JSBSim's
weight-on-wheels telemetry and align with the runway. A severe touchdown, an
airframe strike, or contact with a solid tree collision volume triggers a
chase-camera fire and smoke effect. After the effect, the viewer starts a fresh
JSBSim process at the runway threshold and restores the previous camera.
Tree contacts and crash effects are part of the Godot demo. JSBSim continues
to calculate the aircraft's normal flight and ground motion.

Manual mode sends bounded control values over UDP port 5551 on guest loopback.
The pilot runner applies them to the C172 flight controls at a fixed
120 Hz simulation step and uses the same FlightGear output as the scripted
flight. The runner applies a throttle-linked roll trim to counter the model's
propeller torque at takeoff power. Nosewheel steering comes directly from the
pilot while all autopilot modes remain disengaged. Manual telemetry is also
recorded in `flight/JSB-manual.csv`.

## License

The source entry includes the porting patches, build tools and demo source.
Build the target bundle locally from the pinned JSBSim checkout and the QNX
SDK. [License](LICENSE) · [Third-party notices](THIRD_PARTY_NOTICES.md)
