import assert from 'node:assert/strict';
import test from 'node:test';

import { badgeCatalog, evaluateTier, xpForTier } from '../src/badges/catalog.ts';

test('defines 40 distinct badges, seven groups and 31 enabled badges', () => {
  assert.equal(badgeCatalog.length, 40);
  assert.equal(new Set(badgeCatalog.map(badge => badge.id)).size, 40);
  assert.equal(badgeCatalog.filter(badge => badge.enabled).length, 31);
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
