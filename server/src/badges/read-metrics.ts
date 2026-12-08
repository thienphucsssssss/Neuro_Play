import type { PoolConnection, RowDataPacket } from 'mysql2/promise';
import { puzzleSize } from '../ranked/rules.ts';
import type { Difficulty, RankedOutcome, ScoreGame } from '../ranked/rules.ts';
import { badgeSpeedStandards } from './speed-standards.ts';
import { evaluateWeeklyGoals } from './weekly-goal.ts';
import type { WeeklyGoalEvent } from './weekly-goal.ts';

type SourceTime = number | string;

interface GameRow extends RowDataPacket {
  id: string;
  game: ScoreGame;
  difficulty: Difficulty;
  score: number | null;
  durationSec: number | null;
  mistakes: number | null;
  finishedAt: SourceTime | null;
  confirmedAt: SourceTime;
  outcome: RankedOutcome | null;
  puzzleCells?: number | null;
  eloBefore?: number;
  eloAfter?: number;
}

type Evidence =
  | { type: 'game'; key: string; at: number; row: GameRow; multiplayer: boolean }
  | { type: 'checkin'; key: string; at: number; streak: number }
  | { type: 'mission' | 'friend'; key: string; at: number }
  | WeeklyGoalEvent;

const compareKeys = new Intl.Collator('en', { numeric: true }).compare;
const vietnamOffset = 7 * 3_600_000;

export async function readBadgeEvidence(connection: PoolConnection, userId: string, asOf: number) {
  const [games] = await connection.execute<GameRow[]>(
    `SELECT CAST(s.session_id AS CHAR) AS id, g.code AS game, s.difficulty, s.score,
            s.duration_sec AS durationSec, IF(g.code = 'sudoku', s.mistakes, NULL) AS mistakes,
            UNIX_TIMESTAMP(gs.finished_at) * 1000 AS finishedAt,
            GREATEST(UNIX_TIMESTAMP(s.created_at),
              COALESCE(UNIX_TIMESTAMP(gs.finished_at), 0)) * 1000 AS confirmedAt,
            r.outcome, IF(g.code = 'puzzle', JSON_LENGTH(r.board), NULL) AS puzzleCells
     FROM scores s JOIN game_sessions gs ON gs.id = s.session_id
     JOIN games g ON g.id = s.game_id
     LEFT JOIN ranked_game_progress r ON r.session_id = s.session_id
     WHERE s.user_id = CAST(? AS UNSIGNED) AND gs.status = 'completed'
       AND g.code IN ('sudoku', 'rubik', 'puzzle', 'caro')`, [userId],
  );
  const [matches] = await connection.execute<GameRow[]>(
    `SELECT m.id, m.game, m.difficulty, r.score, r.duration_sec AS durationSec,
            IF(m.game = 'sudoku', r.mistakes, NULL) AS mistakes,
            CASE WHEN m.game = 'sudoku' THEN COALESCE(
              p.last_seen, m.starts_at + r.duration_sec * 1000, m.ended_at)
              ELSE m.ended_at END AS finishedAt,
            m.ended_at AS confirmedAt, r.outcome,
            r.elo_before AS eloBefore, r.elo_after AS eloAfter
     FROM match_players p JOIN match_results r ON r.match_id = p.match_id AND r.user_id = p.user_id
     JOIN matches m ON m.id = r.match_id
     WHERE p.user_id = CAST(? AS UNSIGNED) AND m.status = 'ended' AND m.ended_at IS NOT NULL
       AND m.reason IN ('completed', 'forfeit', 'disconnected', 'deadline')
       AND r.outcome IN ('win', 'loss', 'draw')
       AND (m.game = 'caro' OR (r.duration_sec IS NOT NULL AND r.score IS NOT NULL))`, [userId],
  );
  const [rewards] = await connection.execute<(RowDataPacket & {
    eventKey: string; eventAt: SourceTime; streak: SourceTime | null;
  })[]>(
    `SELECT event_key AS eventKey, UNIX_TIMESTAMP(created_at) * 1000 AS eventAt,
            JSON_UNQUOTE(JSON_EXTRACT(receipt, '$.streak')) AS streak
     FROM reward_events WHERE user_id = CAST(? AS UNSIGNED)
       AND (event_key LIKE 'checkin:%' OR event_key LIKE 'mission:%:sudoku'
         OR event_key LIKE 'mission:%:ranked')`, [userId],
  );
  const [friends] = await connection.execute<(RowDataPacket & { id: string; eventAt: SourceTime })[]>(
    `SELECT CAST(friend_user_id AS CHAR) AS id, UNIX_TIMESTAMP(first_accepted_at) * 1000 AS eventAt
     FROM badge_friend_history WHERE user_id = CAST(? AS UNSIGNED)`, [userId],
  );
  const [goals] = await connection.execute<(RowDataPacket & { goal: number; changedAt: SourceTime })[]>(
    `SELECT goal, UNIX_TIMESTAMP(changed_at) * 1000 AS changedAt FROM badge_weekly_goal_history
     WHERE user_id = CAST(? AS UNSIGNED) ORDER BY changed_at, id`, [userId],
  );
  const soloRounds = games.map((row) => ({
    type: 'game' as const, key: `score:${row.id}`, at: Number(row.confirmedAt), row, multiplayer: false,
  }));
  const { events, nextCutoff } = evaluateWeeklyGoals(
    soloRounds, goals.map(({ goal, changedAt }) => ({ goal, at: Number(changedAt) })), asOf,
  );
  const evidence: Evidence[] = [
    ...soloRounds,
    ...events,
    ...matches.map((row): Evidence => ({ type: 'game', key: `match:${row.id}`, at: Number(row.confirmedAt), row, multiplayer: true })),
    ...friends.map(({ id, eventAt }): Evidence => ({ type: 'friend', key: `friend:${id}`, at: Number(eventAt) })),
  ];
  for (const { eventKey: key, eventAt, streak } of rewards) {
    if (/^checkin:\d{4}-\d{2}-\d{2}$/.test(key)) {
      evidence.push({ type: 'checkin', key, at: Number(eventAt), streak: Number(streak) || 0 });
    } else if (/^mission:\d{4}-\d{2}-\d{2}:(sudoku|ranked)$/.test(key)) {
      evidence.push({ type: 'mission', key, at: Number(eventAt) });
    }
  }
  evidence.sort((a, b) => a.at - b.at || compareKeys(a.key, b.key));
  return { evidence, nextCutoff };
}

