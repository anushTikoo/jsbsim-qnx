#!/usr/bin/env bash
set -euo pipefail

usage() {
    cat <<'USAGE'
Usage: ./quickstart.sh --ssh USER@HOST [--ssh-port PORT] [MODE]
       ./quickstart.sh --build

Modes:
  --doctor              Check host tools, SDK, guest and optional Godot runtime
  --verify              Run headless flights and the sample controller
  --manual              Open the manual flight directly
  --benchmark [MODE]    Run priority (default), ipc, timers, all, or trace-priority
  --build               Build and package locally without connecting to QNX
  --help                Show this help

The default opens the QNX desktop launcher. Set QNX_SDP to the SDK location
if it is not already sourced or installed under ~/qnx800.
USAGE
}

die() {
    printf '%s\n' "$*" >&2
    exit 1
}

mode=
benchmark=priority
target=${QNX_SSH:-}
port=
while (( $# )); do
    case $1 in
        --help|-h) usage; exit 0 ;;
        --ssh|--ssh-port)
            [[ -n ${2:-} && $2 != -* ]] || die "$1 needs a value."
            if [[ $1 == --ssh ]]; then target=$2; else port=$2; fi
            shift
            ;;
        --doctor|--verify|--manual|--build|--benchmark)
            [[ -z $mode ]] || die 'Choose one mode. Run ./quickstart.sh --help for options.'
            mode=${1#--}
            if [[ $mode == benchmark && -n ${2:-} && $2 != -* ]]; then
                benchmark=$2
                shift
            fi
            ;;
        *) die "Unknown argument: $1. Run ./quickstart.sh --help for options." ;;
    esac
    shift
done
mode=${mode:-launcher}

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
cache="$repo/build/quickstart"
revision=66f7fafc07fe13e7ede9db20873030fed2881713
patches=("$repo/patches/0001-support-qnx-sockets.patch"
         "$repo/patches/0002-use-posix-strerror-on-qnx.patch")

require_commands() {
    local name
    for name; do
        command -v "$name" >/dev/null || die "Missing host command: $name"
    done
}

load_sdk() {
    local sdk=${QNX_SDP:-"$HOME/qnx800"}
    if [[ -z ${QNX_HOST:-} || -z ${QNX_TARGET:-} ]]; then
        [[ -r $sdk/qnxsdp-env.sh ]] || die 'Install QNX SDP 8.0 and source qnxsdp-env.sh, or set QNX_SDP to its directory.'
        source "$sdk/qnxsdp-env.sh" >&2
    fi
    [[ -x $QNX_HOST/usr/bin/qcc && -x $QNX_HOST/usr/bin/q++ && -d $QNX_TARGET ]] ||
        die 'The QNX compiler or target sysroot is missing. Check the QNX SDP environment.'
    "$QNX_HOST/usr/bin/qcc" --version
}

build_bundle() (
    flock 9
    local key source_dir build_dir stage
    key=$({ printf '%s\n' "$revision" "$QNX_HOST" "$QNX_TARGET"; sha256sum "${patches[@]}"; } | sha256sum)
    key=${key%% *}
    source_dir="$cache/$key/source"
    build_dir="$cache/$key/qnx"
    if [[ ! -d $source_dir ]]; then
        mkdir -p "$cache/$key"
        stage=$(mktemp -d "$cache/$key/source.XXXXXX")
        trap 'rm -rf -- "$stage"' EXIT
        git -c advice.detachedHead=false clone --depth 1 --branch v1.3.3 \
            https://github.com/JSBSim-Team/jsbsim.git "$stage"
        [[ $(git -C "$stage" rev-parse HEAD) == "$revision" ]] || die 'Upstream tag does not match the pinned JSBSim revision.'
        git -C "$stage" apply "${patches[@]}"
        mv -T -- "$stage" "$source_dir"
        trap - EXIT
    fi
    cmake -S "$source_dir" -B "$build_dir" -G Ninja \
        --toolchain "$repo/cmake/qnx-x86_64.cmake" \
        -DCMAKE_BUILD_TYPE=Release -DBUILD_PYTHON_MODULE=OFF -DBUILD_DOCS=OFF
    cmake --build "$build_dir" --target JSBSim
    JSBSIM_SOURCE_DIR="$source_dir" JSBSIM_DEMO_ARCHIVE="$run_dir/jsbsim-qnx-demo.tar.gz" \
        bash "$repo/demo/build.sh" "$build_dir/src/JSBSim"
) 9>"$cache/.build.lock"

