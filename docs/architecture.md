# Architecture

The QNX port builds the standalone JSBSim executable and static library. The
flight launcher runs the executable on QNX and displays its live telemetry in
Godot. A separate QNX service links the library and lets another process drive
the simulation one step at a time.

```mermaid
flowchart LR
    Host["Linux host · QNX SDP build"] -->|x86_64 bundle| Runner
    subgraph Guest["QNX 8.0 guest"]
        Runner["JSBSim scenario runner"] -->|FlightGear telemetry| Viewer["Godot flight display"]
        Runner --> CSV["Measurements and verdict"]
        Client["Independent controller"] <-->|QNX messages| Service["JSBSim step service"]
        Service --> Log["Controller state CSV"]
    end
```

## Scripted and manual flight

JSBSim runs the aircraft model. In a live run it sends FlightGear FDM v24
telemetry over guest loopback UDP port 5550. Godot uses that stream to update
the aircraft and instruments. In manual mode, the viewer sends controls to
the pilot helper over guest loopback UDP port 5551. The pilot helper advances
JSBSim at 120 Hz. The launcher and its headless counterpart use the same
scenario checker to evaluate measurements against optional requirements.

## External controller

A local controller sends a request with `MsgSend`. The simulation service
validates the controls, advances a single 1/120 s step, and replies with the
new state. It also records the state to CSV for regression checks. The
controller and service run as separate processes. [Controller protocol](controller-protocol.md)

The benchmark shares the C172 initialization and step code with the service.
It measures the message exchange and simulation step with per-step service
logging excluded. [QNX latency benchmarks](qnx-latency.md)
