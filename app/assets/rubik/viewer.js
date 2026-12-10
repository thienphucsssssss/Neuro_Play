'use strict';

const bridge = (event, fields = {}) => window.CubeBridge?.postMessage(JSON.stringify({ event, ...fields }));
const faceNames = 'URFDLB';
const sliceAxes = { M: 'L', E: 'D', S: 'F' };
const outerFacesByAxis = [['L', 'R'], ['D', 'U'], ['B', 'F']];

function startViewer() {
  const renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
  document.body.appendChild(renderer.domElement);

  const scene = new THREE.Scene();
  const camera = new THREE.PerspectiveCamera(35, 1, 0.1, 30);
  const cube = new THREE.Group();
  const pivot = new THREE.Group();
  cube.add(pivot);
  scene.add(cube);
  const boxes = new Map();
  const boxGeometry = new THREE.BoxGeometry(0.95, 0.95, 0.95);
  const body = new THREE.MeshBasicMaterial({ color: 0x202330 });
  const surface = new THREE.PlaneGeometry(0.81, 0.81);
  const towardsCamera = new THREE.Vector3(0, 0, 1);
  let stickers = [];
  let byPosition;
  let palette;
  let orbitAngle = 0.62;
  let orbitHeight = 0.44;
  let running = false;
  let interactive = false;
  let pointer;
  const raycaster = new THREE.Raycaster();
  const touchBox = new THREE.Box3(
    new THREE.Vector3(-1.478, -1.478, -1.478),
    new THREE.Vector3(1.478, 1.478, 1.478),
  );

  function render() {
    const radius = 9;
    const circle = radius * Math.cos(orbitHeight);
    camera.position.set(circle * Math.sin(orbitAngle), radius * Math.sin(orbitHeight), circle * Math.cos(orbitAngle));
    camera.lookAt(0, 0, 0);
    renderer.render(scene, camera);
  }

  function resize() {
    const width = innerWidth;
    const height = innerHeight;
    if (width === 0 || height === 0) return;
    camera.aspect = width / height;
    camera.updateProjectionMatrix();
    renderer.setSize(width, height, false);
    render();
  }

  const pointKey = (point) => [Math.round(point.x), Math.round(point.y), Math.round(point.z)].join(',');
  const stickerKey = (position, normal) => `${pointKey(position)}:${pointKey(normal)}`;

  function setStickerMaterials(facelets) {
    if (!/^[URFDLB]{54}$/.test(facelets)) throw new Error('Invalid facelets');
    for (const [index, sticker] of stickers.entries()) {
      sticker.mesh.material = palette[facelets[index]];
    }
  }

  const visibleState = () => stickers.map(({ mesh }) => mesh.material.name).join('');

  function completed(step) {
    bridge('onMoveFinished', { commandId: step.commandId, facelets: visibleState() });
  }

  function setState({ geometry, colors, interactive: canTurn, ...step }) {
    interactive = canTurn === true;
    palette = Object.fromEntries([...faceNames].map((face) => {
      const material = new THREE.MeshBasicMaterial({ color: colors[face] });
      material.name = face;
      return [face, material];
    }));
    for (let x = -1; x <= 1; x++) {
      for (let y = -1; y <= 1; y++) {
        for (let z = -1; z <= 1; z++) {
          const position = new THREE.Vector3(x, y, z);
          const cubie = new THREE.Mesh(boxGeometry, body);
          cubie.position.copy(position);
          cube.add(cubie);
          boxes.set(pointKey(position), { position, mesh: cubie });
        }
      }
    }
    byPosition = new Map();
    stickers = geometry.map(([x, y, z, nx, ny, nz], index) => {
      const position = new THREE.Vector3(x, y, z);
      const normal = new THREE.Vector3(nx, ny, nz);
      const mesh = new THREE.Mesh(surface, body);
      mesh.position.copy(normal).multiplyScalar(0.478);
      mesh.quaternion.setFromUnitVectors(towardsCamera, normal);
      boxes.get(pointKey(position)).mesh.add(mesh);
      byPosition.set(stickerKey(position, normal), index);
      return { position, normal, mesh };
    });
    reset(step);
  }

  function reset(step) {
    setStickerMaterials(step.facelets);
    render();
    completed(step);
  }

  // Derive the destination of each colored sticker from the rendered turn.
  // An incorrect angle or layer cannot silently jump to the Dart state.
  function rotatedState(axis, angle, middle) {
    const result = Array(54).fill('');
    for (const { position, normal, mesh } of stickers) {
      const layer = position.dot(axis);
      const rotation = middle ? (layer === 0 ? 0 : -angle) : (layer === 1 ? angle : 0);
      const end = rotation ? position.clone().applyAxisAngle(axis, rotation) : position;
      const direction = rotation ? normal.clone().applyAxisAngle(axis, rotation) : normal;
      result[byPosition.get(stickerKey(end, direction))] = mesh.material.name;
    }
    return result.join('');
  }

  function rotateLayer(axis, angle, duration) {
    if (duration === 0) return Promise.resolve();
    return new Promise((resolve) => {
      const start = performance.now();
      function frame(now) {
        const t = Math.min((now - start) / duration, 1);
        const ease = t * t * (3 - 2 * t);
        pivot.quaternion.setFromAxisAngle(axis, angle * ease);
        render();
        if (t < 1) requestAnimationFrame(frame);
        else resolve();
      }
      requestAnimationFrame(frame);
    });
  }

  async function turn(step) {
    if (!/^[URFDLBMES][2']?$/.test(step.move)) throw new Error('Invalid move');
    const face = step.move[0];
    const middle = face in sliceAxes;
    const axis = stickers[faceNames.indexOf(sliceAxes[face] ?? face) * 9 + 4].normal;
    const angle = (step.move.endsWith("'") ? 1 : step.move.endsWith('2') ? -2 : -1) * Math.PI / 2;
    const layer = [...boxes.values()].filter(({ position }) => position.dot(axis) === (middle ? 0 : 1));
    for (const cubie of layer) pivot.add(cubie.mesh);
    try {
      await rotateLayer(axis, angle, step.milliseconds);
      if (rotatedState(axis, angle, middle) !== step.facelets) throw new Error('Turn differs from the cube model');
    } finally {
      for (const cubie of layer) cube.add(cubie.mesh);
      pivot.quaternion.identity();
    }
    // The facelets stay in the fixed-center frame. Carry the moved centers
    // into the view so the final image follows the physical slice rotation.
    if (middle) cube.quaternion.multiply(new THREE.Quaternion().setFromAxisAngle(axis, angle)).normalize();
    reset(step);
  }

  async function applyMove(step) {
    if (running) return;
    running = true;
    if (pointer?.hit) pointer = undefined;
    try {
      await turn(step);
    } catch (error) {
      console.error(error);
      bridge('onError');
    } finally {
      running = false;
    }
  }

  const canvas = renderer.domElement;

  function castPointer(event) {
    const bounds = canvas.getBoundingClientRect();
    raycaster.setFromCamera(new THREE.Vector2(
      2 * (event.clientX - bounds.left) / bounds.width - 1,
      1 - 2 * (event.clientY - bounds.top) / bounds.height,
    ), camera);
  }

  function pickSticker(event) {
    if (!interactive) return null;
    castPointer(event);
    const localRay = raycaster.ray.clone().applyMatrix4(cube.matrixWorld.clone().invert());
    const point = localRay.intersectBox(touchBox, new THREE.Vector3());
    if (!point) return null;
    const faceAxis = [0, 1, 2].reduce((a, b) =>
      Math.abs(point.getComponent(a)) < Math.abs(point.getComponent(b)) ? b : a);
    const normal = new THREE.Vector3().setComponent(faceAxis, Math.sign(point.getComponent(faceAxis)));
    return { point, normal, faceAxis };
  }

  function moveForDrag({ point, normal, faceAxis }, dx, dy) {
    const { width, height } = canvas.getBoundingClientRect();
    const project = (position) => cube.localToWorld(position.clone()).project(camera);
    const start = project(point);
    const drag = new THREE.Vector2(dx, dy).normalize();
    let best;
    for (const i of [0, 1, 2]) {
      if (i === faceAxis) continue;
      const tangent = new THREE.Vector3().setComponent(i, 1);
      const end = project(point.clone().addScaledVector(tangent, 0.25));
      const alignment = new THREE.Vector2((end.x - start.x) * width, (start.y - end.y) * height)
        .normalize().dot(drag);
      if (!best || Math.abs(alignment) > Math.abs(best.alignment)) {
        best = { alignment, tangent };
      }
    }
    if (Math.abs(best.alignment) < 0.55) return null;
    const signedAxis = normal.clone().cross(best.tangent).multiplyScalar(Math.sign(best.alignment));
    const axis = [0, 1, 2].find((i) => signedAxis.getComponent(i) !== 0);
    const layer = Math.max(-1, Math.min(1, Math.round(point.getComponent(axis))));
    const face = layer === 0 ? 'MES'[axis] : outerFacesByAxis[axis][layer === 1 ? 1 : 0];
    const normalSign = layer || (axis === 2 ? 1 : -1);
    return face + (signedAxis.getComponent(axis) * normalSign > 0 ? "'" : '');
  }

  canvas.addEventListener('pointerdown', (event) => {
    if (pointer) {
      if (pointer.id !== event.pointerId) pointer.cancelled = true;
      return;
    }
    if (interactive && running) return;
    pointer = { id: event.pointerId, x: event.clientX, y: event.clientY, hit: pickSticker(event) };
    canvas.setPointerCapture(event.pointerId);
  });
  canvas.addEventListener('pointermove', (event) => {
    if (pointer?.id !== event.pointerId || pointer.hit || pointer.cancelled) return;
    orbitAngle -= (event.clientX - pointer.x) * 0.012;
    orbitHeight = Math.max(-1.45, Math.min(1.45, orbitHeight + (event.clientY - pointer.y) * 0.012));
    pointer.x = event.clientX;
    pointer.y = event.clientY;
    render();
  });
  canvas.addEventListener('pointerup', (event) => {
    if (pointer?.id !== event.pointerId) return;
    const { hit, x, y, cancelled } = pointer;
    pointer = undefined;
    const dx = event.clientX - x;
    const dy = event.clientY - y;
    if (!hit || cancelled || running || Math.hypot(dx, dy) < 14) return;
    const move = moveForDrag(hit, dx, dy);
    if (move) bridge('onMoveRequested', { move });
  });
  function cancelPointer(event) {
    if (pointer?.id === event.pointerId) pointer = undefined;
  }
  canvas.addEventListener('pointercancel', cancelPointer);
  canvas.addEventListener('lostpointercapture', cancelPointer);
  canvas.addEventListener('webglcontextlost', (event) => {
    event.preventDefault();
    pointer = undefined;
    bridge('onError');
  });
  addEventListener('resize', resize);
  resize();

  window.cubeViewer = {
    setState,
    applyMove,
    reset,
    orbit: (angle) => {
      pointer = undefined;
      orbitAngle += angle;
      render();
    },
    resetCamera: () => {
      pointer = undefined;
      orbitAngle = 0.62;
      orbitHeight = 0.44;
      render();
    },
  };
  bridge('onReady');
}

try {
  startViewer();
} catch (error) {
  console.error(error);
  bridge('onError');
}
