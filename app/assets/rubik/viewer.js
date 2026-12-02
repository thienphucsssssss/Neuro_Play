'use strict';

const bridge = (event, fields = {}) => window.CubeBridge?.postMessage(JSON.stringify({ event, ...fields }));
const faceNames = 'URFDLB';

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
  let paused = false;
  let pointer;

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
    bridge('onMoveFinished', { commandId: step.commandId, index: step.index, facelets: visibleState() });
  }

  function setState({ geometry, colors, ...step }) {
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
  function rotatedState(axis, angle) {
    const result = Array(54).fill('');
    for (const { position, normal, mesh } of stickers) {
      const rotated = position.dot(axis) === 1;
      const end = rotated ? position.clone().applyAxisAngle(axis, angle) : position;
      const direction = rotated ? normal.clone().applyAxisAngle(axis, angle) : normal;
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
    if (!/^[URFDLB][2']?$/.test(step.move)) throw new Error('Invalid move');
    const axis = stickers[faceNames.indexOf(step.move[0]) * 9 + 4].normal;
    const angle = (step.move.endsWith("'") ? 1 : step.move.endsWith('2') ? -2 : -1) * Math.PI / 2;
    const layer = [...boxes.values()].filter(({ position }) => position.dot(axis) === 1);
    for (const cubie of layer) pivot.add(cubie.mesh);
    try {
      await rotateLayer(axis, angle, step.milliseconds);
      if (rotatedState(axis, angle) !== step.facelets) throw new Error('Turn differs from the cube model');
    } finally {
      for (const cubie of layer) cube.add(cubie.mesh);
      pivot.quaternion.identity();
    }
    reset(step);
  }

  async function playSequence(steps) {
    if (running) return;
    running = true;
    paused = false;
    try {
      for (const step of steps) {
        if (paused) break;
        await turn(step);
      }
    } catch (error) {
      console.error(error);
      bridge('onError');
    } finally {
      running = false;
    }
  }

  const canvas = renderer.domElement;
  canvas.addEventListener('pointerdown', (event) => {
    if (pointer) return;
    pointer = { id: event.pointerId, x: event.clientX, y: event.clientY };
    canvas.setPointerCapture(event.pointerId);
  });
  canvas.addEventListener('pointermove', (event) => {
    if (pointer?.id !== event.pointerId) return;
    orbitAngle -= (event.clientX - pointer.x) * 0.012;
    orbitHeight = Math.max(-1.45, Math.min(1.45, orbitHeight + (event.clientY - pointer.y) * 0.012));
    pointer = { id: event.pointerId, x: event.clientX, y: event.clientY };
    render();
  });
  canvas.addEventListener('lostpointercapture', (event) => {
    if (pointer?.id === event.pointerId) pointer = undefined;
  });
  canvas.addEventListener('webglcontextlost', (event) => {
    event.preventDefault();
    pause();
    bridge('onError');
  });
  addEventListener('resize', resize);
  resize();

  function pause() { paused = true; }
  window.cubeViewer = {
    setState,
    applyMove: (step) => playSequence([step]),
    playSequence,
    pause,
    reset,
    orbit: (angle) => {
      orbitAngle += angle;
      render();
    },
    resetCamera: () => {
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
