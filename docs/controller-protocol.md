# Connect a controller process on QNX

`JSBSim-controller` owns one JSBSim C172 instance. It initializes the
same fixed-seed climb used by the IPC benchmark. A separate local QNX
process chooses the controls and advances the engine. The service sends
the new state synchronously. A call advances one 1/120 s simulation step
regardless of how fast the controller sends commands.

Use the sample as a starting point. It depends on the QNX C library and
the shared protocol header. From the source repository on the build host:

```sh
source /path/to/qnx800/qnxsdp-env.sh
q++ -Vgcc_ntox86_64 -std=gnu++17 -O2 -Wall -Wextra \
  demo/flight/controller-client.cpp -o my-controller
```

Copy `my-controller` to QNX and run it with the PID and channel ID
printed by `flight/JSBSim-controller flight controller-run`. An independent
client can use the [protocol header](../demo/flight/controller-protocol.h)
and implement its own `MsgSend` loop. The [sample client](../demo/flight/controller-client.cpp)
adjusts throttle toward 80 kt and uses roll and pitch feedback to steady
the climb. Its gains are for this simulation example.

## Wire contract

- Version 1 targets local QNX x86_64 processes using the same ABI. The
  40-byte request and 72-byte reply use native byte order and native
  IEEE binary64 values. Use a side-channel connection with `ConnectAttach`
  and set close-on-exec.
- Send `Operation::open` with sequence 0 to claim the session and
  read initial state. A client must have the server's effective UID.
  The first accepted process and connection own the session.
- Send `Operation::step` with sequences 1, 2, and so on. The request's
  throttle is in [0, 1]. Aileron, elevator and rudder are in [−1, 1] and
  feed JSBSim's normalized command properties directly. The values must
  be finite. Signs follow the aircraft model, including positive
  elevator command producing a nose-down moment in this C172.
- The successful reply contains the accepted sequence and protocol
  version, simulation time in seconds, calibrated airspeed in knots,
  MSL altitude in feet, geodetic latitude and geocentric longitude in
  degrees, and roll, pitch and true heading in degrees.
- Send `Operation::close` with the last acknowledged sequence. The
  service replies with the last state and exits successfully. A second
  client gets `EBUSY` while a session is owned. Wrong packet sizes,
  versions, sequences and control values produce QNX message errors and
  leave simulation time unchanged.
- The supplied client sets a three-second send/reply timeout. After a
  timeout or lost reply, abandon the session and use a fresh service
  instance. The command may already have executed. The service records
  completed steps before replying, ends on an owner disconnect or
  30 seconds without an incoming message, and preserves the CSV.

The service writes `closed-step.txt` with the final acknowledged sequence
after a successful protocol close and CSV flush. The requirements checker
uses it to distinguish an interrupted session from a finished session. For a
finished run, the bundled requirement checks that every calibrated airspeed
sample from 7 through 12 simulated seconds stays between 76 and 84 kt. Run it
from the unpacked guest bundle:

```sh
flight/JSBSim-check-scenario --requirements controller \
  flight/requirements/controller.xml controller-run
```

The checker reports the measured values and returns an exit code for CI.
[Requirements format](flight-demo.md#set-your-own-flight-requirements)

The service uses a regular QNX account with the public-channel ability
enabled. The QNX 8.0 Quick Start image used for testing grants it to the
standard user. Launch the service locally, pass its endpoint to the
intended process, and allocate a fresh result directory for each run.
This example exposes a C172 climb and a single local controller. The
Godot viewer continues to receive live scripted and manual flight data
over the FlightGear UDP stream. [QNX channels](https://www.qnx.com/developers/docs/8.0/com.qnx.doc.neutrino.lib_ref/topic/c/channelcreate.html) · [QNX MsgSend](https://www.qnx.com/developers/docs/8.0/com.qnx.doc.neutrino.lib_ref/topic/m/msgsend.html)
