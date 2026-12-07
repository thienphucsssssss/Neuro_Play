import assert from 'node:assert/strict';
import { test } from 'node:test';
import { summarizePractice } from '../src/progress/query.ts';

const row = (date, sudoku = 1, ranked = 0) => ({ day: Date.parse(date) / 86_400_000, sudoku, ranked });

test('uses Vietnam midnight and counts both missions without extending the streak twice', () => {
  const history = [row('2026-12-04', 1, 1), row('2026-12-05', 0, 1)];
  const before = summarizePractice(history.slice(0, 1), new Date('2026-12-04T16:59:59Z'));
  assert.equal(before.localDate, '2026-12-04');
  assert.deepEqual(before.tasks.map(task => task.completed), [1, 1]);
  assert.equal(before.streak, 1);
  const after = summarizePractice(history, new Date('2026-12-04T17:00:00Z'));
  assert.equal(after.localDate, '2026-12-05');
  assert.deepEqual(after.tasks.map(task => task.completed), [0, 1]);
  assert.equal(after.streak, 2);
});

test('retains the first historical badge date even after a new streak starts', () => {
  const history = Array.from({ length: 7 }, (_, i) => row('2026-11-0' + (i + 1)));
  history.push(row('2026-12-04'));
  const current = summarizePractice(history, new Date('2026-12-05T10:00:00Z'));
  assert.equal(current.streak, 1);
  assert.equal(current.longestStreak, 7);
  assert.deepEqual(current.badges.map(badge => badge.earnedOn), ['2026-11-01', '2026-11-03', '2026-11-07']);
  const broken = summarizePractice(history, new Date('2026-12-06T10:00:00Z'));
  assert.equal(broken.streak, 0);
  assert.equal(broken.badges[2].earnedOn, '2026-11-07');
});

test('starts empty for a new account', () => {
  const status = summarizePractice([], new Date('2026-12-05T10:00:00Z'));
  assert.equal(status.streak, 0);
  assert.deepEqual(status.badges.map(badge => [badge.progress, badge.earnedOn]), [[0, null], [0, null], [0, null]]);
});

test('shows played dates for the Monday-to-Sunday week in Vietnam', () => {
  const history = [row('2026-12-06'), row('2026-12-07', 0, 1), row('2026-12-09')];
  const sunday = summarizePractice(history, new Date('2026-12-06T16:59:59Z'));
  assert.deepEqual(sunday.weekPlayedDates, ['2026-12-06']);
  const monday = summarizePractice(history, new Date('2026-12-06T17:00:00Z'));
  assert.deepEqual(monday.weekPlayedDates, ['2026-12-07']);
  const wednesday = summarizePractice(history, new Date('2026-12-09T05:00:00Z'));
  assert.deepEqual(wednesday.weekPlayedDates, ['2026-12-07', '2026-12-09']);
});
