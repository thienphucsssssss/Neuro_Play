import assert from 'node:assert/strict';
import { test } from 'node:test';
import { calculateScore, caroCells, caroOutcome, generatePuzzle, isSolvedPuzzle, neighbors, slidePuzzle } from '../src/ranked/rules.ts';
import { createCaroComputer } from '../src/ranked/computer.ts';
import { periodStart } from '../src/scores/query.ts';

test('ranked puzzles require adjacent moves and reverse legal shuffles', () => {
  for (const size of [3, 4]) {
    const count = size === 3 ? 12 : 24;
    for (let seed = 0; seed < 50; seed++) {
      const picks = [];
      let state = seed;
      const board = generatePuzzle(size, (max) => {
        state = (Math.imul(1664525, state) + 1013904223) >>> 0;
        const pick = (state >>> 12) % max;
        picks.push(pick);
        return pick;
      });
      assert.equal(new Set(board).size, size * size);
      assert.equal(isSolvedPuzzle(board), false);
      let clone = board.map((_, i) => (i + 1) % board.length);
      const reverse = [];
      for (const pick of picks.slice(-count)) {
        const old = clone.indexOf(0);
        const options = neighbors(old, size).filter((index) => index !== reverse.at(-1));
        reverse.push(old);
        clone = slidePuzzle(clone, options[pick]);
        assert.ok(clone);
      }
      assert.deepEqual(clone, board);
      for (const index of reverse.reverse()) clone = slidePuzzle(clone, index);
      assert.equal(isSolvedPuzzle(clone), true);
      assert.equal(slidePuzzle(clone, 0), null);
    }
  }
});

test('Caro decides full-board draws and uses a real worker for tactical replies', async () => {
  const full = Array.from({ length: caroCells }, (_, i) => (Math.floor(i / 15) + 2 * (i % 15)) % 4 < 2 ? 1 : 2);
  assert.equal(caroOutcome(full, 0, 1), 'draw');
  const board = Array(caroCells).fill(0);
  for (const i of [109, 110, 111, 112]) board[i] = 2;
  board[108] = 1;
  const computer = createCaroComputer();
  for (const level of ['easy', 'medium', 'hard']) {
    const reply = await computer(board, level);
    assert.equal(reply, 113);
  }
});

test('scores use server metrics and floor at zero', () => {
  assert.equal(calculateScore('puzzle', 'easy', 'solved', 20, 12), 900);
  assert.equal(calculateScore('puzzle', 'hard', 'solved', 20, 12), 1900);
  assert.equal(calculateScore('caro', 'medium', 'win', 20, 25), 1460);
  assert.equal(calculateScore('caro', 'hard', 'draw', 0, 225), 0);
  assert.equal(calculateScore('caro', 'hard', 'loss', 0, 10), 0);
  assert.equal(calculateScore('caro', 'easy', 'win', 501, 9), 0);
});

test('Vietnam calendar cuts periods at midnight on Monday and on day one', () => {
  const monday = Date.parse('2026-11-29T17:00:00Z');
  const december = Date.parse('2026-11-30T17:00:00Z');
  assert.equal(periodStart('week', monday - 1), monday - 7 * 24 * 60 * 60 * 1000);
  assert.equal(periodStart('week', monday), monday);
  assert.equal(periodStart('month', december - 1), Date.parse('2026-10-31T17:00:00Z'));
  assert.equal(periodStart('month', december), december);
  assert.equal(periodStart('all', december), null);
});
