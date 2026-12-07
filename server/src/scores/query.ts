import type { Pool, RowDataPacket } from 'mysql2/promise';
import type { Difficulty, ScoreGame, RankedOutcome } from '../ranked/rules.ts';

export const scorePageSize = 20;
export type Period = 'week' | 'month' | 'all';

interface Candidate extends RowDataPacket {
  userId: string;
  displayName: string;
  avatarUrl: string | null;
  sharedRank: number | string;
  previousRank: number | string | null;
  position: number | string;
  tied: number | string;
  score: number;
  durationSec: number;
}

interface HistoryRow extends RowDataPacket {
  sessionId: string;
  game: ScoreGame;
  difficulty: Difficulty;
  score: number;
  durationSec: number;
  mistakes: number;
  moveCount: number | string | null;
  outcome: RankedOutcome;
  finishedSeconds: number | string;
  replayAvailable: number | null;
}

export function periodStart(period: Period, asOf: number): number | null {
  if (period === 'all') return null;
  const vietnamOffset = 7 * 60 * 60 * 1000;
  const local = new Date(asOf + vietnamOffset);
  const day = period === 'month' ? 1 : local.getUTCDate() - (local.getUTCDay() + 6) % 7;
  return Date.UTC(local.getUTCFullYear(), local.getUTCMonth(), day) - vietnamOffset;
}

export async function leaderboard(
  pool: Pool,
  userId: string,
  filter: { game: ScoreGame; difficulty: Difficulty; period: Period; page: number; asOf: number; friends: readonly string[] | null },
) {
  const { game, difficulty, period, page, asOf, friends } = filter;
  const from = periodStart(period, asOf);
  // Only global membership can be reconstructed at the start of the week.
  const previousCutoff = period === 'week' && friends === null ? from : null;
  const earliest = previousCutoff === null ? from : previousCutoff - 7 * 86400000;
  const offset = (page - 1) * scorePageSize;
  const timeOnly = game === 'rubik';
  const metric = timeOnly ? 'duration_sec ASC' : 'score DESC, duration_sec ASC';
  const tieGroup = timeOnly ? 'duration_sec' : 'score, duration_sec';
  const order = `${metric}, finished_at ASC, session_id ASC`;

  const [data] = await pool.execute<Candidate[]>(
    `WITH eligible AS (
       SELECT p.user_id, p.score, p.duration_sec, g.finished_at, p.session_id,
              ${previousCutoff === null ? '0' : 'g.finished_at < FROM_UNIXTIME(?)'} AS previous_week
       FROM scores AS p JOIN game_sessions AS g ON g.id = p.session_id
       LEFT JOIN ranked_game_progress AS r ON r.session_id = p.session_id
       WHERE p.game_id = (SELECT id FROM games WHERE code = ?) AND p.difficulty = ?
         AND g.status = 'completed' AND g.finished_at <= FROM_UNIXTIME(?)
         AND p.created_at <= FROM_UNIXTIME(?)
         AND (? <> 'caro' OR r.outcome = 'win')
         ${earliest === null ? '' : 'AND g.finished_at >= FROM_UNIXTIME(?)'}
         ${previousCutoff === null ? '' : 'AND (g.finished_at >= FROM_UNIXTIME(?) OR p.created_at < FROM_UNIXTIME(?))'}
         ${friends === null ? '' : "AND p.user_id IN (SELECT cohort.id FROM JSON_TABLE(?, '$[*]' COLUMNS (id BIGINT UNSIGNED PATH '$')) AS cohort)"}
     ), best AS (
       SELECT user_id, score, duration_sec, finished_at, session_id, previous_week,
              ROW_NUMBER() OVER (PARTITION BY previous_week, user_id ORDER BY ${order}) AS best_per_user
       FROM eligible
     ), ranked AS (
       SELECT user_id, score, duration_sec, previous_week,
              RANK() OVER (PARTITION BY previous_week ORDER BY ${metric}) AS shared_rank,
              COUNT(*) OVER (PARTITION BY previous_week, ${tieGroup}) AS tied,
              ROW_NUMBER() OVER (PARTITION BY previous_week ORDER BY ${order}) AS position
       FROM best WHERE best_per_user = 1
     )
     SELECT CAST(r.user_id AS CHAR) AS userId, u.display_name AS displayName,
            u.avatar_url AS avatarUrl, r.shared_rank AS sharedRank, r.position, r.tied,
            r.score, r.duration_sec AS durationSec,
            ${previousCutoff === null ? 'NULL' : 'prior.shared_rank'} AS previousRank
     FROM ranked AS r JOIN users AS u ON u.id = r.user_id
     ${previousCutoff === null ? '' : 'LEFT JOIN ranked AS prior ON prior.previous_week = 1 AND prior.user_id = r.user_id'}
     WHERE r.previous_week = 0 AND ((r.position > ? AND r.position <= ?) OR r.user_id = CAST(? AS UNSIGNED)
       OR r.position = (SELECT own.shared_rank - 1 FROM ranked AS own
         WHERE own.previous_week = 0 AND own.user_id = CAST(? AS UNSIGNED)))
     ORDER BY r.position`,
    [...(previousCutoff === null ? [] : [previousCutoff / 1000]),
      game, difficulty, asOf / 1000, asOf / 1000, game,
      ...(earliest === null ? [] : [earliest / 1000]),
      ...(previousCutoff === null ? [] : [previousCutoff / 1000, previousCutoff / 1000]),
      ...(friends === null ? [] : [JSON.stringify([userId, ...friends])]),
      offset, offset + scorePageSize + 1, userId, userId],
  );
  const rows = data.map(({ userId: rowUserId, displayName, avatarUrl, sharedRank, previousRank, position, tied, score, durationSec }) => {
    const rank = Number(sharedRank);
    const prior = previousRank === null ? null : Number(previousRank);
    return {
      position: Number(position),
      entry: { userId: rowUserId, displayName, avatarUrl, rank, score, durationSec,
        mine: rowUserId === userId, tied: Number(tied) > 1, previousRank: prior,
        rankDelta: prior === null ? null : prior - rank },
    };
  });
  const me = rows.find(({ entry }) => entry.mine)?.entry ?? null;
  return {
    entries: rows.filter(({ position }) => position > offset && position <= offset + scorePageSize).map(({ entry }) => entry),
    me,
    ahead: me === null ? null : rows.find(({ position }) => position === me.rank - 1)?.entry ?? null,
    nextPage: rows.some(({ position }) => position === offset + scorePageSize + 1) ? page + 1 : null,
    asOf,
    ...(friends === null ? {} : { friendsCount: friends.length }),
  };
}

