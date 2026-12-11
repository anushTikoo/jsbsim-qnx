#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <fstream>
#include <iomanip>

#include <sys/neutrino.h>
#include <sys/stat.h>
#include <unistd.h>

#include "controller-session.h"

namespace {

using namespace flight;
constexpr uint64_t idle_timeout_ns = 30000000000;

static_assert(sizeof(Request) >= sizeof(_pulse));

bool record(std::ofstream& log, const State& state) {
    log << state.sequence << ',' << state.time << ',' << state.airspeed << ','
        << state.altitude << ',' << state.latitude << ',' << state.longitude << ','
        << state.roll << ',' << state.pitch << ',' << state.heading << '\n' << std::flush;
    return static_cast<bool>(log);
}

int serve(int channel, Session& session, std::ofstream& log) {
    int owner_connection = -1;
    pid_t owner_pid = -1;
    State state = session.state();
    if (!record(log, state)) return 1;
    std::printf("%d %d\n", getpid(), channel);
    if (std::fflush(stdout) != 0) return 1;

    for (;;) {
        Request request{};
        _msg_info info{};
        if (TimerTimeout(CLOCK_MONOTONIC, _NTO_TIMEOUT_RECEIVE, nullptr,
                         &idle_timeout_ns, nullptr) < 0) {
            std::perror("Arm controller idle timeout");
            return 1;
        }
        const int id = MsgReceive(channel, &request, sizeof(request), &info);
        if (id < 0) {
            std::perror("Receive controller request");
            return 1;
        }
        if (id == 0) {
            _pulse pulse{};
            std::memcpy(&pulse, &request, sizeof(pulse));
            if (pulse.code == _PULSE_CODE_DISCONNECT) {
                const int connection = pulse.scoid;
                ConnectDetach(connection);
                if (connection == owner_connection) {
                    std::fprintf(stderr, "Controller disconnected after step %u\n", state.sequence);
                    return 1;
                }
            }
            continue;
        }

        if (info.srcmsglen != sizeof(Request) || info.dstmsglen != sizeof(State)) {
            MsgError(id, EMSGSIZE);
            continue;
        }
        if (request.version != protocol_version) {
            MsgError(id, EPROTO);
            continue;
        }
        if (owner_connection < 0) {
            _client_info peer{};
            if (ConnectClientInfo(info.scoid, &peer, 0) < 0 || peer.cred.euid != geteuid()) {
                MsgError(id, EACCES);
                continue;
            }
            if (request.operation != Operation::open || request.sequence != 0) {
                MsgError(id, EPROTO);
                continue;
            }
            if (MsgReply(id, 0, &state, sizeof(state)) == 0) {
                owner_connection = info.scoid;
                owner_pid = info.pid;
            }
            continue;
        }
        if (owner_connection != info.scoid || owner_pid != info.pid) {
            MsgError(id, EBUSY);
            continue;
        }
        if (request.operation == Operation::close && request.sequence == state.sequence) {
            if (MsgReply(id, 0, &state, sizeof(state)) == 0) return 0;
            std::perror("Reply to controller close");
            return 1;
        }
        const int error = session.advance(request, state);
        if (error != 0) {
            MsgError(id, error);
            if (error == EIO) {
                std::fprintf(stderr, "JSBSim stopped after step %u\n", state.sequence);
                return 1;
            }
            continue;
        }
        if (!record(log, state)) {
            MsgError(id, EIO);
            std::fprintf(stderr, "Could not save flight state at step %u\n", state.sequence);
            return 1;
        }
        if (MsgReply(id, 0, &state, sizeof(state)) < 0) {
            std::perror("Reply with flight state");
            return 1;
        }
    }
}

}

int main(int argc, char* argv[]) {
    if (argc != 3) {
        std::fputs("Usage: JSBSim-controller FLIGHT_DIRECTORY NEW_RESULTS_DIRECTORY\n", stderr);
        return 2;
    }
    if (mkdir(argv[2], 0700) != 0) {
        std::perror("Create controller results directory");
        return 1;
    }
    std::ofstream log(std::string(argv[2]) + "/controller.csv");
    log << std::setprecision(17)
        << "step,time_s,airspeed_kt,altitude_ft,latitude_deg,longitude_deg,roll_deg,pitch_deg,heading_deg\n";
    if (!log) {
        std::fputs("Could not open controller.csv\n", stderr);
        return 1;
    }
    setenv("JSBSIM_DEBUG", "0", 1);
    JSBSim::FGFDMExec sim;
    if (!initialize_controller(sim, SGPath::fromLocal8Bit(argv[1]).realpath())) {
        std::fputs("Could not initialize the controller C172\n", stderr);
        return 1;
    }
    Session session(sim);
    const int channel = ChannelCreate(_NTO_CHF_DISCONNECT);
    if (channel < 0) {
        std::perror("Create controller channel");
        return 1;
    }
    const int status = serve(channel, session, log);
    ChannelDestroy(channel);
    if (status != 0) return status;
    log.close();
    if (!log) {
        std::fputs("Could not close controller.csv\n", stderr);
        return 1;
    }
    std::ofstream marker(std::string(argv[2]) + "/closed-step.txt");
    marker << session.state().sequence << '\n';
    marker.close();
    if (!marker) {
        std::fputs("Could not record the controller session's final step\n", stderr);
        return 1;
    }
    return 0;
}
