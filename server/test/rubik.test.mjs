import assert from 'node:assert/strict';
import { once } from 'node:events';
import { after, before, test } from 'node:test';
import { Worker } from 'node:worker_threads';
import { applyMoves, cubeFromFaces, facesFromCube, isSolved, parseFaceletString } from '@turnwise/cube-solver';
import express from 'express';
import { createRubikRouter } from '../src/rubik/router.ts';
import { createRubikSolver } from '../src/rubik/solver.ts';
import { CubeSolveError } from '../src/rubik/contracts.ts';
import { close, serve } from '../test-support/http.mjs';

const solved = 'UUUUUUUUURRRRRRRRRFFFFFFFFFDDDDDDDDDLLLLLLLLLBBBBBBBBB';
const reference = 'DUUBULDBFRBFRRULLLBRDFFFBLURDBFDFDRFRULBLUFDURRBLBDUDL';
const path = '/api/games/rubik/solve';
let solver;
let api;

function authenticate(request, response, next) {
  const account = request.get('authorization')?.match(/^Bearer test-(\d+)$/)?.[1];
  if (!account) return response.status(401).json({ error: 'Phiên đăng nhập hết hạn.' });
  response.locals.user = { id: account };
  next();
}

before(async () => {
  solver = createRubikSolver();
  const app = express();
  app.get('/health', (_request, response) => response.json({ status: 'ok' }));
  app.use('/api/games/rubik', createRubikRouter(authenticate, solver.solve));
  api = await serve(app);
});

after(async () => {
  await Promise.all([close(api.server), solver.close()]);
});

function submit(facelets, account = 'test-1') {
  return api.request(path, { body: { facelets }, accessToken: account });
}

function rearrange(indices) {
  const stickers = solved.split('');
  for (const [i, sticker] of indices.entries()) {
    stickers[sticker] = solved[indices[(i + 1) % indices.length]];
  }
  return stickers.join('');
}

test('solves a scrambled cube in the worker while /health serves a concurrent request', async () => {
  const solves = [submit(reference), submit(solved), submit(reference, 'test-2')];
  const health = await api.request('/health');
  assert.deepEqual(await health.json(), { status: 'ok' });
  const responses = await Promise.all(solves);
  for (const [i, response] of responses.entries()) {
    assert.equal(response.status, 200);
    assert.match(response.headers.get('server-timing'), /^cube;dur=\d+\.\d\d$/);
    const result = await response.json();
    assert.equal(result.moveCount, result.moves.length);
    if (i === 1) {
      assert.deepEqual(result, { moves: [], moveCount: 0 });
    } else {
      assert.ok(result.moves.length > 0);
      assert.ok(result.moves.every((move) => /^[URFDLB][2']?$/.test(move)));
      const original = cubeFromFaces(parseFaceletString(reference));
      const resolved = applyMoves(original, result.moves.map((move) => move.replace("'", '_PRIME')));
      assert.equal(isSolved(resolved), true);
      const faces = facesFromCube(resolved);
      assert.equal([...`URFDLB`].flatMap((face) => faces[face]).join(''), solved);
    }
  }
});

test('rejects malformed colors, twisted corners, flipped edges and odd permutation parity', async () => {
  for (const facelets of ['x', solved.replace('U', 'X'), solved.replace('U', 'R'), rearrange([4, 13])]) {
    const response = await submit(facelets);
    assert.equal(response.status, 400);
    assert.equal((await response.json()).code, 'INVALID_COLORS');
  }
  for (const [facelets, text] of [
    [rearrange([8, 9, 20]), /góc/],
    [rearrange([7, 19]), /cạnh/],
    [rearrange([10, 19]), /Vị trí/],
  ]) {
    const response = await submit(facelets);
    assert.equal(response.status, 400);
    const error = await response.json();
    assert.equal(error.code, 'UNSOLVABLE_STATE');
    assert.match(error.error, text);
  }
});

test('requires a login and rate-limits by authenticated account', async () => {
  const anonymous = await api.request(path, { body: { facelets: solved } });
  assert.equal(anonymous.status, 401);
  for (let i = 0; i < 10; i++) assert.equal((await submit(solved, 'test-3')).status, 200);
  const limited = await submit(solved, 'test-3');
  assert.equal(limited.status, 429);
  assert.equal((await limited.json()).code, 'RATE_LIMIT');
  assert.equal((await submit(solved, 'test-4')).status, 200);
});

test('exposes a clear retryable timeout response', async (context) => {
  const app = express();
  app.use('/api/games/rubik', createRubikRouter(authenticate, async () => {
    throw new CubeSolveError('SOLVER_TIMEOUT', 'Bộ giải quá thời gian. Hãy thử giải lại.');
  }));
  const { server, request } = await serve(app);
  context.after(() => close(server));
  const response = await request(path, { body: { facelets: solved }, accessToken: 'test-5' });
  assert.equal(response.status, 504);
  assert.equal((await response.json()).code, 'SOLVER_TIMEOUT');
});

test('terminates a stalled active worker and solves on its replacement', async (context) => {
  let workers = 0;
  let active = false;
  const stalled = new Worker(`
    const { parentPort } = require('node:worker_threads');
    parentPort.postMessage({ kind: 'ready' });
    parentPort.on('message', () => parentPort.postMessage({ kind: 'stalled' }));
  `, { eval: true, execArgv: [] });
  stalled.on('message', (message) => { if (message.kind === 'stalled') active = true; });
  const terminated = once(stalled, 'exit');
  const restarting = createRubikSolver({ timeoutMs: 3500, createWorker: () => {
    workers++;
    return workers === 1 ? stalled : new Worker(new URL('../src/rubik/worker.ts', import.meta.url), { execArgv: [] });
  } });
  context.after(() => restarting.close());
  const app = express();
  app.use('/api/games/rubik', createRubikRouter(authenticate, restarting.solve));
  const { server, request } = await serve(app);
  context.after(() => close(server));
  const solve = () => request(path, { body: { facelets: reference }, accessToken: 'test-7' });
  const failure = await solve();
  assert.equal(failure.status, 504);
  assert.equal((await failure.json()).code, 'SOLVER_TIMEOUT');
  assert.equal(active, true);
  await terminated;
  const retry = await solve();
  assert.equal(retry.status, 200);
  const { moves } = await retry.json();
  const original = cubeFromFaces(parseFaceletString(reference));
  assert.equal(isSolved(applyMoves(original, moves.map((move) => move.replace("'", '_PRIME')))), true);
  assert.equal(workers, 2);
});