// Replay confirmed evidence in order so a delayed synchronization keeps the milestone
// for each original event, even when several events were waiting on the same account.
export function createBadgeMetrics() {
  const values = {
    never_tired: 0, enduring_flame: 0, comeback: 0, quest_warrior: 0, weekly_goal: 0, sunrise: 0,
    lightning: 0, flawless: 0, eagle_eye: 0, point_collector: 0, summit: 0, all_rounder: 0,
    sudoku_master: 0, sudoku_easy: 0, sudoku_medium: 0, sudoku_hard: 0, sudoku_speed: 0, sudoku_clean: 0,
    rubik_master: 0, rubik_speed: 0, rubik_record: null as number | null, rubik_marathon: 0, rubik_daily: 0,
    puzzle_master: 0, puzzle_4x4: 0, puzzle_fast: 0, puzzle_score: 0, puzzle_daily: 0,
    caro_god: 0, caro_elo: 0, caro_streak: 0, caro_bot: 0, caro_pvp: 0, caro_veteran: 0,
    friend_circle: 0,
  };
  const playedDays = new Set<string>();
  const sunriseDays = new Set<string>();
  const rubikDays = new Set<string>();
  const puzzleDays = new Set<string>();
  const checkInRuns = new Map<number, number>();
  const games = { sudoku: 0, rubik: 0, puzzle: 0, caro: 0 };
  let totalSeconds = 0;
  let rubikSeconds = 0;
  let caroWinsInRow = 0;

  function recordGame(row: GameRow, multiplayer: boolean) {
    const { game, difficulty, durationSec, mistakes, outcome, score } = row;
    const duration = durationSec ?? 0;
    totalSeconds += duration;
    values.never_tired = Math.floor(totalSeconds / 60);
    values.point_collector += score ?? 0;
    values.eagle_eye = Math.max(values.eagle_eye, score ?? 0);
    if (++games[game] === 10) values.all_rounder++;
    const standard = game === 'sudoku' ? badgeSpeedStandards.sudoku[difficulty] : badgeSpeedStandards[game];
    const fast = standard !== null && duration > 0 && duration < standard;
    if (fast) values.lightning++;

    let day: string | null = null;
    if (row.finishedAt !== null) {
      const vietnamTime = new Date(Number(row.finishedAt) + vietnamOffset);
      day = vietnamTime.toISOString().slice(0, 10);
      playedDays.add(day);
      const hour = vietnamTime.getUTCHours();
      if (hour >= 5 && hour < 9) sunriseDays.add(day);
      values.comeback = playedDays.size;
      values.sunrise = sunriseDays.size;
    }

    if (game === 'sudoku') {
      values.sudoku_master++;
      values[`sudoku_${difficulty}`]++;
      if (fast) values.sudoku_speed++;
      if (difficulty === 'hard') values.summit++;
      if (mistakes === 0) {
        values.sudoku_clean++;
        values.flawless++;
      }
    } else if (game === 'rubik') {
      values.rubik_master++;
      if (fast) values.rubik_speed++;
      if (duration > 0) {
        values.rubik_record = Math.min(values.rubik_record ?? duration, duration);
      }
      rubikSeconds += duration;
      values.rubik_marathon = Math.floor(rubikSeconds / 60);
      if (day !== null) rubikDays.add(day);
      values.rubik_daily = rubikDays.size;
    } else if (game === 'puzzle') {
      values.puzzle_master++;
      if ((row.puzzleCells ?? puzzleSize(difficulty) ** 2) === 16) {
        values.puzzle_4x4++;
        values.summit++;
      }
      if (fast) values.puzzle_fast++;
      values.puzzle_score = Math.max(values.puzzle_score, score ?? 0);
      if (day !== null) puzzleDays.add(day);
      values.puzzle_daily = puzzleDays.size;
    } else {
      if (multiplayer) values.caro_elo = Math.max(values.caro_elo, row.eloBefore ?? 0, row.eloAfter ?? 0);
      if (!multiplayer && difficulty === 'hard' && outcome !== null && outcome !== 'solved') values.summit++;
      if (outcome === 'win') {
        values.caro_god++;
        if (multiplayer) values.caro_pvp++;
        else values.caro_bot++;
        values.caro_streak = Math.max(values.caro_streak, ++caroWinsInRow);
      } else {
        caroWinsInRow = 0;
      }
      if (outcome === 'win' || outcome === 'loss') values.caro_veteran++;
    }
  }

  function apply(event: Evidence) {
    switch (event.type) {
      case 'game':
        recordGame(event.row, event.multiplayer);
        break;
      case 'checkin': {
        const day = Date.parse(event.key.slice('checkin:'.length)) / 86_400_000;
        const before = checkInRuns.get(day - 1) ?? 0;
        const after = checkInRuns.get(day + 1) ?? 0;
        const length = before + after + 1;
        checkInRuns.set(day - before, length);
        checkInRuns.set(day + after, length);
        values.enduring_flame = Math.max(values.enduring_flame, length, event.streak);
        break;
      }
      case 'mission':
        values.quest_warrior++;
        break;
      case 'weeklyGoal':
        values.weekly_goal++;
        break;
      case 'friend':
        values.friend_circle++;
        break;
    }
  }

  function value(metricKey: string): number | null {
    if (!Object.hasOwn(values, metricKey)) throw new Error(`Missing badge evidence for ${metricKey}`);
    return values[metricKey as keyof typeof values];
  }

  return { apply, value };
}
