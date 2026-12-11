#pragma once

#include <cstdint>

namespace flight {

inline constexpr uint16_t protocol_version = 1;
inline constexpr int steps_per_second = 120;
inline constexpr double step_seconds = 1.0 / steps_per_second;
inline constexpr uint64_t timeout_ns = 3000000000;

enum class Operation : uint16_t { open = 1, step = 2, close = 3 };

struct Request {
    uint16_t version = protocol_version;
    Operation operation = Operation::step;
    uint32_t sequence = 0;
    double throttle = 0;
    double aileron = 0;
    double elevator = 0;
    double rudder = 0;
};

struct State {
    uint32_t sequence;
    uint16_t version;
    uint16_t reserved;
    double time;
    double airspeed;
    double altitude;
    double latitude;
    double longitude;
    double roll;
    double pitch;
    double heading;
};

static_assert(sizeof(Request) == 40 && sizeof(State) == 72);

}
