# Connect a controller process on QNX

`JSBSim-controller` owns one JSBSim C172 instance. It initializes the
same fixed-seed climb used by the IPC benchmark. A separate local QNX
process chooses the controls and advances the engine. The service sends
the new state synchronously. A call advances one 1/120 s simulation step
regardless of how fast the controller sends commands.

## Run your own controller

Use the [sample client](../demo/flight/controller-client.cpp) as a starting
point. It adjusts throttle toward 80 kt and uses roll and pitch feedback
to steady the climb. A team can replace that control law and keep the
message exchange, or implement its own `MsgSend` loop with the
[protocol header](../demo/flight/controller-protocol.h). The sample
depends on the QNX C library and the header.

1. Start with a [deployed demo bundle](../README.md#quickstart). From the
   source repository on your build host, build the controller as its own
   QNX executable. To verify a change, try editing the copy to set
   `target_airspeed` to 81 kt before compiling it.

   ```sh
   mkdir -p build/controller-example
   cp demo/flight/controller-client.cpp build/controller-example/my-controller.cpp
   source "${QNX_SDP:-$HOME/qnx800}/qnxsdp-env.sh"
   q++ -Vgcc_ntox86_64 -std=gnu++17 -O2 -Wall -Wextra \
     -I demo/flight build/controller-example/my-controller.cpp \
     -o build/controller-example/my-controller
   ```

2. Set `qnx_demo_dir` to the **QNX demo directory** printed by quickstart.
   Copy the new binary there and open two guest shells in the bundle directory.
   If you use a forwarded port, pass it with `scp -P` and `ssh -p`.

   ```sh
   scp build/controller-example/my-controller "$QNX_SSH:$qnx_demo_dir/"
   ssh -t "$QNX_SSH" "cd '$qnx_demo_dir' && sh"
   ```

3. Start the step service in that guest shell. Choose a fresh results
   directory for each test. The service prints its PID and channel ID
   and then waits up to 30 seconds for a client.

   ```sh
   flight/JSBSim-controller flight controller-run
   ```

4. In a second guest shell, change to the same bundle directory. Substitute
   the two numbers from the service and run the controller. Then check
   the recorded airspeed against the bundled requirements.

   ```sh
   ./my-controller SERVER_PID CHANNEL_ID 1440
   flight/JSBSim-check-scenario --requirements controller \
     flight/requirements/controller.xml controller-run
   ```

   Each successful request advances JSBSim by one step. The example runs
   1,440 steps over 12 simulated seconds. On close, the service saves
   `controller.csv` and `closed-step.txt`. Use the checker's exit code in
   a test runner, and keep the CSV and verdict with the controller build.
   [Output from a separately rebuilt client](qnx-validation.md#separately-built-controller)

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
sample from 7 through 12 simulated seconds stays between 76 and 84 kt.
The checker reports the measured values and returns an exit code for CI.
[Requirements format](flight-demo.md#set-your-own-flight-requirements)

The service uses a regular QNX account with the public-channel ability
enabled. The QNX 8.0 Quick Start image used for testing grants it to the
standard user. Launch the service locally, pass its endpoint to the
intended process, and allocate a fresh result directory for each run.
This example exposes a C172 climb and a single local controller. The
Godot viewer continues to receive live scripted and manual flight data
over the FlightGear UDP stream. [QNX channels](https://www.qnx.com/developers/docs/8.0/com.qnx.doc.neutrino.lib_ref/topic/c/channelcreate.html) · [QNX MsgSend](https://www.qnx.com/developers/docs/8.0/com.qnx.doc.neutrino.lib_ref/topic/m/msgsend.html)
