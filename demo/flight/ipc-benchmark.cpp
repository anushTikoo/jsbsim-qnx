#include <array>
#include <atomic>
#include <cerrno>
#include <chrono>
#include <cinttypes>
#include <csignal>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <thread>
#include <vector>

#include <netinet/in.h>
#include <pthread.h>
#include <sys/neutrino.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <sys/trace.h>
#include <sys/wait.h>
#include <unistd.h>

#include "controller-session.h"

namespace {

using Nanoseconds = std::chrono::nanoseconds;
using flight::Request;
using flight::State;
using flight::timeout_ns;

struct MonotonicClock {
    using rep = Nanoseconds::rep;
    using period = Nanoseconds::period;
    using duration = Nanoseconds;
    using time_point = std::chrono::time_point<MonotonicClock>;
    static constexpr bool is_steady = true;

    static time_point now() {
        timespec time{};
        if (clock_gettime(CLOCK_MONOTONIC, &time) < 0) {
            std::perror("Read monotonic clock");
            std::exit(1);
        }
        return time_point(std::chrono::seconds(time.tv_sec) + Nanoseconds(time.tv_nsec));
    }
};

constexpr int dispatch_event = 700;
constexpr int reply_event = 701;
constexpr int server_priority = 12;
constexpr int load_priority = 16;
constexpr int client_priority = 20;
constexpr int load_event = 703;
constexpr uintptr_t cpu_mask = 1u << 1;

struct Sample {
    State state;
    int64_t dispatch_ns;
    int64_t round_trip_ns;
    int64_t completion_ns;
};

class Transport {
public:
    explicit Transport(bool native) : native_(native) {}

    ~Transport() {
        if (channel_ >= 0) ChannelDestroy(channel_);
        if (connection_ >= 0) ConnectDetach(connection_);
        for (const auto fd : sockets_) {
            if (fd >= 0) close(fd);
        }
    }

    bool open(unsigned channel_flags) {
        if (native_) {
            channel_ = ChannelCreate(channel_flags);
            return channel_ >= 0;
        }
        std::array<sockaddr_in, 2> addresses{};
        const timeval timeout{3, 0};
        for (size_t i = 0; i < sockets_.size(); ++i) {
            auto& address = addresses[i];
            address.sin_family = AF_INET;
            address.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
            socklen_t size = sizeof(address);
            const int fd = sockets_[i] = socket(AF_INET, SOCK_DGRAM, 0);
            if (fd < 0 || bind(fd, reinterpret_cast<sockaddr*>(&address), size) < 0 ||
                getsockname(fd, reinterpret_cast<sockaddr*>(&address), &size) < 0 ||
                setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, sizeof(timeout)) < 0) {
                return false;
            }
        }
        return connect(sockets_[0], reinterpret_cast<const sockaddr*>(&addresses[1]),
                       sizeof(sockaddr_in)) == 0 &&
               connect(sockets_[1], reinterpret_cast<const sockaddr*>(&addresses[0]),
                       sizeof(sockaddr_in)) == 0;
    }

    bool start_client(pid_t server) {
        if (native_) {
            const int channel = channel_;
            channel_ = -1;
            connection_ = ConnectAttach(0, server, channel, _NTO_SIDE_CHANNEL, 0);
            return connection_ >= 0;
        }
        close(sockets_[0]);
        sockets_[0] = -1;
        return true;
    }

    void start_server() {
        if (!native_) {
            close(sockets_[1]);
            sockets_[1] = -1;
        }
    }

    bool exchange(const Request& command, State& state) const {
        if (native_) {
            return arm_timeout(_NTO_TIMEOUT_SEND | _NTO_TIMEOUT_REPLY) &&
                   MsgSend(connection_, &command, sizeof(command), &state, sizeof(state)) == 0;
        }
        return send(sockets_[1], &command, sizeof(command), 0) == sizeof(command) &&
               read_datagram(sockets_[1], state);
    }

