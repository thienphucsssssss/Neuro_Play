import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { createContext, runInContext } from 'node:vm';
import {
  applyRankedTurn, solvedFacelets, toCubeMove,
} from '../src/rubik/ranked-rules.ts';

const assets = new URL('../../app/assets/rubik/', import.meta.url);
const geometry = [...'URFDLB'].flatMap((face, i) => {
  const normals = [[0, 1, 0], [1, 0, 0], [0, 0, 1], [0, -1, 0], [-1, 0, 0], [0, 0, -1]];
  return Array.from({ length: 9 }, (_, index) => {
    const col = index % 3 - 1;
    const row = 1 - Math.floor(index / 3);
    const points = [[col, 1, -row], [1, row, -col], [col, row, 1], [col, -1, row], [-1, row, col], [-col, row, -1]];
    return [...points[i], ...normals[i]];
  });
});

function viewer() {
  const events = [];
  const handlers = {};
  const width = 400;
  const height = 350;
  let camera;
  let cube;
  const canvas = {
    addEventListener: (name, callback) => handlers[name] = callback,
    getBoundingClientRect: () => ({ width, height, left: 0, top: 0 }),
    setPointerCapture() {},
  };
  const sandbox = {
    innerWidth: width, innerHeight: height,
    console, addEventListener() {},
    document: { body: { appendChild() {} } },
    CubeBridge: { postMessage: (message) => events.push(JSON.parse(message)) },
  };
  sandbox.window = sandbox;
  const context = createContext(sandbox);
  runInContext(readFileSync(new URL('three.min.js', assets), 'utf8'), context);
  sandbox.THREE = {
    ...sandbox.THREE,
    WebGLRenderer: class {
      domElement = canvas;
      setSize() {}
      setPixelRatio() {}
      render(scene, view) {
        cube = scene.children[0];
        camera = view;
        view.updateMatrixWorld();
        scene.updateMatrixWorld();
      }
    },
  };
  runInContext(readFileSync(new URL('viewer.js', assets), 'utf8'), context);
  const api = sandbox.cubeViewer;
  api.setState({
    geometry, colors: Object.fromEntries([...'URFDLB'].map((face) => [face, '#fff'])),
    interactive: true, commandId: 1, facelets: solvedFacelets,
  });
  const emit = (name, [clientX, clientY], pointerId = 1) =>
    handlers[name]?.({ pointerId, clientX, clientY });
  const screen = (point) => {
    const p = cube.localToWorld(new sandbox.THREE.Vector3(...point)).project(camera);
    return [width * (1 + p.x) / 2, height * (1 - p.y) / 2];
  };
  const drag = (start, end) => {
    emit('pointerdown', start);
    emit('pointermove', end);
    emit('pointerup', end);
  };
  return { api, events, screen, emit, drag, angle: () => camera.position.toArray() };
}

const requested = (events) => events.filter(({ event }) => event === 'onMoveRequested').map(({ move }) => move);

test('a swipe selects the touched row or column, independent of camera orbit', () => {
  const cube = viewer();
  const start = cube.screen([0.9, 0.95, 1.475]);
  cube.drag(start, cube.screen([0.15, 0.95, 1.475]));
  cube.drag(start, cube.screen([0.9, 1.48, 1.475]));
  cube.drag(start, cube.screen([1.48, 0.95, 1.475]));
  cube.drag(start, cube.screen([0.9, 0.20, 1.475]));
  cube.api.orbit(-0.8);
  cube.drag(cube.screen([0, 0.75, 1.475]), cube.screen([0, 1.43, 1.475]));
  assert.deepEqual(requested(cube.events), ['U', 'R', "U'", "R'", "M'"]);
});

test('empty drags orbit, and taps, cancelled or multi-touch turns emit no moves', () => {
  const cube = viewer();
  const before = cube.angle();
  cube.drag([10, 20], [55, 35]);
  assert.notDeepEqual(cube.angle(), before);
  const point = cube.screen([0.85, 0.9, 1.475]);
  const end = cube.screen([0.85, 0.1, 1.475]);
  cube.drag(point, point);
  cube.emit('pointerdown', point);
  cube.emit('pointercancel', point);
  cube.emit('pointerup', end);
  cube.emit('pointerdown', point);
  cube.emit('pointerdown', point, 2);
  cube.emit('pointerup', end, 2);
  cube.emit('pointerup', end);
  assert.deepEqual(requested(cube.events), []);
});

test('animated renderer confirms normalized ranked facelets after middle turns', async () => {
  const cube = viewer();
  let board = solvedFacelets;
  const moves = ['M', "E'", 'R', 'S2', "S'", 'U'];
  for (const [i, move] of moves.entries()) {
    const target = applyRankedTurn(board, toCubeMove(move));
    await cube.api.applyMove({ move, facelets: target, commandId: i + 2, milliseconds: 0 });
    assert.deepEqual(cube.events.at(-1), { event: 'onMoveFinished', commandId: i + 2, facelets: target });
    board = target;
  }
});
