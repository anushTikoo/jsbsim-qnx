#!/usr/bin/env bash
set -euo pipefail

repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
upstream=${JSBSIM_SOURCE_DIR:-"$repo/jsbsim-upstream"}
engine=${1:-"$repo/build/qnx/src/JSBSim"}
library="$(dirname -- "$engine")/libJSBSim.a"
archive=${JSBSIM_DEMO_ARCHIVE:-"$repo/build/jsbsim-qnx-demo.tar.gz"}

if [[ ! -x "$engine" ]]; then
    printf 'Build the QNX JSBSim executable first. Expected %s\n' "$engine" >&2
    exit 1
fi
if [[ ! -f "$library" ]]; then
    printf 'Build the static JSBSim library. Expected %s\n' "$library" >&2
    exit 1
fi
if [[ ! -f "$upstream/scripts/c1723.xml" ]]; then
    printf 'Check out the pinned JSBSim sources in %s.\n' "$upstream" >&2
    exit 1
fi
if [[ -z ${QNX_HOST:-} || -z ${QNX_TARGET:-} ]]; then
    sdp=${QNX_SDP:-"$HOME/qnx800"}
    if [[ ! -r "$sdp/qnxsdp-env.sh" ]]; then
        printf 'Source the QNX SDP environment or set QNX_SDP.\n' >&2
        exit 1
    fi
    source "$sdp/qnxsdp-env.sh" >&2
fi

mkdir -p "$repo/build"
stage=$(mktemp -d "$repo/build/demo.XXXXXX")
trap 'rm -rf -- "$stage"' EXIT
mkdir -p "$stage/bundle/flight/"{aircraft,engine,scripts,systems} "$stage/bundle/viewer"

cp "$engine" "$stage/bundle/flight/JSBSim"
compile_helper() {
    local target=$1
    shift
    "$QNX_HOST/usr/bin/q++" -Vgcc_ntox86_64 -std=gnu++17 -O2 -Wall -Wextra \
        -isystem "$upstream/src" "$repo/demo/flight/$target.cpp" "$@" \
        -o "$stage/bundle/flight/JSBSim-$target"
}
for helper in check-scenario pilot ipc-benchmark controller; do
    compile_helper "$helper" "$library" -lsocket -lm
done
compile_helper controller-client
compile_helper controller-protocol-test
git -C "$upstream" rev-parse HEAD > "$stage/bundle/flight/jsbsim-revision.txt"
cp -R "$upstream/aircraft/c172x" "$stage/bundle/flight/aircraft/"
cp "$upstream/engine/"{eng_io320,prop_75in2f}.xml "$stage/bundle/flight/engine/"
cp "$upstream/systems/"{Autopilot,GNCUtilities}.xml "$stage/bundle/flight/systems/"
cp "$upstream/scripts/c1723.xml" "$stage/bundle/flight/scripts/"
cp "$repo/demo/flight/scripts/"{climb,climb-baseline,runway}.xml "$stage/bundle/flight/scripts/"
cp -R "$repo/demo/flight/requirements" "$stage/bundle/flight/"
cp "$repo/demo/flight/"{climb-start,runway-start}.xml "$stage/bundle/flight/aircraft/c172x/"
cp "$upstream/COPYING" "$stage/bundle/flight/"
cp "$upstream/src/simgear/xml/COPYING" "$stage/bundle/flight/Expat-COPYING"
cp "$upstream/src/GeographicLib/LICENSE.txt" "$stage/bundle/flight/GeographicLib-LICENSE"
cp "$repo/"{LICENSE,THIRD_PARTY_NOTICES.md} "$stage/bundle/"
cp "$repo/demo/flight/"{measurements,pilot-start,runway-start,telemetry}.xml "$stage/bundle/flight/"
cp "$repo/demo/viewer/project.godot" "$repo/demo/viewer/"*.gd "$repo/demo/viewer/"*.tscn \
    "$repo/demo/viewer/"*.gdshader "$repo/demo/viewer/sky.png" "$stage/bundle/viewer/"
mkdir "$stage/bundle/viewer/textures"
cp "$repo/demo/viewer/textures/"*.jpg "$repo/demo/viewer/textures/"*.png "$stage/bundle/viewer/textures/"
cp "$repo/demo/"{run,benchmark,verify}.sh "$stage/bundle/"
cp "$repo/demo/flight/verify-runway.awk" "$stage/bundle/flight/"
chmod +x "$stage/bundle/run.sh"

tar --mtime=@0 -C "$stage/bundle" -czf "$stage/demo.tar.gz" .
mv -f -- "$stage/demo.tar.gz" "$archive"
printf '%s\n' "$archive"
