import assert from 'node:assert/strict';
import test from 'node:test';

import { badgeCatalog, evaluateTier, xpForTier } from '../src/badges/catalog.ts';
import { createBadgeMetrics } from '../src/badges/read-metrics.ts';

test('defines 40 distinct badges, seven groups and only the five unsupported ranking badges disabled', () => {
  assert.equal(badgeCatalog.length, 40);
  assert.equal(new Set(badgeCatalog.map(badge => badge.id)).size, 40);
  assert.equal(badgeCatalog.filter(badge => badge.enabled).length, 35);
  assert.deepEqual(badgeCatalog.filter(badge => !badge.enabled).map(badge => badge.id),
    ['champion', 'top1', 'climber', 'all_boards', 'monthly']);
  assert.deepEqual(badgeCatalog.find(badge => badge.id === 'eagle_eye').thresholds, [1000, 1500, 2000]);
  assert.deepEqual(
    [...new Set(badgeCatalog.map(badge => badge.group))].map(group =>
      badgeCatalog.filter(badge => badge.group === group).length),
    [6, 6, 6, 5, 5, 6, 6],
  );
  assert.deepEqual(badgeCatalog.filter(badge => badge.lowerIsBetter).map(badge => badge.id), ['rubik_record']);
});

test('every tier uses its exact boundary and attributes XP to each crossed tier', () => {
  for (const badge of badgeCatalog.filter(badge => !badge.lowerIsBetter)) {
    assert.equal(evaluateTier(badge, null), 0);
    for (const [index, threshold] of badge.thresholds.entries()) {
      assert.equal(evaluateTier(badge, threshold - 1), index, badge.id);
      assert.equal(evaluateTier(badge, threshold), index + 1, badge.id);
    }
  }
  const rubik = badgeCatalog.find(badge => badge.id === 'rubik_record');
  assert.deepEqual([null, 0, 181, 180, 121, 120, 91, 90, 48].map(value => evaluateTier(rubik, value)),
    [0, 0, 0, 1, 1, 2, 2, 3, 3]);
  assert.deepEqual([0, 1, 2, 3].map(xpForTier), [0, 20, 40, 80]);
});

test('qualifying speed and highest-difficulty rounds use recorded game data', () => {
  const metrics = createBadgeMetrics();
  const now = Date.parse('2026-12-07T10:00:00Z');
  function game(game, difficulty, durationSec, overrides = {}, multiplayer = false) {
    metrics.apply({
      type: 'game', key: 'score:1', at: now, multiplayer,
      row: {
        game, difficulty, durationSec, finishedAt: now, score: 0, mistakes: null,
        outcome: null, ...overrides,
      },
    });
  }
  game('sudoku', 'easy', 359, { score: 999 });
  game('sudoku', 'medium', 600, { score: 1000 });
  game('sudoku', 'hard', 899, { score: 1500 }, true);
  game('rubik', 'medium', 180);
  game('rubik', 'medium', 179);
  game('rubik', 'medium', 0);
  game('puzzle', 'easy', 119, { puzzleCells: 9 });
  game('puzzle', 'medium', 120, { puzzleCells: 16 });
  game('puzzle', 'medium', null);
  game('puzzle', 'hard', 120, { puzzleCells: 9 });
  game('caro', 'hard', 5, { outcome: 'loss' });
  game('caro', 'medium', 5, { outcome: 'win', score: null }, true);
  game('caro', 'hard', 5, { outcome: null });
  assert.equal(metrics.value('lightning'), 4);
  assert.equal(metrics.value('summit'), 4);
  assert.equal(metrics.value('eagle_eye'), 1500);
  game('sudoku', 'hard', 0, { score: 2000 });
  game('sudoku', 'easy', 1, { score: 799 });
  assert.equal(metrics.value('eagle_eye'), 2000);
});

test('weekly goals use Monday Vietnam cutoffs, confirmed rounds and the target in force at close', async () => {
  const { evaluateWeeklyGoals } = await import('../src/badges/weekly-goal.ts');
  const parse = Date.parse;
  const first = '2026-11-29T17:00:00Z';
  const second = '2026-12-06T17:00:00Z';
  const third = '2026-12-13T17:00:00Z';
  const source = (finishedAt, at = finishedAt, multiplayer = false) => ({
    type: 'game', key: '', at: parse(at), row: { finishedAt: parse(finishedAt) }, multiplayer,
  });
  const before = '2026-12-06T16:59:59.999Z';
  const games = [
    source('2026-11-29T16:59:59.999Z'),
    source(first),
    source(before, '2026-12-07T08:00:00Z'),
    source(second),
    source('2026-12-08T08:00:00Z', undefined, true),
  ];
  const goals = [
    { at: parse('2026-12-01T08:00:00Z'), goal: 3 },
    { at: parse(before), goal: 2 },
    { at: parse(second), goal: 1 },
  ];
  assert.deepEqual(evaluateWeeklyGoals(games, goals, parse(before)), { events: [], nextCutoff: null });
  assert.deepEqual(evaluateWeeklyGoals(games, goals, parse(second)), { events: [], nextCutoff: parse(third) });
  assert.deepEqual(evaluateWeeklyGoals(games, goals, parse(third)), {
    events: [
      { type: 'weeklyGoal', key: `weekly-goal:${parse(second)}`, at: parse('2026-12-07T08:00:00Z') },
      { type: 'weeklyGoal', key: `weekly-goal:${parse(third)}`, at: parse(third) },
    ],
    nextCutoff: null,
  });
});
