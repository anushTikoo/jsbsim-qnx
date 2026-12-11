#pragma once

#include "FGFDMExec.h"
#include "initialization/FGInitialCondition.h"
#include "controller-protocol.h"

namespace flight {

inline bool load_c172(JSBSim::FGFDMExec& sim, const SGPath& root, const char* initial_conditions) {
    sim.SetDebugLevel(0);
    sim.SetRootDir(root);
    sim.SetAircraftPath(SGPath("aircraft"));
    sim.SetEnginePath(SGPath("engine"));
    sim.SetSystemsPath(SGPath("systems"));
    sim.SetOutputPath(root);
    sim.Setdt(step_seconds);
    return sim.LoadModel("c172x") && sim.GetIC()->Load(root / initial_conditions);
}

}
