#include <cerrno>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <limits>

#include <sys/neutrino.h>
#include <sys/wait.h>
#include <unistd.h>

#include "controller-protocol.h"

namespace {

using namespace flight;

void expect(bool condition, const char* description) {
    if (condition) return;
    std::fprintf(stderr, "Failed: %s (errno %d)\n", description, errno);
    std::exit(1);
}

int send_request(int connection, const Request& request, State& state,
                 size_t request_size = sizeof(Request), size_t reply_size = sizeof(State)) {
    expect(TimerTimeout(CLOCK_MONOTONIC, _NTO_TIMEOUT_SEND | _NTO_TIMEOUT_REPLY,
                        nullptr, &timeout_ns, nullptr) == 0, "timer");
    return MsgSend(connection, &request, request_size, &state, reply_size);
}

}

int main(int argc, char** argv) {
    const bool disconnect = argc == 4 && std::strcmp(argv[3], "--disconnect") == 0;
    if (argc != 3 && !disconnect) return 2;
    const int server = std::atoi(argv[1]);
    const int channel = std::atoi(argv[2]);
    const int connection = ConnectAttach(0, server, channel, _NTO_SIDE_CHANNEL, _NTO_COF_CLOEXEC);
    expect(connection >= 0, "connect");
    State state{};
    const Request open{protocol_version, Operation::open};
    const Request first{protocol_version, Operation::step, 1, 0.7, -0.1, 0.2, -0.3};
    expect(send_request(connection, first, state) == -1 && errno == EPROTO, "step before open");
    expect(send_request(connection, open, state, sizeof(Request) - 1) == -1 &&
           errno == EMSGSIZE, "short request");
    expect(send_request(connection, open, state, sizeof(Request), sizeof(State) - 1) == -1 &&
           errno == EMSGSIZE, "short reply buffer");
    expect(send_request(connection, open, state) == 0 && state.sequence == 0 && state.time == 0,
           "open returns initial aircraft state");
    const pid_t rival = fork();
    expect(rival >= 0, "fork rival");
    if (rival == 0) {
        const int other = ConnectAttach(0, server, channel, _NTO_SIDE_CHANNEL, _NTO_COF_CLOEXEC);
        expect(other >= 0, "rival connected");
        expect(send_request(other, open, state) == -1 && errno == EBUSY, "rival denied");
        return 0;
    }
    int status;
    expect(waitpid(rival, &status, 0) == rival && WIFEXITED(status) && WEXITSTATUS(status) == 0,
           "rival exited cleanly");
    auto invalid = first;
    invalid.version += 1;
    expect(send_request(connection, invalid, state) == -1 && errno == EPROTO, "invalid version");
    invalid = first;
    invalid.sequence = 2;
    expect(send_request(connection, invalid, state) == -1 && errno == EILSEQ, "skipped step");
    invalid = first;
    invalid.elevator = std::numeric_limits<double>::quiet_NaN();
    expect(send_request(connection, invalid, state) == -1 && errno == EINVAL, "NaN axis");
    invalid = first;
    invalid.rudder = -1.1;
    expect(send_request(connection, invalid, state) == -1 && errno == EINVAL, "out of range axis");
    expect(send_request(connection, first, state) == 0 && state.sequence == 1 &&
           std::abs(state.time - step_seconds) < 1e-10, "first valid step");
    expect(send_request(connection, first, state) == -1 && errno == EILSEQ, "repeated step");
    if (disconnect) return 0;
    const Request second{protocol_version, Operation::step, 2, 0.5};
    expect(send_request(connection, second, state) == 0 && state.sequence == 2 &&
           std::abs(state.time - 2 * step_seconds) < 1e-10, "second valid step");
    const Request close{protocol_version, Operation::close, 2};
    expect(send_request(connection, close, state) == 0 && state.sequence == 2, "close");
    expect(ConnectDetach(connection) == 0, "detach");
    std::puts("OK controller rejected invalid requests without advancing the flight.");
}
