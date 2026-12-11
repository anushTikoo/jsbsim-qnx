#include <array>
#include <cerrno>
#include <chrono>
#include <cstdint>
#include <cstdio>
#include <iostream>
#include <thread>

#include <fcntl.h>
#include <netinet/in.h>
#include <sys/socket.h>
#include <unistd.h>

#include "c172.h"
#include "models/FGGroundReactions.h"

namespace {
using Clock = std::chrono::steady_clock;
using namespace std::chrono_literals;

constexpr int control_port = 5551;
constexpr auto step = std::chrono::duration_cast<Clock::duration>(
    std::chrono::duration<double>(flight::step_seconds));

struct Controls {
    double throttle = 0;
    double elevator = 0;
    double aileron = 0;
    double rudder = 0;
    double brakes = 1;
};

int listen_for_controls() {
    const int fd = socket(AF_INET, SOCK_DGRAM, 0);
    if (fd < 0) {
        return -1;
    }

    sockaddr_in address{};
    address.sin_family = AF_INET;
    address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
    address.sin_port = htons(control_port);
    if (fcntl(fd, F_SETFL, O_NONBLOCK) < 0 ||
        bind(fd, reinterpret_cast<const sockaddr*>(&address), sizeof(address)) < 0) {
        const int error = errno;
        close(fd);
        errno = error;
        return -1;
    }
    return fd;
}

bool receive_controls(int fd, Controls& controls) {
    std::array<std::uint8_t, 7> packet{};
    bool updated = false;

    for (int i = 0; i < 32; ++i) {
        const auto size = recv(fd, packet.data(), packet.size(), 0);
        if (size < 0) {
            break;
        }
        if (size != 6 || packet[0] != 1 || packet[1] > 100 || packet[2] > 200 ||
            packet[3] > 200 || packet[4] > 200 || packet[5] > 1) {
            continue;
        }

        controls = {
            packet[1] / 100.0,
            (packet[2] - 100) / 100.0,
            (packet[3] - 100) / 100.0,
            (packet[4] - 100) / 100.0,
            static_cast<double>(packet[5]),
        };
        updated = true;
    }

    return updated;
}

void apply_controls(JSBSim::FGFDMExec& sim, const Controls& controls) {
    sim.SetPropertyValue("fcs/throttle-cmd-norm", controls.throttle);
    sim.SetPropertyValue("fcs/elevator-cmd-norm", controls.elevator);
    sim.SetPropertyValue("fcs/aileron-cmd-norm", controls.aileron);
    sim.SetPropertyValue("fcs/roll-trim-cmd-norm", -0.36 * controls.throttle);
    sim.SetPropertyValue("fcs/rudder-cmd-norm", -controls.rudder);
    const double speed = sim.GetPropertyValue("velocities/vc-kts");
    sim.GetGroundReactions()->SetDsCmd(controls.rudder / (1.0 + speed * 0.02));
    sim.SetPropertyValue("fcs/left-brake-cmd-norm", controls.brakes);
    sim.SetPropertyValue("fcs/right-brake-cmd-norm", controls.brakes);
    sim.SetPropertyValue("fcs/center-brake-cmd-norm", controls.brakes);
}

bool run_flight(const SGPath& root, int control_socket, pid_t parent) {
    JSBSim::FGFDMExec sim;
    if (!flight::load_c172(sim, root, "pilot-start.xml") ||
        !sim.SetOutputFileName(0, "JSB-manual.csv") ||
        !sim.SetOutputDirectives(root / "telemetry.xml")) {
        std::cerr << "Could not load the manual C172 flight\n";
        return false;
    }

    sim.GetPropertyManager()->Untie("fcs/steer-cmd-norm");

    Controls controls;
    apply_controls(sim, controls);
    if (!sim.RunIC()) {
        std::cerr << "Could not initialize the manual C172 flight\n";
        return false;
    }

    std::cout << "Manual C172 ready on 127.0.0.1:" << control_port << std::endl;
    auto deadline = Clock::now();
    auto last_input = deadline;
    while (getppid() == parent) {
        const auto now = Clock::now();
        if (receive_controls(control_socket, controls)) {
            last_input = now;
        } else if (now - last_input > 500ms) {
            controls = Controls{};
        }
        apply_controls(sim, controls);
        if (!sim.Run()) {
            std::cout << "Manual flight ended\n";
            break;
        }

        deadline += step;
        if (deadline + 100ms < now) {
            deadline = now + step;
        }
        std::this_thread::sleep_until(deadline);
    }
    return true;
}
}

int main(int argc, char* argv[]) {
    if (argc != 2) {
        std::cerr << "Usage: JSBSim-pilot /absolute/path/to/flight\n";
        return 1;
    }

    const pid_t parent = getppid();
    const int fd = listen_for_controls();
    if (fd < 0) {
        std::perror("Manual flight control socket");
        return 1;
    }
    const bool completed = run_flight(SGPath::fromLocal8Bit(argv[1]), fd, parent);
    close(fd);
    return completed ? 0 : 1;
}
