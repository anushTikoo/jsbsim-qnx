# Licenses and upstream components

The original port and demo files in this repository are licensed under
LGPL-2.1-only. See [LICENSE](LICENSE). Changes applied to upstream files
retain their upstream notices.

- JSBSim v1.3.3 supplies the flight dynamics engine and upstream flight data.
  The source build fetches revision `66f7fafc07fe13e7ede9db20873030fed2881713`.
  The engine carries its own LGPL notices. [Upstream project](https://github.com/JSBSim-Team/jsbsim) · [Upstream license](https://github.com/JSBSim-Team/jsbsim/blob/v1.3.3/COPYING)
- The bundled C172 model has separate authorship and terms in its XML header.
  The header declares GPL terms, describes educational and entertainment use
  and includes language against sale. The build fetches it from upstream and
  preserves its header. The submission repository provides the source for a
  local demonstration bundle.
  [C172 model notice](https://github.com/JSBSim-Team/jsbsim/blob/v1.3.3/aircraft/c172x/c172x.xml#L6-L23)
- JSBSim includes Expat and GeographicLib under their respective notices.
  The local build copies those notices into the bundle.
  [Expat notice](https://github.com/JSBSim-Team/jsbsim/blob/v1.3.3/src/simgear/xml/COPYING) · [GeographicLib notice](https://github.com/JSBSim-Team/jsbsim/blob/v1.3.3/src/GeographicLib/LICENSE.txt)
- The viewer runs with the pre-existing MIT-licensed Godot QNX Screen port.
  Install the template separately on the guest. [Godot QNX port](https://github.com/qnx-ports/godot-QNX)
- Acquire the QNX SDK and guest image under their respective QNX terms.
- The interactive codelab bundles Three.js 0.187.0 and its GLTFLoader under
  the MIT license. [Upstream source](https://github.com/mrdoob/three.js/tree/r187) · [License](docs/assets/vendor/three-LICENSE.txt)
- The codelab includes Latin subsets of Red Hat Display and Red Hat Mono
  from Fontsource 5.2.8 under the SIL Open Font License 1.1.
  [Red Hat Display license](docs/assets/fonts/OFL-RedHatDisplay.txt) · [Red Hat Mono license](docs/assets/fonts/OFL-RedHatMono.txt)
