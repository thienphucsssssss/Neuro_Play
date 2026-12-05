import assert from 'node:assert/strict';
import { test } from 'node:test';
import { recommendSudokuDifficulty } from '../src/sudoku/recommendation.ts';

const round = (difficulty, durationSec, mistakes = 0) => ({ difficulty, durationSec, mistakes });

test('starts new players at Easy and lets a manual level change reset the sample', () => {
  assert.deepEqual(recommendSudokuDifficulty([]), { difficulty: 'easy', sampleCount: 0, reason: 'new_player' });
  assert.deepEqual(recommendSudokuDifficulty([
    round('hard', 600), round('hard', 600), round('medium', 600), round('hard', 500),
  ]), { difficulty: 'hard', sampleCount: 2, reason: 'learning' });
});

test('raises one level when two thirds of recent games are fast and accurate', () => {
  assert.deepEqual(recommendSudokuDifficulty([
    round('easy', 360, 1), round('easy', 359), round('easy', 361),
  ]), { difficulty: 'medium', sampleCount: 3, reason: 'raise' });
  assert.deepEqual(recommendSudokuDifficulty([
    round('medium', 600, 2), round('medium', 600, 1), round('medium', 601, 0),
  ]), { difficulty: 'medium', sampleCount: 3, reason: 'steady' });
});

test('lowers one level for repeated mistakes or very long times', () => {
  assert.deepEqual(recommendSudokuDifficulty([
    round('medium', 420, 3), round('medium', 1201, 0), round('medium', 1200, 2),
  ]), { difficulty: 'easy', sampleCount: 3, reason: 'lower' });
});

test('keeps the proposal inside the three levels and counts only five rounds', () => {
  assert.deepEqual(recommendSudokuDifficulty(Array(6).fill(round('hard', 900))),
    { difficulty: 'hard', sampleCount: 5, reason: 'steady' });
  assert.deepEqual(recommendSudokuDifficulty(Array(4).fill(round('easy', 800, 4))),
    { difficulty: 'easy', sampleCount: 4, reason: 'steady' });
});
