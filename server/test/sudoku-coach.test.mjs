import assert from 'node:assert/strict';
import { test } from 'node:test';
import express from 'express';
import { coachFromEnvironment, makeSudokuCoach, validateCoachStep } from '../src/sudoku/coach.ts';
import { close, serve } from '../test-support/http.mjs';

const solved = Array.from({ length: 81 }, (_, i) => (Math.floor(i / 9) * 3 + Math.floor(i / 27) + i % 9) % 9 + 1);
const board = [0, ...solved.slice(1)];
const hint = { technique: 'nakedSingle', targetCell: 0, candidates: [1] };

test('only accepts a step proved by the server board', () => {
  assert.equal(validateCoachStep(board, hint), true);
  assert.equal(validateCoachStep(board, { ...hint, candidates: [2] }), false);
  assert.equal(validateCoachStep(board, { ...hint, targetCell: 1 }), false);
  const hiddenBoard = Array.from(
    '000400009000000020009103450000000000000890000000000007000070900608912000000000600', Number,
  );
  const hiddenStep = { technique: 'hiddenSingle', targetCell: 14, candidates: [9], unit: 1 };
  assert.equal(validateCoachStep(hiddenBoard, hiddenStep), true);
  assert.equal(validateCoachStep(hiddenBoard, { ...hiddenStep, unit: 0 }), false);
  assert.equal(validateCoachStep(hiddenBoard, { ...hiddenStep, candidates: [5] }), false);
});

test('caches a grounded Vietnamese explanation and rejects an unknown response', async () => {
  let calls = 0;
  const coach = makeSudokuCoach(async ({ choices }) => {
    calls++;
    return choices[1];
  });
  const result = await coach.explain(board, hint);
  assert.equal(result.source, 'ai');
  assert.equal((await coach.explain(board, hint)).explanation, result.explanation);
  assert.equal(calls, 1);
  const invalid = makeSudokuCoach(async () => 'Điền 9 vào một ô khác.');
  assert.equal((await invalid.explain(board, hint)).source, 'local');
  assert.equal((await makeSudokuCoach().explain(board, hint)).source, 'local');
});

test('provider receives only vetted options and selects one over HTTP', async (context) => {
  const app = express();
  app.use(express.json());
  let payload;
  app.post('/coach', (request, response) => {
    payload = request.body;
    response.json({ choices: [{ message: { content: '{"choice":1}' } }] });
  });
  const { server } = await serve(app);
  context.after(() => close(server));
  const coach = coachFromEnvironment({
    COACH_LLM_URL: `http://127.0.0.1:${server.address().port}/coach`,
    COACH_LLM_KEY: 'test-only',
    COACH_LLM_MODEL: 'test-model',
  });
  const result = await coach.explain(board, hint);
  assert.equal(result.source, 'ai');
  const request = JSON.parse(payload.messages[1].content);
  assert.deepEqual(Object.keys(request).sort(), ['choices', 'technique']);
  assert.equal(request.technique, 'nakedSingle');
  assert.equal(result.explanation, request.choices[1]);
});

test('a key alone selects GroqCloud and the default Coach model', async (context) => {
  let request;
  context.mock.method(globalThis, 'fetch', async (url, options) => {
    request = { url: String(url), headers: options.headers, payload: JSON.parse(options.body) };
    return Response.json({ choices: [{ message: { content: '{"choice":0}' } }] });
  });
  const coach = coachFromEnvironment({ COACH_LLM_KEY: 'mock-key', COACH_LLM_URL: '', COACH_LLM_MODEL: '' });
  assert.equal((await coach.explain(board, hint)).source, 'ai');
  assert.equal(request.url, 'https://api.groq.com/openai/v1/chat/completions');
  assert.equal(request.headers.Authorization, 'Bearer mock-key');
  assert.equal(request.payload.model, 'openai/gpt-oss-20b');
});

test('falls back if the provider stalls', { timeout: 10000 }, async (context) => {
  const app = express();
  app.post('/coach', (_request, response) => {
    response.flushHeaders();
  });
  const { server } = await serve(app);
  context.after(() => close(server));
  const coach = coachFromEnvironment({
    COACH_LLM_URL: `http://127.0.0.1:${server.address().port}/coach`,
    COACH_LLM_KEY: 'test-only',
    COACH_LLM_MODEL: 'test-model',
  });
  assert.equal((await coach.explain(board, hint)).source, 'local');
});
