# C172 browser model

The browser model uses the original procedural C172 mesh in
[aircraft.gd](../../../demo/viewer/aircraft.gd). The export utility bakes the
fuselage paint into a texture, converts the registration to mesh lettering and
omits the animated propeller blur disc. The technical fallback uses an original
top view based on the same aircraft.

Regenerate the asset from the repository root with Godot 4.4.1 and gltfpack 1.3.

```sh
mkdir -p build
godot --headless --path demo/viewer --script "$PWD/demo/tools/export-codelab-aircraft.gd" -- "$PWD/build/c172.glb"
gltfpack -i build/c172.glb -o docs/assets/aircraft/c172.glb
```
