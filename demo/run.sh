#!/bin/sh
set -e

launch_dir=$PWD
cd "$(dirname "$0")"
bundle=$PWD
runtime=${GODOT_QNX:-/system/bin/godot-template-release-qnxscreen}

show_flight() {
    if [ ! -x "$runtime" ]; then
        printf 'No QNX Screen Godot runtime at %s. Install godot-templates or set GODOT_QNX.\n' "$runtime" >&2
        exit 1
    fi
    launch=$1
    shift
    set -- "$runtime" --display-driver qnx --rendering-method gl_compatibility \
        --rendering-driver opengl3_es --audio-driver Dummy --path "$bundle/viewer" "$@"
    if [ "$launch" = exec ]; then exec "$@"; fi
    "$@"
}

cd flight
if [ "$#" -eq 0 ] || [ "$1" = --menu ]; then
    if [ "$#" -gt 0 ]; then shift; fi
    show_flight exec "$@" res://launcher.tscn -- --bundle "$bundle"
fi

if [ "${1:-}" = --scenario ]; then
    usage='Usage: sh run.sh --scenario FILE [--headless] [--require-climb | --requirements FILE] [--results DIRECTORY]'
    if [ "$#" -lt 2 ]; then
        printf '%s\n' "$usage" >&2
        exit 2
    fi
    case $2 in
        /*) scenario=$2 ;;
        *) scenario=$launch_dir/$2 ;;
    esac
    shift 2
    headless=false
    require_climb=
    requirements=
    results=
    while [ "$#" -gt 0 ]; do
        case $1 in
            --headless) headless=true ;;
            --require-climb) require_climb=$1 ;;
            --requirements|--results)
                if [ "$#" -lt 2 ] || [ -z "$2" ]; then
                    printf '%s\n' "$usage" >&2
                    exit 2
                fi
                case $2 in
                    /*) path=$2 ;;
                    *) path=$launch_dir/$2 ;;
                esac
                if [ "$1" = --requirements ]; then requirements=$path; else results=$path; fi
                shift ;;
            *) printf '%s\n' "$usage" >&2; exit 2 ;;
        esac
        shift
    done
    if [ -n "$requirements" ] && [ -n "$require_climb" ]; then
        printf '%s\n' "$usage" >&2
        exit 2
    fi
    mkdir -p "$bundle/runs"
    if [ -z "$results" ]; then
        results=$(mktemp -d "$bundle/runs/flight.XXXXXX")
    else
        mkdir "$results"
    fi
    printf 'Results and console log: %s\n' "$results"
    printf 'Scenario: %s\n' "$scenario" > "$results/console.log"
    if ! ./JSBSim-check-scenario "$scenario" >> "$results/console.log" 2>&1; then
        cat "$results/console.log" >&2
        exit 2
    fi
    cp "$scenario" "$results/scenario.xml"
    if [ -n "$requirements" ]; then
        if ! cp "$requirements" "$results/requirements.xml" 2>> "$results/console.log" ||
           ! ./JSBSim-check-scenario --requirements flight "$results/requirements.xml" >> "$results/console.log" 2>&1; then
            cat "$results/console.log" >&2
            exit 2
        fi
    fi
    {
        printf 'JSBSim upstream revision: '
        cat jsbsim-revision.txt
        printf 'Measurement file: measurements.csv\n'
        uname -a
        sha256sum ./JSBSim ./measurements.xml "$results/scenario.xml"
        if [ -n "$requirements" ]; then sha256sum "$results/requirements.xml"; fi
        find aircraft engine systems -type f -exec sha256sum {} +
    } > "$results/provenance.txt"
    set -- "--root=$PWD" "--script=$results/scenario.xml" "--outputpath=$results" \
        "--logdirectivefile=$PWD/measurements.xml" --nohighlight
    status=0
    if [ "$headless" = true ]; then
        ./JSBSim "$@" >> "$results/console.log" 2>&1 || status=$?
    else
        show_flight wait --log-file "$results/viewer.log" -- --flight-dir "$PWD" scenario \
            "$@" "--logdirectivefile=$PWD/telemetry.xml" --realtime \
            >> "$results/console.log" 2>&1 || status=$?
    fi
    case $status in
        0)
            set -- "$results/scenario.xml" "$results/measurements.csv"
            if [ -n "$requirements" ]; then
                set -- --requirements flight "$results/requirements.xml" "$@"
            elif [ -n "$require_climb" ]; then
                set -- "$@" "$require_climb"
            fi
            ./JSBSim-check-scenario "$@" > "$results/verdict.txt" 2>> "$results/console.log" ||
                status=$? ;;
        4) printf 'Incomplete — The viewer closed before the flight finished. Run it again and let it finish to get a verdict.\n' > "$results/verdict.txt" ;;
        *) printf 'Error — JSBSim could not complete the scenario (exit %s). Open Console for the engine diagnostic.\n' "$status" > "$results/verdict.txt"
           status=1 ;;
    esac
    if [ ! -s "$results/verdict.txt" ]; then
        printf 'Error — The measurements could not be evaluated. Open Console for the diagnostic.\n' > "$results/verdict.txt"
        status=1
    fi
    tee -a "$results/console.log" < "$results/verdict.txt"
    exit "$status"
fi

mode=scripted
if [ "${1:-}" = --manual ]; then
    mode=manual
    shift
elif [ "${1:-}" = --takeoff ]; then
    shift
fi
show_flight exec "$@" -- --flight-dir "$PWD" "$mode"
