#!/bin/sh
set -eu

cd "$(dirname "$0")"
bundle=$PWD
mkdir results

check_scenario() {
    name=$1
    expected=$2
    shift 2
    status=0
    sh run.sh "$@" --headless --results "results/$name" || status=$?
    if [ "$status" -ne "$expected" ]; then
        printf 'FAIL %s had exit %s, expected %s. See results/%s/console.log.\n' \
            "$name" "$status" "$expected" "$name" >&2
        return 1
    fi
    test -s "results/$name/provenance.txt"
    test -s "results/$name/measurements.csv"
    test -s "results/$name/verdict.txt"
    printf 'OK %s matched the expected exit %s.\n' "$name" "$expected"
}

mkdir results/upstream
(
    cd results/upstream
    "$bundle/flight/JSBSim" --root="$bundle/flight" --script=scripts/c1723.xml \
        --outputpath="$PWD" --nohighlight > console.log 2>&1
    if ! awk -F, 'END {exit !(NR == 2002 && $1 + 0 == 200)}' JSBout172B.csv; then
        printf 'FAIL upstream C172 flight did not produce the expected CSV. See results/upstream/.\n' >&2
        exit 1
    fi
)
printf 'OK upstream C172 flight produced 2,001 samples through 200 s.\n'

check_scenario runway 0 --scenario flight/scripts/runway.xml
test -s results/runway/runway.csv
check_scenario baseline 0 --scenario flight/scripts/climb-baseline.xml \
    --requirements flight/requirements/climb.xml
check_scenario reduced-throttle 3 --scenario flight/scripts/climb.xml \
    --requirements flight/requirements/climb.xml

printf '<runscript>\n' > results/malformed.xml
status=0
sh run.sh --scenario results/malformed.xml --headless --results results/rejected-xml || status=$?
if [ "$status" -ne 2 ]; then
    printf 'FAIL malformed XML had exit %s, expected 2.\n' "$status" >&2
    exit 1
fi
printf 'OK malformed XML was rejected.\n'

flight/JSBSim-controller flight results/controller > results/endpoint.txt 2> results/service.log &
server=$!
cleanup() {
    if [ -n "$server" ]; then
        kill "$server" 2>/dev/null || :
        wait "$server" 2>/dev/null || :
    fi
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
for attempt in 1 2 3 4 5; do
    if [ -s results/endpoint.txt ]; then break; fi
    sleep 1
done
if ! read -r endpoint channel < results/endpoint.txt; then
    printf 'FAIL the controller service did not start. See results/service.log.\n' >&2
    exit 1
fi
flight/JSBSim-controller-client "$endpoint" "$channel" 1440 > results/client.log 2>&1
if wait "$server"; then
    server=
else
    server=
    printf 'FAIL the controller service did not close cleanly. See results/service.log.\n' >&2
    exit 1
fi
test "$(cat results/controller/closed-step.txt)" = 1440
cat results/client.log
flight/JSBSim-check-scenario --requirements controller flight/requirements/controller.xml \
    results/controller > results/controller/verdict.txt
cat results/controller/verdict.txt
printf 'PASS all headless flight and controller checks.\n'
