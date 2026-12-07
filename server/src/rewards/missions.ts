import type { PoolConnection, RowDataPacket } from 'mysql2/promise';
import { markBadgeDirty } from '../badges/dirty.ts';
import { rewardDay } from './store.ts';

export const missionXp = 10;
export const missionPoints = 3;
export const chestPoints = 4;

type MissionCode = 'sudoku' | 'ranked';
type AwardCode = MissionCode | 'chest';

function awardKey(day: string, code: AwardCode) {
  return `mission:${day}:${code}`;
}

async function insertAward(connection: PoolConnection, userId: string, day: string, code: AwardCode) {
  const chest = code === 'chest';
  await connection.execute(
    `INSERT INTO reward_events (user_id, event_key, delta, receipt)
     VALUES (CAST(? AS UNSIGNED), ?, ?, ?)
     ON DUPLICATE KEY UPDATE delta = reward_events.delta`,
    [userId, awardKey(day, code), chest ? chestPoints : missionPoints, JSON.stringify({ xp: chest ? 0 : missionXp })],
  );
}

// Finalization holds the same account lock as check-in and paid Sudoku hints.
export async function awardDailyMission(
  connection: PoolConnection,
  userId: string,
  code: MissionCode,
  finishedSeconds: number | string,
) {
  const day = rewardDay(new Date(Number(finishedSeconds) * 1000)).date(0);
  await insertAward(connection, userId, day, code);
  const [[row]] = await connection.execute<(RowDataPacket & { completed: number | string })[]>(
    'SELECT COUNT(*) AS completed FROM reward_events WHERE user_id = CAST(? AS UNSIGNED) AND event_key IN (?, ?)',
    [userId, awardKey(day, 'sudoku'), awardKey(day, 'ranked')],
  );
  if (Number(row.completed) === 2) await insertAward(connection, userId, day, 'chest');
  // Sudoku and ranked sessions are saved in this same transaction.
  await markBadgeDirty(connection, userId);
}

interface MissionAwards extends RowDataPacket {
  missionXp: number | string;
  sudoku: number | string | null;
  ranked: number | string | null;
  chest: number | string | null;
}

export async function readMissionAwards(connection: PoolConnection, userId: string, day: string) {
  const [[awards]] = await connection.execute<MissionAwards[]>(
    `SELECT COALESCE(SUM(CAST(JSON_EXTRACT(receipt, '$.xp') AS UNSIGNED)), 0) AS missionXp,
            MAX(event_key = ?) AS sudoku,
            MAX(event_key = ?) AS ranked,
            MAX(event_key = ?) AS chest
     FROM reward_events
     WHERE user_id = CAST(? AS UNSIGNED) AND event_key LIKE 'mission:%'`,
    [awardKey(day, 'sudoku'), awardKey(day, 'ranked'), awardKey(day, 'chest'), userId],
  );
  return {
    missionXp: Number(awards.missionXp),
    rewarded: {
      sudoku: Number(awards.sudoku) === 1,
      ranked: Number(awards.ranked) === 1,
    },
    chestAwarded: Number(awards.chest) === 1,
  };
}