export async function scoreHistory(pool: Pool, userId: string, game: ScoreGame | null, page: number,
  options: { difficulty?: Difficulty; sort?: 'recent' | 'highScore' } = {},
) {
  const offset = (page - 1) * scorePageSize;
  const [rows] = await pool.query<HistoryRow[]>(
    `SELECT CAST(s.session_id AS CHAR) AS sessionId, g.code AS game, s.difficulty,
            s.score, s.duration_sec AS durationSec, s.mistakes,
            COALESCE(r.outcome, 'solved') AS outcome, UNIX_TIMESTAMP(gs.finished_at) AS finishedSeconds,
            CASE g.code WHEN 'rubik' THEN rubik.move_no
                        WHEN 'puzzle' THEN r.move_no
                        WHEN 'caro' THEN 2 * r.move_no - IF(r.computer_cell_index IS NULL, 1, 0)
                        ELSE NULL END AS moveCount,
            CASE WHEN g.code = 'caro' THEN (
              SELECT COUNT(*) = r.move_no AND MIN(t.move_no) = 1 AND MAX(t.move_no) = r.move_no
              FROM caro_turns AS t WHERE t.session_id = s.session_id
            ) ELSE NULL END AS replayAvailable
     FROM scores AS s JOIN game_sessions AS gs ON gs.id = s.session_id
     JOIN games AS g ON g.id = s.game_id
     LEFT JOIN ranked_game_progress AS r ON r.session_id = s.session_id
     LEFT JOIN rubik_ranked_progress AS rubik ON rubik.session_id = s.session_id
     WHERE s.user_id = CAST(? AS UNSIGNED) AND g.code IN ('sudoku','puzzle','caro','rubik')
       AND gs.status = 'completed' ${game === null ? '' : 'AND g.code = ?'}
       ${options.difficulty === undefined ? '' : 'AND s.difficulty = ?'}
     ORDER BY ${options.sort === 'highScore' ? 's.score DESC, ' : ''}gs.finished_at DESC, s.session_id DESC
     LIMIT ${scorePageSize + 1} OFFSET ?`,
    [userId, ...(game === null ? [] : [game]), ...(options.difficulty === undefined ? [] : [options.difficulty]), offset],
  );
  interface Stats extends RowDataPacket {
    game: ScoreGame;
    played: number | string;
    bestScore: number | null;
    bestDurationSec: number | null;
    wins: number | string;
    totalScore: number | string;
    latestDifficulty: Difficulty | null;
  }
  const [stats] = await pool.execute<Stats[]>(
    `WITH saved AS (
       SELECT s.session_id, s.game_id, s.score, s.duration_sec, s.difficulty,
              ROW_NUMBER() OVER (PARTITION BY s.game_id
                ORDER BY gs.finished_at DESC, s.session_id DESC) AS recency
       FROM scores AS s JOIN game_sessions AS gs ON gs.id = s.session_id
       WHERE s.user_id = CAST(? AS UNSIGNED) AND gs.status = 'completed'
     )
     SELECT g.code AS game, COUNT(s.session_id) AS played, MAX(s.score) AS bestScore,
            CASE WHEN g.code = 'rubik' THEN MIN(s.duration_sec) END AS bestDurationSec,
            COALESCE(SUM(r.outcome = 'win'), 0) AS wins,
            COALESCE(SUM(s.score), 0) AS totalScore,
            MAX(CASE WHEN s.recency = 1 THEN CAST(s.difficulty AS CHAR) END) AS latestDifficulty
     FROM games AS g LEFT JOIN saved AS s ON s.game_id = g.id
     LEFT JOIN ranked_game_progress AS r ON r.session_id = s.session_id
     WHERE g.code IN ('sudoku','puzzle','caro','rubik')
     GROUP BY g.id, g.code ORDER BY g.id`,
    [userId],
  );
  return {
    entries: rows.slice(0, scorePageSize).map((row) => {
      const { finishedSeconds, moveCount, replayAvailable, ...entry } = row;
      return { ...entry, moveCount: moveCount === null ? null : Number(moveCount),
        ...(entry.game === 'caro' ? { replayAvailable: Boolean(replayAvailable) } : {}),
        finishedAt: new Date(Number(finishedSeconds) * 1000).toISOString() };
    }),
    stats: stats.map(({ game, played, bestScore, bestDurationSec, wins, totalScore, latestDifficulty }) =>
      ({ game, played: Number(played), bestScore, wins: Number(wins), totalScore: Number(totalScore), latestDifficulty,
        ...(game === 'rubik' ? { bestDurationSec } : {}) })),
    nextPage: rows.length > scorePageSize ? page + 1 : null,
  };
}
