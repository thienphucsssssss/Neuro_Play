import assert from 'node:assert/strict';
import { test } from 'node:test';
import { readFileSync } from 'node:fs';
import { applyRankedTurn, rankedScramble, rubikScore, solvedFacelets, toCubeMove } from '../src/rubik/ranked-rules.ts';

test('all eighteen moves and their inverses round-trip', () => {
  for (const face of 'URFDLB') {
    for (const [suffix, inverse] of [['', "'"], ["'", ''], ['2', '2']]) {
      const moved = applyRankedTurn(solvedFacelets, toCubeMove(face + suffix));
      assert.notEqual(moved, solvedFacelets);
      assert.equal(applyRankedTurn(moved, toCubeMove(face + inverse)), solvedFacelets);
    }
  }
  for (const invalid of ['R\n', 'X', 'r', 'R_PRIME', "R2'", 1]) {
    assert.equal(toCubeMove(invalid), null);
  }
});

test('matches the shared Android WebView facelet order', () => {
  const cases = JSON.parse(readFileSync(new URL('../test-support/rubik-facelets.json', import.meta.url), 'utf8'));
  for (const { moves, facelets } of cases) {
    const board = moves.reduce((state, move) => applyRankedTurn(state, toCubeMove(move)), solvedFacelets);
    assert.equal(board, facelets);
  }
});

test('scramble and scoring follow the ranked rules', () => {
  for (let i = 0; i < 8; i++) {
    const { facelets, notation } = rankedScramble();
    assert.notEqual(facelets, solvedFacelets);
    assert.equal(notation.length, 20);
    assert.ok(notation.every((move, index) => move[0] !== notation[index - 1]?.[0]));
    assert.equal(notation.reduce((board, move) => applyRankedTurn(board, toCubeMove(move)), solvedFacelets), facelets);
  }
  assert.equal(rubikScore(145, 54, 1), 545);
  assert.equal(rubikScore(999, 20, 5), 0);
});
