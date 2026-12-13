# Validate the proposed upstream QNX changes

The [upstream branch](https://github.com/anushTikoo/jsbsim/tree/qnx-8-portability)
starts at JSBSim commit
[`7a99f438`](https://github.com/JSBSim-Team/jsbsim/commit/7a99f438711842fc86231ab6e3be37e184359b73).
It adds QNX socket headers and library linkage, and selects the POSIX
version of `strerror_r` on QNX. The flight test bench in this repository
uses a separate, pinned v1.3.3 build. Its results are recorded in the
[port validation](qnx-validation.md#core-port-verification).

## Build on Linux

Start with the QNX SDP 8.0.6 environment sourced, an x86_64 QNX 8.0
guest running, and `QNX_SSH` set to the guest SSH address. Work from
the root of a checkout of this repository.

```bash
git clone --branch qnx-8-portability https://github.com/anushTikoo/jsbsim.git jsbsim-candidate
git clone https://github.com/CxxTest/cxxtest.git cxxtest
git -C cxxtest checkout a19f85fdf90f97e16d6e3e7e3d2d68c31cd89e3c

cmake -S jsbsim-candidate -B candidate-build -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$PWD/cmake/qnx-x86_64.cmake" \
  -DCMAKE_BUILD_TYPE=Release -DBUILD_PYTHON_MODULE=OFF \
  -DBUILD_SHARED_LIBS=OFF -DXML_DEV_URANDOM=ON \
  -DCXXTEST_INCLUDE_DIR="$PWD/cxxtest" \
  -DCXXTEST_PYTHON_TESTGEN_EXECUTABLE="$PWD/cxxtest/bin/cxxtestgen"

mapfile -t suites < <(sed -n -E 's/^add_test\(([^ ]+) .*/\1/p' \
  candidate-build/tests/unit_tests/CTestTestfile.cmake)
test "${#suites[@]}" -gt 0
cmake --build candidate-build --target JSBSim "${suites[@]}"
```

The CxxTest generator runs on Linux. The resulting executables run on QNX.
The `XML_DEV_URANDOM` CMake option enables the bundled Expat's existing
entropy backend. The Quick Start guest provides `/dev/urandom`.

## Run the C++ tests on QNX

Deploy the test executables to a fresh guest directory. The commands
below run each executable on QNX and report any failed suite.

```bash
guest_dir=$(ssh "$QNX_SSH" 'mktemp -d "$HOME/jsbsim-tests.XXXXXX"')
scp "${suites[@]/#/candidate-build/tests/unit_tests/}" "$QNX_SSH:$guest_dir/"
ssh "$QNX_SSH" "cd '$guest_dir' && sh -s" <<'QNX'
failed=0
for suite in ./*Test1; do
    if "$suite"; then
        printf 'PASS %s\n' "$suite"
    else
        printf 'FAIL %s\n' "$suite"
        failed=1
    fi
done
exit "$failed"
QNX
```

## Observed results

**17 of 21 suite executables passed** on QNX 8.0.0. CxxTest reported
279 passing methods and 7 failing methods out of 286. The C++ tests were
executed directly on the guest. Python bindings and Python tests were
outside this run.

| Suite | Observed failure |
| --- | --- |
| `FGGroundCallbackTest1` | Spherical-Earth contact radius check exceeded its absolute tolerance. |
| `FGInitialConditionTest1` | Above-ground altitude, sea-level altitude and body-velocity checks exceeded their tolerances. |
| `FGParameterValueTest1` | Two constructors that parse `"1.2"` differed from the test's floating-point literal. |
| `StringUtilitiesTest1` | Parsing scientific-notation inputs such as `"3.14e-2"` differed from the exact-value assertion. |

A small program calling `strtod_l` in the C locale reproduced a
one-representable-value difference from the compiled literals for
`1.2` and `3.14e-2` on this QNX setup. The two values matched on
Fedora. This probe did not link JSBSim. The source of the geometry and
initial-condition tolerance misses is still open.

The same QNX candidate also ran the unchanged C172 CLI scenario
(2,001 samples through 200 simulated seconds) and the upstream orbit
reference case (11 sample times through 10,000 seconds, 115 columns).
The maximum absolute orbit difference was **1.0011718 × 10⁻⁸** against
the **1 × 10⁻⁵** tolerance.
[Recorded suite and scenario results](evidence/upstream-qnx-tests.txt)