    bool receive(pid_t client, Request& command, int& id) const {
        if (!native_) {
            return read_datagram(sockets_[0], command);
        }
        for (;;) {
            _msg_info info{};
            if (!arm_timeout(_NTO_TIMEOUT_RECEIVE)) return false;
            id = MsgReceive(channel_, &command, sizeof(command), &info);
            if (id < 0) return false;
            if (id == 0) continue;
            if (info.pid == client && info.srcmsglen == sizeof(command) &&
                info.dstmsglen == sizeof(State)) {
                return true;
            }
            MsgError(id, EINVAL);
        }
    }

    bool reply(int id, const State& state) const {
        if (native_) {
            return MsgReply(id, 0, &state, sizeof(state)) == 0;
        }
        return send(sockets_[0], &state, sizeof(state), 0) == sizeof(state);
    }

private:
    static bool arm_timeout(int flags) {
        return TimerTimeout(CLOCK_MONOTONIC, flags, nullptr, &timeout_ns, nullptr) >= 0;
    }

    template <typename Packet>
    static bool read_datagram(int fd, Packet& packet) {
        std::array<unsigned char, sizeof(Packet) + 1> bytes;
        const auto count = recv(fd, bytes.data(), bytes.size(), 0);
        if (count != sizeof(packet)) {
            if (count >= 0) errno = EMSGSIZE;
            return false;
        }
        std::memcpy(&packet, bytes.data(), sizeof(packet));
        return true;
    }

    bool native_;
    int channel_ = -1;
    int connection_ = -1;
    std::array<int, 2> sockets_{-1, -1};
};

class PulseTimer {
public:
    ~PulseTimer() {
        if (created_) timer_delete(timer_);
        if (connection_ >= 0) ConnectDetach(connection_);
        if (channel_ >= 0) ChannelDestroy(channel_);
    }

    bool open() {
        channel_ = ChannelCreate(_NTO_CHF_PRIVATE | _NTO_CHF_FIXED_PRIORITY);
        if (channel_ < 0) return false;
        connection_ = ConnectAttach(0, 0, channel_, _NTO_SIDE_CHANNEL, 0);
        if (connection_ < 0) return false;
        sigevent event{};
        SIGEV_PULSE_INIT(&event, connection_, SIGEV_PULSE_PRIO_INHERIT, code, 0);
        created_ = timer_create(CLOCK_MONOTONIC, &event, &timer_) == 0;
        return created_;
    }

    bool wait_until(MonotonicClock::time_point release) const {
        if (MonotonicClock::now() >= release) return true;

        const auto since_epoch = release.time_since_epoch();
        const auto seconds = std::chrono::duration_cast<std::chrono::seconds>(since_epoch);
        itimerspec expiration{};
        expiration.it_value.tv_sec = seconds.count();
        expiration.it_value.tv_nsec = (since_epoch - seconds).count();
        if (timer_settime(timer_, TIMER_ABSTIME, &expiration, nullptr) < 0) return false;

        _pulse pulse{};
        if (TimerTimeout(CLOCK_MONOTONIC, _NTO_TIMEOUT_RECEIVE,
                         nullptr, &timeout_ns, nullptr) < 0 ||
            MsgReceivePulse(channel_, &pulse, sizeof(pulse), nullptr) < 0) {
            return false;
        }
        if (pulse.code != code) {
            errno = EPROTO;
            return false;
        }
        return true;
    }

private:
    static constexpr int code = _PULSE_CODE_MINAVAIL;
    int channel_ = -1;
    int connection_ = -1;
    timer_t timer_{};
    bool created_ = false;
};

bool set_priority(int priority) {
    sched_param params{};
    params.sched_priority = priority;
    return ThreadCtl(_NTO_TCTL_RUNMASK, reinterpret_cast<void*>(cpu_mask)) == 0 &&
           SchedSet(0, 0, SCHED_FIFO, &params) >= 0;
}

class PriorityLoad {
public:
    ~PriorityLoad() {
        if (connection_ >= 0) ConnectDetach(connection_);
        if (channel_ >= 0) ChannelDestroy(channel_);
        if (started_) pthread_join(thread_, nullptr);
    }

    bool open(bool trace) {
        trace_ = trace;
        channel_ = ChannelCreate(_NTO_CHF_FIXED_PRIORITY);
        return channel_ >= 0;
    }

