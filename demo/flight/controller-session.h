#pragma once

#include <cerrno>
#include <cmath>
#include <limits>

#include "c172.h"

namespace flight {

inline bool initialize_controller(JSBSim::FGFDMExec& sim, const SGPath& root) {
    if (!load_c172(sim, root, "aircraft/c172x/climb-start.xml")) return false;
    sim.DisableOutput();
    sim.SetPropertyValue("simulation/randomseed", 2498);
    return sim.RunIC();
}

class Session {
public:
    explicit Session(JSBSim::FGFDMExec& sim) : sim_(sim) {}

    State state() const {
        return {
            sequence_, protocol_version, 0, sim_.GetSimTime(),
            sim_.GetPropertyValue("velocities/vc-kts"),
            sim_.GetPropertyValue("position/h-sl-ft"),
            sim_.GetPropertyValue("position/lat-geod-deg"),
            sim_.GetPropertyValue("position/long-gc-deg"),
            sim_.GetPropertyValue("attitude/phi-deg"),
            sim_.GetPropertyValue("attitude/theta-deg"),
            sim_.GetPropertyValue("attitude/psi-deg"),
        };
    }

    int advance(const Request& request, State& reply) {
        if (request.version != protocol_version || request.operation != Operation::step)
            return EPROTO;
        if (sequence_ == std::numeric_limits<uint32_t>::max() ||
            request.sequence != sequence_ + 1) return EILSEQ;
        if (!std::isfinite(request.throttle) || request.throttle < 0 || request.throttle > 1 ||
            !axis_valid(request.aileron) || !axis_valid(request.elevator) ||
            !axis_valid(request.rudder)) return EINVAL;

        sim_.SetPropertyValue("fcs/throttle-cmd-norm", request.throttle);
        sim_.SetPropertyValue("fcs/aileron-cmd-norm", request.aileron);
        sim_.SetPropertyValue("fcs/elevator-cmd-norm", request.elevator);
        sim_.SetPropertyValue("fcs/rudder-cmd-norm", request.rudder);
        if (!sim_.Run()) return EIO;
        ++sequence_;
        reply = state();
        return 0;
    }

private:
    static bool axis_valid(double value) {
        return std::isfinite(value) && std::abs(value) <= 1;
    }

    JSBSim::FGFDMExec& sim_;
    uint32_t sequence_ = 0;
};

}
