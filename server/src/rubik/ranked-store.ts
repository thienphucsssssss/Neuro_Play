import type { Pool, PoolConnection, RowDataPacket } from 'mysql2/promise';
import { markBadgeDirty } from '../badges/dirty.ts';
import { transact } from '../config/transaction.ts';
import { RankedRequestError } from '../ranked/errors.ts';
import { lockRewardAccount } from '../rewards/store.ts';
import { CubeSolveError, type SolveCube } from './contracts.ts';
import { applyRankedTurn, rankedScramble, rubikScore, solvedFacelets, toCubeMove } from './ranked-rules.ts';

interface Round extends RowDataPacket {
  gameId: number;
  startedMs: string | number;
  status: 'active' | 'completed' | 'abandoned';
  facelets: string;
  moveNo: number;
  lastMove: string | null;
  hintMove: string | null;
  hintsUsed: number;
}
type Readable = Pool | PoolConnection;

async function load(db: Readable, userId: string, sessionId: string, lock = false) {
  const [[round]] = await db.execute<Round[]>(
    `SELECT s.game_id AS gameId, UNIX_TIMESTAMP(s.started_at) * 1000 AS startedMs, s.status,
            p.facelets, p.move_no AS moveNo, p.last_move AS lastMove,
            p.hint_move AS hintMove, p.hints_used AS hintsUsed
       FROM game_sessions AS s JOIN rubik_ranked_progress AS p ON p.session_id = s.id
      WHERE s.id = CAST(? AS UNSIGNED) AND s.user_id = CAST(? AS UNSIGNED)${lock ? ' FOR UPDATE' : ''}`,
    [sessionId, userId],
  );
  if (!round) throw new RankedRequestError(404, 'Không tìm thấy ván Rubik.');
  return round;
}

async function snapshot(db: Readable, sessionId: string, round: Round) {
  let result = null;
  if (round.status === 'completed') {
    const [[saved]] = await db.execute<(RowDataPacket & { score: number; durationSec: number })[]>(
      'SELECT score, duration_sec AS durationSec FROM scores WHERE session_id = CAST(? AS UNSIGNED)', [sessionId],
    );
    if (!saved) throw new Error('Completed Rubik session has no score');
    result = { score: saved.score, durationSec: saved.durationSec, moveCount: round.moveNo, hintsUsed: round.hintsUsed };
  }
  return {
    sessionId, facelets: round.facelets, moveNo: round.moveNo, hintsUsed: round.hintsUsed, hintMove: round.hintMove,
    startedAt: new Date(Number(round.startedMs)).toISOString(), serverNow: new Date().toISOString(), result,
  };
}

function stale() {
  return new RankedRequestError(409, 'Ván Rubik đã thay đổi. Hãy đồng bộ lại.');
}

export function startRankedCube(pool: Pool, userId: string) {
  const { facelets, notation } = rankedScramble();
  return transact(pool, async (db) => {
    await db.execute(
      `INSERT INTO game_sessions (user_id, game_id, difficulty, seed)
       VALUES (CAST(? AS UNSIGNED), (SELECT id FROM games WHERE code = 'rubik'), 'medium', ?)`,
      [userId, notation.join(' ')],
    );
    const [[{ id }]] = await db.query<(RowDataPacket & { id: string })[]>(
      'SELECT CAST(LAST_INSERT_ID() AS CHAR) AS id',
    );
    await db.execute('INSERT INTO rubik_ranked_progress (session_id, facelets) VALUES (CAST(? AS UNSIGNED), ?)', [id, facelets]);
    return snapshot(db, id, await load(db, userId, id));
  });
}

export async function readRankedCube(pool: Pool, userId: string, sessionId: string) {
  return snapshot(pool, sessionId, await load(pool, userId, sessionId));
}

export function moveRankedCube(pool: Pool, userId: string, sessionId: string, moveNo: number, notation: string) {
  const move = toCubeMove(notation);
  if (!move) throw new RankedRequestError(400, 'Nước Rubik không hợp lệ.');
  return transact(pool, async (db) => {
    await lockRewardAccount(db, userId);
    const round = await load(db, userId, sessionId, true);
    if (round.moveNo === moveNo && round.lastMove === notation) return snapshot(db, sessionId, round);
    if (round.status !== 'active' || round.moveNo + 1 !== moveNo) throw stale();

    const facelets = applyRankedTurn(round.facelets, move);
    await db.execute(
      `UPDATE rubik_ranked_progress SET facelets = ?, move_no = ?, last_move = ?, hint_move = NULL
        WHERE session_id = CAST(? AS UNSIGNED)`,
      [facelets, moveNo, notation, sessionId],
    );
    if (facelets === solvedFacelets) {
      await db.execute(
        `UPDATE game_sessions SET status = 'completed', finished_at = CURRENT_TIMESTAMP(3)
          WHERE id = CAST(? AS UNSIGNED)`, [sessionId],
      );
      const [[{ durationSec }]] = await db.execute<(RowDataPacket & { durationSec: number })[]>(
        'SELECT TIMESTAMPDIFF(SECOND, started_at, finished_at) AS durationSec FROM game_sessions WHERE id = CAST(? AS UNSIGNED)',
        [sessionId],
      );
      await db.execute(
        `INSERT INTO scores (session_id, user_id, game_id, difficulty, score, duration_sec, mistakes)
         VALUES (CAST(? AS UNSIGNED), CAST(? AS UNSIGNED), ?, 'medium', ?, ?, 0)`,
        [sessionId, userId, round.gameId, rubikScore(durationSec, moveNo, round.hintsUsed), durationSec],
      );
      await markBadgeDirty(db, userId);
    }
    return snapshot(db, sessionId, await load(db, userId, sessionId));
  });
}

export async function hintRankedCube(pool: Pool, userId: string, sessionId: string, moveNo: number, solve: SolveCube) {
  const before = await load(pool, userId, sessionId);
  if (before.status !== 'active' || before.moveNo !== moveNo) throw stale();
  if (before.hintMove) return snapshot(pool, sessionId, before);

  const { moves } = await solve(before.facelets);
  const [hint] = moves;
  if (!toCubeMove(hint)) throw new CubeSolveError('SOLVER_UNAVAILABLE', 'Bộ giải chưa trả được gợi ý hợp lệ.');

  return transact(pool, async (db) => {
    const round = await load(db, userId, sessionId, true);
    if (round.status !== 'active' || round.moveNo !== moveNo) throw stale();
    if (!round.hintMove) {
      await db.execute(
        `UPDATE rubik_ranked_progress SET hint_move = ?, hints_used = hints_used + 1
          WHERE session_id = CAST(? AS UNSIGNED)`, [hint, sessionId],
      );
      round.hintMove = hint;
      round.hintsUsed++;
    }
    return snapshot(db, sessionId, round);
  });
}