    bool start(pid_t server) {
        const int channel = channel_;
        if (server != getpid()) {
            channel_ = -1;
            connection_ = ConnectAttach(0, server, channel, _NTO_SIDE_CHANNEL, _NTO_COF_CLOEXEC);
            return connection_ >= 0;
        }
        const int error = pthread_create(&thread_, nullptr, run, this);
        if (error != 0) errno = error;
        return started_ = error == 0;
    }

    bool release(uint32_t step) const {
        return MsgSendPulse(connection_, load_priority, _PULSE_CODE_MINAVAIL, step) == 0;
    }

    bool wait_for_setup() const {
        const auto deadline = MonotonicClock::now() + std::chrono::seconds(1);
        while (setup_.load() == 0 && MonotonicClock::now() < deadline)
            std::this_thread::sleep_for(std::chrono::milliseconds(1));
        return setup_.load() == 1;
    }

private:
    static void* run(void* context) {
        auto& self = *static_cast<PriorityLoad*>(context);
        if (!set_priority(load_priority)) {
            std::perror("Configure medium-priority load");
            self.setup_ = -1;
            return nullptr;
        }
        self.setup_ = 1;
        _pulse pulse{};
        while (MsgReceivePulse(self.channel_, &pulse, sizeof(pulse), nullptr) == 0) {
            if (pulse.code != _PULSE_CODE_MINAVAIL) continue;
            if (self.trace_) trace_logi(load_event, pulse.value.sival_int, getpid());
            const auto end = MonotonicClock::now() + std::chrono::milliseconds(6);
            while (MonotonicClock::now() < end) {}
        }
        return nullptr;
    }

    std::atomic<int> setup_{0};
    int channel_ = -1;
    int connection_ = -1;
    pthread_t thread_{};
    bool started_ = false;
    bool trace_ = false;
};

bool serve(Transport& transport, flight::Session& session, pid_t client, uint32_t steps) {
    for (uint32_t i = 0; i < steps; ++i) {
        Request command{};
        int id = 0;
        if (!transport.receive(client, command, id)) {
            std::perror("Receive command");
            return false;
        }
        State state{};
        const int error = session.advance(command, state);
        if (error != 0) {
            std::fprintf(stderr, "Flight step %" PRIu32 ": %s\n", i, std::strerror(error));
            return false;
        }
        if (!transport.reply(id, state)) {
            std::perror("Reply with flight state");
            return false;
        }
    }
    return true;
}

bool mark_step(int event, uint32_t step, pid_t client) {
    if (trace_logi(event, step, client) == 0) return true;
    std::perror("Record flight step in the kernel trace");
    return false;
}

bool measure(Transport& transport, uint32_t steps, bool pulse, bool trace,
             const PriorityLoad* load) {
    PulseTimer timer;
    if (pulse && !timer.open()) {
        std::perror("Create QNX pulse timer");
        return false;
    }

    std::vector<Sample> samples(steps);
    const pid_t client = getpid();
    const auto start = MonotonicClock::now() + (load ? std::chrono::milliseconds(200) : Nanoseconds(0));
    for (uint32_t i = 0; i < steps; ++i) {
        const auto release = start + Nanoseconds(i * INT64_C(1000000000) / flight::steps_per_second);
        const Request command{flight::protocol_version, flight::Operation::step,
                              i + 1, i < steps / 2 ? 0.7 : 0.5};
        if (pulse) {
            if (!timer.wait_until(release)) {
                std::perror("Wait for QNX timer pulse");
                return false;
            }
        } else {
            std::this_thread::sleep_until(release);
        }
        if (trace && !mark_step(dispatch_event, i, client)) return false;
        if (load && !load->release(i)) {
            std::perror("Release medium-priority load");
            return false;
        }
        const auto sent = MonotonicClock::now();
        State state{};
        if (!transport.exchange(command, state)) {
            std::perror("Exchange flight command");
            return false;
        }
        const auto received = MonotonicClock::now();
        if (trace && !mark_step(reply_event, i, client)) return false;
        if (state.sequence != i + 1 || state.version != flight::protocol_version) {
            std::fprintf(stderr, "Unexpected flight state at step %" PRIu32 "\n", i);
            return false;
        }
        samples[i] = {state, (sent - release).count(), (received - sent).count(),
                      (received - release).count()};
    }

    std::puts("step,time_s,airspeed_kt,altitude_ft,latitude_deg,longitude_deg,roll_deg,"
              "pitch_deg,heading_deg,dispatch_ns,round_trip_ns,completion_ns");
    for (const auto& sample : samples) {
        const auto& s = sample.state;
        std::printf("%" PRIu32 ",%.17g,%.17g,%.17g,%.17g,%.17g,%.17g,%.17g,%.17g,"
                    "%" PRId64 ",%" PRId64 ",%" PRId64 "\n",
                    s.sequence - 1, s.time, s.airspeed, s.altitude, s.latitude, s.longitude,
                    s.roll, s.pitch, s.heading, sample.dispatch_ns, sample.round_trip_ns,
                    sample.completion_ns);
    }
    return std::fflush(stdout) == 0;
}

}

