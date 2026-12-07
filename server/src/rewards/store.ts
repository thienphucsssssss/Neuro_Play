import type { Pool, PoolConnection, RowDataPacket } from 'mysql2/promise';
import { markBadgeDirty } from '../badges/dirty.ts';
import { transact } from '../config/transaction.ts';

const dayMs = 86_400_000;
const vietnamOffset = 7 * 3_600_000;
const basePoints = 10;
export const hintCost = 5;

type CheckInReceipt = { streak: number; bonusPoints: number };

export function rewardDay(now: Date) {
  const localMidnight = Math.floor((now.getTime() + vietnamOffset) / dayMs) * dayMs;
  const date = (offset: number) => new Date(localMidnight + offset * dayMs).toISOString().slice(0, 10);
  return { date, nextCheckInAt: new Date(localMidnight + dayMs - vietnamOffset).toISOString() };
}

export function streakBonus(streak: number) {
  if (streak === 3) return 15;
  return streak > 0 && streak % 7 === 0 ? 30 : 0;
}

export async function lockRewardAccount(connection: PoolConnection, userId: string) {
  await connection.execute('SELECT id FROM users WHERE id = CAST(? AS UNSIGNED) FOR UPDATE', [userId]);
}

export async function rewardBalance(connection: PoolConnection, userId: string) {
  // ponytail: sum one account's indexed journal. Store a running balance if histories make this read expensive.
  const [[row]] = await connection.execute<RowDataPacket[]>(
    'SELECT COALESCE(SUM(delta), 0) AS balance FROM reward_events WHERE user_id = CAST(? AS UNSIGNED)', [userId],
  );
  return Number(row.balance);
}

async function readStatus(connection: PoolConnection, userId: string, now: Date) {
  const { date, nextCheckInAt } = rewardDay(now);
  const localDate = date(0);
  const [rows] = await connection.execute<(RowDataPacket & { event_key: string; receipt: CheckInReceipt })[]>(
    'SELECT event_key, receipt FROM reward_events WHERE user_id = CAST(? AS UNSIGNED) AND event_key BETWEEN ? AND ?',
    [userId, `checkin:${date(-6)}`, `checkin:${localDate}`],
  );
  const receipts = new Map(rows.map((row) => [row.event_key.slice('checkin:'.length), row.receipt]));
  const today = receipts.get(localDate);
  const streak = today?.streak ?? receipts.get(date(-1))?.streak ?? 0;
  const days = Array.from({ length: 7 }, (_, index) => {
    const key = date(index - 6);
    const receipt = receipts.get(key);
    return { date: key, claimed: receipt !== undefined, bonusPoints: receipt?.bonusPoints ?? 0 };
  });
  return {
    localDate, nextCheckInAt, balance: await rewardBalance(connection, userId),
    streak, claimedToday: today !== undefined,
    checkInPoints: today ? 0 : basePoints + streakBonus(streak + 1),
    hintCost, days, nextBonusDay: streak < 3 ? 3 : (Math.floor(streak / 7) + 1) * 7,
  };
}

export function getRewards(pool: Pool, userId: string) {
  return transact(pool, (connection) => readStatus(connection, userId, new Date()));
}

export function checkIn(pool: Pool, userId: string, localDate: string) {
  return transact(pool, async (connection) => {
    await lockRewardAccount(connection, userId);
    const now = new Date();
    const status = await readStatus(connection, userId, now);
    if (localDate !== status.localDate) return { stale: true as const, status };
    if (status.claimedToday) {
      const bonusPoints = status.days.at(-1)!.bonusPoints;
      return { stale: false as const, status, claim: { awarded: 0, basePoints, bonusPoints, alreadyClaimed: true } };
    }
    const streak = status.streak + 1;
    const bonusPoints = streakBonus(streak);
    const awarded = basePoints + bonusPoints;
    await connection.execute(
      'INSERT INTO reward_events (user_id, event_key, delta, receipt) VALUES (CAST(? AS UNSIGNED), ?, ?, ?)',
      [userId, `checkin:${localDate}`, awarded, JSON.stringify({ streak, bonusPoints })],
    );
    await markBadgeDirty(connection, userId);
    return { stale: false as const, status: await readStatus(connection, userId, now),
      claim: { awarded, basePoints, bonusPoints, alreadyClaimed: false } };
  });
}
