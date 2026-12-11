#include <algorithm>
#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <limits>

#include <sys/neutrino.h>

#include "controller-protocol.h"

namespace {

using namespace flight;

int number(const char* argument, int minimum, int maximum) {
    char* end = nullptr;
    errno = 0;
    const long value = std::strtol(argument, &end, 10);
    return errno == 0 && argument != end && *end == '\0' &&
           value >= minimum && value <= maximum ? static_cast<int>(value) : -1;
}

bool exchange(int connection, const Request& request, State& state) {
    if (TimerTimeout(CLOCK_MONOTONIC, _NTO_TIMEOUT_SEND | _NTO_TIMEOUT_REPLY,
                     nullptr, &timeout_ns, nullptr) < 0 ||
        MsgSend(connection, &request, sizeof(request), &state, sizeof(state)) < 0) {
        std::perror("Exchange flight state");
        return false;
    }
    if (state.version != protocol_version || state.sequence != request.sequence) {
        std::fputs("Unexpected controller reply\n", stderr);
        return false;
    }
    return true;
}

bool fly(int connection, int steps) {
    State state{};
    if (!exchange(connection, {protocol_version, Operation::open}, state)) return false;
    std::printf("Initial airspeed %.2f kt\n", state.airspeed);
    constexpr double target_airspeed = 80;
    constexpr double target_pitch = 6.2;
    double previous_roll = state.roll;
    double previous_pitch = state.pitch;
    for (int step = 1; step <= steps; ++step) {
        const double throttle = std::clamp(0.81 + 0.03 * (target_airspeed - state.airspeed), 0.0, 1.0);
        const double roll_rate = (state.roll - previous_roll) / step_seconds;
        const double pitch_rate = (state.pitch - previous_pitch) / step_seconds;
        const double aileron = std::clamp(-0.13 - 0.035 * state.roll - 0.008 * roll_rate, -0.5, 0.5);
        const double elevator = std::clamp(0.16 + 0.05 * (state.pitch - target_pitch) +
                                           0.012 * pitch_rate, -0.4, 0.4);
        previous_roll = state.roll;
        previous_pitch = state.pitch;
        const Request request{protocol_version, Operation::step, static_cast<uint32_t>(step),
                              throttle, aileron, elevator, 0.048};
        if (!exchange(connection, request, state)) return false;
    }
    if (!exchange(connection, {protocol_version, Operation::close, state.sequence}, state)) return false;
    std::printf("Step %u | %.3f s | %.2f kt | %.2f ft MSL | roll %.2f° | pitch %.2f°\n",
                state.sequence, state.time, state.airspeed, state.altitude, state.roll, state.pitch);
    return true;
}

}

int main(int argc, char* argv[]) {
    constexpr int max_int = std::numeric_limits<int>::max();
    const int server = argc == 4 ? number(argv[1], 1, max_int) : -1;
    const int channel = argc == 4 ? number(argv[2], 0, max_int) : -1;
    const int steps = argc == 4 ? number(argv[3], 1, 120 * steps_per_second) : -1;
    if (server < 0 || channel < 0 || steps < 0) {
        std::fputs("Usage: JSBSim-controller-client SERVER_PID CHANNEL STEPS (1–14400)\n", stderr);
        return 2;
    }
    const int connection = ConnectAttach(0, server, channel, _NTO_SIDE_CHANNEL, _NTO_COF_CLOEXEC);
    if (connection < 0) {
        std::perror("Connect to flight controller service");
        return 1;
    }
    const bool completed = fly(connection, steps);
    ConnectDetach(connection);
    return completed ? 0 : 1;
}