int main(int argc, char* argv[]) {
    const bool udp = argc > 1 && std::strcmp(argv[1], "udp") == 0;
    const bool native = argc > 1 && std::strcmp(argv[1], "native") == 0;
    const bool pulse = argc > 1 && std::strcmp(argv[1], "native-pulse") == 0;
    const bool fixed = argc > 1 && std::strcmp(argv[1], "priority-fixed") == 0;
    const bool inherit = argc > 1 && std::strcmp(argv[1], "priority-inherit") == 0;
    const bool priority = fixed || inherit;
    const bool trace = argc == 5 && std::strcmp(argv[4], "--trace") == 0;
    char* end = nullptr;
    const long seconds = argc >= 4 ? std::strtol(argv[3], &end, 10) : 0;
    if ((argc != 4 && !trace) || !(udp || native || pulse || priority) ||
        !end || end == argv[3] || *end != '\0' || seconds < 2 || seconds > 120) {
        std::fputs("Usage: JSBSim-ipc-benchmark udp|native|native-pulse|priority-fixed|priority-inherit "
                   "FLIGHT_DIRECTORY SECONDS (2–120) [--trace]\n", stderr);
        return 1;
    }
    const auto steps = static_cast<uint32_t>(seconds * flight::steps_per_second);
    setenv("JSBSIM_DEBUG", "0", 1);
    JSBSim::FGFDMExec sim;
    const auto root = SGPath::fromLocal8Bit(argv[2]).realpath();
    if (!flight::initialize_controller(sim, root)) {
        std::fputs("Could not initialize the benchmark C172\n", stderr);
        return 1;
    }

    flight::Session session(sim);
    Transport transport(!udp);
    if (!transport.open(fixed ? _NTO_CHF_FIXED_PRIORITY : 0)) {
        std::perror("Open benchmark transport");
        return 1;
    }
    PriorityLoad load;
    if (priority && (!set_priority(server_priority) || !load.open(trace))) {
        std::perror("Configure single-CPU priority experiment");
        return 1;
    }
    const pid_t server = getpid();
    const pid_t client = fork();
    if (client < 0) {
        std::perror("Start benchmark client");
        return 1;
    }
    if (client == 0) {
        if (priority && (!set_priority(client_priority) || !load.start(server))) {
            std::perror("Configure high-priority controller");
            return 1;
        }
        if (!transport.start_client(server)) {
            std::perror("Connect benchmark client");
            return 1;
        }
        return measure(transport, steps, pulse, trace, priority ? &load : nullptr) ? 0 : 1;
    }

    transport.start_server();
    const bool load_ready = !priority || (load.start(server) && load.wait_for_setup());
    if (!load_ready) std::fputs("Medium-priority load could not start\n", stderr);
    const bool completed = load_ready && serve(transport, session, client, steps);
    if (!completed) kill(client, SIGTERM);
    int status = 0;
    pid_t result;
    do {
        result = waitpid(client, &status, 0);
    } while (result < 0 && errno == EINTR);
    return completed && result == client && WIFEXITED(status) && WEXITSTATUS(status) == 0 ? 0 : 1;
}