case $benchmark in
    priority|ipc|timers|all|trace-priority) ;;
    *) die "Unknown benchmark: $benchmark" ;;
esac

require_commands git cmake ninja tar sha256sum flock
if [[ $mode == benchmark && $benchmark != trace-priority ]]; then require_commands python3; fi
load_sdk

if [[ $mode != build ]]; then
    require_commands ssh
    [[ -n $target && $target != -* && $target != *[[:space:]]* ]] ||
        die 'Use --ssh USER@HOST, or set QNX_SSH. See ./quickstart.sh --help.'
    ssh_args=(-o BatchMode=yes -o ConnectTimeout=10)
    if [[ -n $port ]]; then
        [[ $port =~ ^[0-9]{1,5}$ ]] && (( 10#$port >= 1 && 10#$port <= 65535 )) ||
            die 'Use a valid --ssh-port from 1 to 65535.'
        ssh_args+=(-p "$port")
    fi
fi

remote() {
    ssh "${ssh_args[@]}" "$target" "$@"
}

if [[ $mode != build ]]; then
    guest_info=$(remote 'uname -s && uname -r && uname -p && command -v tar') ||
        die 'Cannot check the guest. Start QNX and verify SSH access from this host.'
    mapfile -t guest < <(printf '%s\n' "$guest_info")
    [[ ${guest[0]:-} == QNX && ${guest[1]:-} == 8.0.* && ${guest[2]:-} == x86_64 ]] ||
        die "Expected QNX 8.0 on x86_64, got: $guest_info"
    printf 'Guest: %s %s %s\n' "${guest[@]:0:3}"
fi

if [[ $mode == doctor || $mode == launcher || $mode == manual ]]; then
    if ! remote '/system/bin/godot-template-release-qnxscreen --version'; then
        printf 'For the desktop demo, run sudo apk add godot-templates on the QNX guest.\n' >&2
        [[ $mode == doctor ]] || exit 1
    fi
    if [[ $mode == doctor ]]; then exit 0; fi
fi

mkdir -p "$cache"
run_dir=$(mktemp -d "$cache/run.XXXXXX")
build_bundle
if [[ $mode == build ]]; then exit 0; fi

guest_dir=$(remote 'mktemp -d "$HOME/jsbsim-demo.XXXXXX"')
[[ $guest_dir == /* && $guest_dir != *$'\n'* ]] || die "Unexpected guest directory: $guest_dir"
guest_cd="cd '${guest_dir//\'/\'\\\'\'}'"
printf 'QNX demo directory: %s\n' "$guest_dir"
printf '%s\n' "$guest_dir" > "$run_dir/guest-directory.txt"
remote "$guest_cd && tar -xzf -" < "$run_dir/jsbsim-qnx-demo.tar.gz"

if [[ $mode == launcher || $mode == manual ]]; then
    launch_flag=--menu
    if [[ $mode == manual ]]; then launch_flag=--manual; fi
    ssh "${ssh_args[@]}" -t "$target" "$guest_cd && sh run.sh $launch_flag" |
        tee "$run_dir/console.log"
    exit
fi

run_benchmarks() {
    local experiment seconds
    remote "$guest_cd && mkdir results" || return
    for experiment; do
        case $experiment in
            trace-priority) seconds=3 ;;
            *) seconds=6 ;;
        esac
        remote "$guest_cd && sh benchmark.sh results/$experiment $seconds 4 $experiment" || return
    done
}

status=0
if [[ $mode == verify ]]; then
    remote "$guest_cd && sh verify.sh" | tee "$run_dir/console.log" || status=$?
else
    experiments=("$benchmark")
    if [[ $benchmark == all ]]; then experiments=(priority ipc timers); fi
    run_benchmarks "${experiments[@]}" | tee "$run_dir/console.log" || status=$?
fi

if ! remote "$guest_cd && tar -czf - results" | tar -xzf - -C "$run_dir"; then
    die "Could not copy guest results. Guest directory: $guest_dir. Local log: $run_dir/console.log"
fi
printf 'Results on this host: %s\n' "$run_dir/results"
if (( status )); then exit "$status"; fi

if [[ $mode == benchmark ]]; then
    for experiment in "${experiments[@]}"; do
        [[ $experiment != trace-priority ]] || continue
        printf '\n%s benchmark\n' "$experiment"
        python3 "$repo/demo/tools/summarize_ipc.py" "$run_dir/results/$experiment" |
            tee "$run_dir/results/$experiment/summary.txt"
    done
fi
