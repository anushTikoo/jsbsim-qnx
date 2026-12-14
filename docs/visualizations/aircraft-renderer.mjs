import {
  AmbientLight, Box3, BufferGeometry, Color, DirectionalLight, GLTFLoader, GridHelper, Group,
  Line, LineBasicMaterial, Mesh, MeshBasicMaterial, OrthographicCamera, PlaneGeometry, Scene,
  SphereGeometry, Vector3, WebGLRenderer,
} from '../assets/vendor/three-0.187.0.mjs';

let model;
const rad = Math.PI / 180;

export async function modelRenderer(canvas, context, failed, {inspection, climb}) {
  model ??= new GLTFLoader().loadAsync(new URL('../assets/aircraft/c172.glb', import.meta.url).href);
  const {scene: source} = await model;
  const renderer = new WebGLRenderer({canvas, context});
  renderer.setPixelRatio(Math.min(devicePixelRatio, 1.5));
  canvas.addEventListener('webglcontextlost', failed, {once: true});
  const aircraft = source.clone(true);
  const aircraftMaterials = new Map();
  if (inspection) {
    aircraft.traverse((node) => {
      if (!node.isMesh) return;
      const original = node.material;
      if (!aircraftMaterials.has(original)) aircraftMaterials.set(original, original.clone());
      node.material = aircraftMaterials.get(original);
    });
  }
  const scene = new Scene();
  scene.background = new Color('#142632');
  scene.add(aircraft);
  scene.add(new AmbientLight('#bed5df', 1.35));
  const key = new DirectionalLight('#fff4da', 2.8);
  key.position.set(-50, 75, -40);
  scene.add(key);

  const camera = new OrthographicCamera(-10, 10, 10, -10, .1, 5000);
  const target = new Vector3();
  const selection = new Vector3();
  const grid = new GridHelper(1, 22, '#456775', '#304954');
  scene.add(grid);
  const projectionGeometry = new BufferGeometry().setFromPoints([new Vector3(), new Vector3()]);
  const projection = new Line(projectionGeometry, new LineBasicMaterial({color: '#c4934b'}));
  projection.visible = !inspection;
  projection.frustumCulled = false;
  const trail = new Line(new BufferGeometry(), new LineBasicMaterial({color: '#afd9c5'}));
  const floorTrail = new Line(new BufferGeometry(), new LineBasicMaterial({color: '#547887'}));
  const floor = new Mesh(new PlaneGeometry(), new MeshBasicMaterial({color: '#203741', transparent: true, opacity: .5, depthWrite: false}));
  floor.rotation.x = -Math.PI / 2;
  scene.add(floor, projection, trail, floorTrail);
  const shade = new Group();
  const shadeGeometry = new PlaneGeometry(1, 1, 1);
  for (let i = 1; i <= 8; i++) {
    const ellipse = new Mesh(shadeGeometry, new MeshBasicMaterial({
      color: '#101b24', transparent: true, opacity: .024, depthWrite: false,
    }));
    ellipse.rotation.x = -Math.PI / 2;
    ellipse.scale.set(5 + i * .75, 3 + i * .8, 1);
    shade.add(ellipse);
  }
  scene.add(shade);
  const misses = new Group();
  const missGeometry = new SphereGeometry(1.65, 12, 8);
  const missMaterial = new MeshBasicMaterial({color: '#ff9679'});
  scene.add(misses);
  let points = [];
  let previousPath;
  let lastMarks;
  const center = new Vector3();
  const size = new Vector3();
  const extent = new Box3();
  let previousWidth, previousHeight;

  function setLine(line, values) {
    line.geometry.dispose();
    line.geometry = new BufferGeometry().setFromPoints(values);
  }

  return {
    marks(indices) {
      if (indices === lastMarks) return;
      lastMarks = indices;
      misses.clear();
      for (const i of indices) {
        if (!points[i]) continue;
        const dot = new Mesh(missGeometry, missMaterial);
        dot.position.copy(points[i]).y += 1.3;
        misses.add(dot);
      }
    },
    nearest(event) {
      const bounds = canvas.getBoundingClientRect();
      let index;
      let best = 26;
      const screen = new Vector3();
      points.forEach((point, i) => {
        screen.copy(point).project(camera);
        const x = bounds.left + (screen.x + 1) * bounds.width / 2;
        const y = bounds.top + (1 - screen.y) * bounds.height / 2;
        const distance = Math.hypot(x - event.clientX, y - event.clientY);
        if (distance < best) { best = distance; index = i; }
      });
      return index;
    },
    draw({path, ground, point, sample, camera: view, azimuth, elevation, wireframe}) {
      const {clientWidth: width, clientHeight: height} = canvas;
      if (document.hidden || !width || !height) return;
      if (width !== previousWidth || height !== previousHeight) {
        renderer.setSize(width, height, false);
        previousWidth = width;
        previousHeight = height;
      }
      if (path !== previousPath) {
        previousPath = path;
        points = path.map((xyz) => new Vector3(...xyz));
        const projected = points.map((v) => new Vector3(v.x, ground + .06, v.z));
        extent.setFromPoints([...points, ...projected]);
        if (points.length) {
          extent.getCenter(center);
          extent.getSize(size);
        }
        setLine(trail, points);
        setLine(floorTrail, projected);
        const width = Math.max(size.x, size.z, 12) * 1.65;
        grid.scale.setScalar(width);
        grid.position.set(center.x, ground, center.z);
        floor.scale.set(width, width, 1);
        floor.position.copy(grid.position).y -= .04;
        misses.clear();
        lastMarks = undefined;
      }
      aircraft.position.set(...point);
      aircraft.rotation.set((sample?.pitch_deg ?? 0) * rad, -(sample?.heading_deg ?? 0) * rad,
        -(sample?.roll_deg ?? 0) * rad, 'YXZ');
      for (const material of aircraftMaterials.values()) material.wireframe = wireframe;
      shade.visible = inspection || climb;
      shade.position.set(point[0], inspection ? -1.29 : ground + .03, point[2]);
      if (inspection) grid.position.y = -1.4;
      floor.visible = !inspection;
      if (!inspection) {
        const position = projectionGeometry.attributes.position;
        position.setXYZ(0, ...point);
        position.setXYZ(1, point[0], ground + .05, point[2]);
        position.needsUpdate = true;
      }
      target.copy(view === 'chase' || !points.length ? aircraft.position : center);
      const aspect = width / height;
      const half = inspection ? Math.max(4.05, 6.8 / aspect) : view === 'chase' ? Math.max(10, 17 / aspect) :
        Math.max(8.8, Math.hypot(size.x, size.y, size.z) * .51 / Math.min(1.15, aspect));
      if (!inspection && !climb) aircraft.scale.setScalar(Math.max(1.15, half * .75 / 10.96));
      camera.left = -half * aspect;
      camera.right = half * aspect;
      camera.top = half;
      camera.bottom = -half;
      camera.updateProjectionMatrix();
      const angle = azimuth + (view === 'chase' ? -(sample?.heading_deg ?? 0) * rad :
        view === 'side' ? Math.PI / 2 : view === 'front' ? Math.PI : view === 'top' ? 0 : inspection ? 2.32 : -.83);
      const tilt = view === 'top' ? Math.PI / 2 - .001 :
        Math.min(1.43, Math.max(.12, (view === 'chase' ? .29 : .53) + elevation));
      selection.set(Math.sin(angle) * Math.cos(tilt), Math.sin(tilt), Math.cos(angle) * Math.cos(tilt));
      camera.position.copy(target).addScaledVector(selection, Math.max(30, half * 3));
      camera.lookAt(target);
      renderer.render(scene, camera);
    },
  };
}
