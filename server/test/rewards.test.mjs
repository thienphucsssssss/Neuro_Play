import assert from 'node:assert/strict';
import test from 'node:test';
import { rewardDay, streakBonus } from '../src/rewards/store.ts';

test('the reward day rolls over precisely at midnight in Vietnam', () => {
  const before = rewardDay(new Date('2026-12-04T16:59:59.999Z'));
  assert.equal(before.date(0), '2026-12-04');
  assert.equal(before.nextCheckInAt, '2026-12-04T17:00:00.000Z');
  const after = rewardDay(new Date(before.nextCheckInAt));
  assert.equal(after.date(0), '2026-12-05');
  assert.equal(after.date(-1), before.date(0));
});

test('rewards the third day and each complete week of a streak', () => {
  assert.deepEqual([0, 1, 2, 3, 4, 6, 7, 8, 14, 21].map(streakBonus),
    [0, 0, 0, 15, 0, 0, 30, 0, 30, 30]);
});
