#!/bin/sh
set -e

seconds=${2:-12}
workers=${3:-4}
experiment=${4:-ipc}
case $seconds in
    ''|*[!0-9]*) seconds=0 ;;
esac
case $workers in
    ''|*[!0-9]*) workers=0 ;;
esac
case $experiment in
    ipc|timers|priority|trace-sleep|trace-pulse|trace-priority) ;;
    *) experiment= ;;
esac
if [ "$#" -lt 1 ] || [ "$#" -gt 4 ] || [ -z "$experiment" ] || ! [ "$seconds" -ge 2 ] ||
    ! [ "$seconds" -le 120 ] || ! [ "$workers" -ge 1 ] || ! [ "$workers" -le 32 ]; then
    printf 'Usage: sh benchmark.sh NEW_RESULTS_DIRECTORY [SECONDS=12] [LOAD_WORKERS=4] [ipc|timers|priority|trace-sleep|trace-pulse|trace-priority]\n' >&2
    exit 2
fi

flight=$(cd "$(dirname "$0")/flight" && pwd)
results=$1
mkdir -- "$results"
cd -- "$results"
pids=

start_load() {
    i=0
    while [ "$i" -lt "$workers" ]; do
        (while :; do :; done) &
        pids="$pids $!"
        i=$((i + 1))
    done
}

stop_load() {
    for pid in $pids; do
        kill "$pid" 2>/dev/null || :
        wait "$pid" 2>/dev/null || :
    done
    pids=
}
trap stop_load EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

capture_trace() {
    trace_path=$1
    csv_path=$2
    mode=$3
    shift 3
    sudo -n tracelogger -c -s "$((seconds + 3))" -F1 -F2 -F6 -F7 -S 32M \
        "$@" -f - > "$trace_path" &
    logger=$!
    sleep 1
    status=0
    "$flight/JSBSim-ipc-benchmark" "$mode" "$flight" "$seconds" --trace > "$csv_path" || status=$?
    stop_load
    if ! wait "$logger" || ! [ -s "$trace_path" ]; then
        printf 'Could not capture the QNX kernel trace. Check sudo and the target kernel.\n' >&2
        exit 1
    fi
    return "$status"
}

{
    uname -a
    printf 'Experiment: %s\nSeconds per trial: %s\n' "$experiment" "$seconds"
    case $experiment in
        priority|trace-priority)
            printf 'Guest CPU: 1\nSCHED_FIFO priorities: server 12, load 16, client 20\n'
            printf 'Medium load: 6 ms elapsed-time busy loop per request\n' ;;
        *) printf 'CPU load workers: %s\n' "$workers" ;;
    esac
    pidin syspage=cpuinfo
} > environment.txt

case $experiment in
    ipc) first=udp; second=native ;;
    timers) first=native; second=native-pulse ;;
    priority)
        for trial in 1 2 3; do
            if [ "$trial" -eq 2 ]; then
                set -- priority-inherit priority-fixed
            else
                set -- priority-fixed priority-inherit
            fi
            for mode do
                printf 'Running pair %s, %s\n' "$trial" "$mode"
                "$flight/JSBSim-ipc-benchmark" "$mode" "$flight" "$seconds" > "loaded-$trial-$mode.csv"
            done
        done
        exit
        ;;
    trace-priority)
        for mode in priority-fixed priority-inherit; do
            capture_trace "$mode.kev" "$mode.csv" "$mode" -w
        done
        exit
        ;;
    trace-sleep|trace-pulse)
        mode=native
        if [ "$experiment" = trace-pulse ]; then mode=native-pulse; fi
        start_load
        capture_trace schedule.kev flight.csv "$mode"
        exit
        ;;
esac

for load in idle loaded; do
    if [ "$load" = loaded ]; then start_load; fi
    for trial in 1 2 3; do
        if [ "$trial" -eq 2 ]; then set -- "$second" "$first"; else set -- "$first" "$second"; fi
        for mode do
            name="$load-$trial-$mode"
            printf 'Running %s\n' "$name"
            "$flight/JSBSim-ipc-benchmark" "$mode" "$flight" "$seconds" > "$name.csv"
        done
    done
done
