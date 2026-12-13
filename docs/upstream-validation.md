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

The same QNX candidate also ran the unchanged C172 CLI scenario
(2,001 samples through 200 simulated seconds) and the upstream orbit
reference case (11 sample times through 10,000 seconds, 115 columns).
The maximum absolute orbit difference was **1.0011718 × 10⁻⁸** against
the **1 × 10⁻⁵** tolerance.
[Recorded suite and scenario results](evidence/upstream-qnx-tests.txt)

## Numerical follow-up

The follow-up used the same QNX target and a Fedora 44 x86_64 build with
GCC 16.2.1. The instrumented tests retained the original assertions.
They logged the decimal and hexadecimal values, the absolute and relative
errors, and the coordinates, height or heading for each sample.
The [measurement log](evidence/upstream-qnx-numerics.txt) records the
largest errors, individual assertion failures and full-suite counts.

### Decimal conversion

The original parser on QNX returned the adjacent double farther from zero
for `1.2` and `±3.14e-2`. The absolute differences were
`2.220446049250313e-16` and `6.938893903907228e-18`, respectively.
A standalone `strtod_l` call reproduced the differences in the C locale.
On this SDK, libc++ implements that call through the plain C `strtod`.
The original Fedora parser matched the literals.

The SDK's default `gcc_ntox86_64` target uses libc++ and could not
compile the floating-point `std::from_chars` overload. The alternate
`gcc_ntox86_64_gpp` target compiled it and matched all three literals on
the guest. The alternate library did not expose the locale declarations
used by the original JSBSim parser, so changing the compiler target
would require additional porting work.
[QNX C++ compiler reference](https://qnx.com/developers/docs/8.0/com.qnx.doc.neutrino.utilities/topic/q/qcc.html)

In a 64-input C-locale prototype, the existing regular expression checked
the whole input before conversion. The prototype trimmed whitespace,
skipped one validated leading plus sign, and used the existing range
handling with C-locale `strtod` when conversion could not consume a
representable number. It preserved syntax rejection, exception messages
for invalid syntax and clear overflow, and signed zero for deep
underflow. It also changed behavior at three kinds of boundary on QNX.
It accepted both signed forms of the largest finite double, which the
original reported as overflow. It returned the largest subnormal for
`2.225073858507201e-308` and the smallest positive subnormal for
`2.4703282292062328e-324`. The original returned one double below
each of those results. The Fedora outputs matched on all 64 inputs.
[C++ conversion rules](https://eel.is/c++draft/charconv.from.chars)

### Geometry and initial conditions

| Check | QNX maximum error | Fedora maximum error | Stock bound |
| --- | ---: | ---: | ---: |
| Spherical Earth contact radius | `3.725290298461914e-9` ft | `0` ft | `2.220446049250313e-14` ft absolute |
| AGL, altitude set before latitude sweep | `2.725914782786276e-8` | `1.697048901405651e-8` | `2e-8` relative |
| ASL, altitude set before geodetic latitude sweep | `2.607703208923340e-8` | `1.862645149230957e-8` | `2e-8` relative |
| Sideslip during heading sweep | `2.340888245557157e-13`° | `1.831999496522992e-13`° | `2.220446049250313e-13`° absolute |

The radius missed by one representable double, or about `1.78e-16`
relative. Both altitude checks exceeded their bounds only at one foot.
At the worst QNX ASL sample, subtracting a sea-level radius of
`20884617.839566346` ft from a position radius of
`20884618.839566372` ft gave `1.0000000260770321` ft.
In a separate probe, resetting the altitude after each latitude change
reduced the observed error. Starting from a fresh state for each heading
reduced the QNX sideslip residual to about `4.07e-15`°. These results
support accumulated rounding across successive state transformations.

### Evaluated test bounds

In a scratch worktree, the radius test reused the existing ARM64
relative assertion for QNX. The two altitude-first checks reused the
existing `4e-8` branches. The heading assertion used
`11 × 100 × DBL_EPSILON` on QNX, the next integer multiplier above the
stock 10. The eight affected decimal assertions allowed an absolute
delta of exactly one adjacent double at their expected literals.
Every other assertion retained its original bound.

| Test configuration | QNX methods passed | Fedora methods passed |
| --- | ---: | ---: |
| Original assertions | 279/286 | 286/286 |
| Instrumented original assertions | 279/286 | 286/286 |
| Experimental bounds | 286/286 | 286/286 |

The experimental runs used the same JSBSim library as the stock tests
on each platform. The published portability branch retains the original
parser and assertions. The decimal precision requirement and the
proposed bounds are separate questions for upstream maintainers.
