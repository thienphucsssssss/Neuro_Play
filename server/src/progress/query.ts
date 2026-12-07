import type { Pool, RowDataPacket } from 'mysql2/promise';
import { transact } from '../config/transaction.ts';
import { chestPoints, missionPoints, missionXp, readMissionAwards } from '../rewards/missions.ts';
import { rewardDay } from '../rewards/store.ts';

const dayMs = 86_400_000;
const milestones = [
  { code: 'first-day', target: 1 },
  { code: 'streak-3', target: 3 },
  { code: 'streak-7', target: 7 },
] as const;

interface PracticeDay {
  day: number;
  sudoku: number;
  ranked: number;
}

interface PracticeDayRow extends PracticeDay, RowDataPacket {}

export function summarizePractice(days: readonly PracticeDay[], now: Date) {
  const localDate = rewardDay(now).date(0);
  const today = Date.parse(localDate) / dayMs;
  const weekday = new Date(today * dayMs).getUTCDay();
  const monday = today - (weekday + 6) % 7;
  const weekPlayedDates = days
    .filter(({ day }) => day >= monday && day <= today)
    .map(({ day }) => new Date(day * dayMs).toISOString().slice(0, 10));
  const current = days.find(row => row.day === today);
  const tasks = [
    { code: 'sudoku', completed: current?.sudoku ?? 0, target: 1 },
    { code: 'ranked', completed: current?.ranked ?? 0, target: 1 },
  ] as const;

  let previous = -Infinity;
  let run = 0;
  let longestStreak = 0;
  const earned = new Map<number, string>();
  for (const { day } of days) {
    run = day === previous + 1 ? run + 1 : 1;
    previous = day;
    longestStreak = Math.max(longestStreak, run);
    if (milestones.some(badge => badge.target === run) && !earned.has(run)) {
      earned.set(run, new Date(day * dayMs).toISOString().slice(0, 10));
    }
  }

  return {
    localDate,
    weekPlayedDates,
    tasks,
    streak: previous >= today - 1 ? run : 0,
    longestStreak,
    badges: milestones.map(({ code, target }) => ({
      code, target, progress: Math.min(longestStreak, target), earnedOn: earned.get(target) ?? null,
    })),
    syncedAt: now.toISOString(),
  };
}

export function getPracticeProgress(pool: Pool, userId: string) {
  return transact(pool, async (connection) => {
    const now = new Date();
    const [days] = await connection.execute<PracticeDayRow[]>(
      `SELECT FLOOR((UNIX_TIMESTAMP(s.finished_at) + 25200) / 86400) AS day,
              MAX(g.code = 'sudoku') AS sudoku,
              MAX(g.code IN ('puzzle', 'caro')) AS ranked
         FROM scores AS sc
         JOIN game_sessions AS s ON s.id = sc.session_id
         JOIN games AS g ON g.id = sc.game_id
        WHERE sc.user_id = CAST(? AS UNSIGNED) AND s.status = 'completed'
          AND UNIX_TIMESTAMP(s.finished_at) <= ?
          AND g.code IN ('sudoku', 'puzzle', 'caro')
        GROUP BY day ORDER BY day`,
      [userId, now.getTime() / 1000],
    );
    const summary = summarizePractice(days.map(({ day, sudoku, ranked }) => ({
      day: Number(day), sudoku: Number(sudoku), ranked: Number(ranked),
    })), now);
    const awards = await readMissionAwards(connection, userId, summary.localDate);
    return {
      ...summary,
      tasks: summary.tasks.map(task => ({
        ...task, rewardXp: missionXp, rewardPoints: missionPoints, rewarded: awards.rewarded[task.code],
      })),
      missionXp: awards.missionXp,
      chestPoints,
      chestAwarded: awards.chestAwarded,
    };
  });
}
