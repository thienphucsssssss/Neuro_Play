import type { Pool, PoolConnection, RowDataPacket, ResultSetHeader } from 'mysql2/promise';
import { transact } from '../config/transaction.ts';
import { awardDailyMission } from '../rewards/missions.ts';
import { lockRewardAccount } from '../rewards/store.ts';
import type { CaroComputer } from './computer.ts';
import { RankedRequestError } from './errors.ts';
import { calculateScore, caroCells, caroOutcome, generatePuzzle, isSolvedPuzzle, puzzleSize, slidePuzzle } from './rules.ts';
import type { Difficulty, RankedGame, RankedOutcome } from './rules.ts';

interface Progress extends RowDataPacket {
  gameId: number;
  difficulty: Difficulty;
  status: 'active' | 'completed' | 'abandoned';
  board: number[] | string;
  moveNo: number;
  lastCellIndex: number | null;
  computerCellIndex: number | null;
  elapsedSec: number;
  outcome: RankedOutcome | null;
  finishedSeconds: number | string | null;
}

interface Score extends RowDataPacket {
  score: number;
  durationSec: number;
}

export interface Move {
  sessionId: string;
  moveNo: number;
  cellIndex: number;
}

type Reader = Pool | PoolConnection;

function cells(progress: Progress): number[] {
  return typeof progress.board === 'string' ? JSON.parse(progress.board) as number[] : progress.board;
}

function moveCount(game: RankedGame, board: number[], moveNo: number) {
  return game === 'puzzle' ? moveNo : board.filter((cell) => cell !== 0).length;
}

function receipt(game: RankedGame, progress: Progress) {
  const board = cells(progress);
  return {
    moveNo: progress.moveNo,
    board,
    moveCount: moveCount(game, board, progress.moveNo),
    computerCellIndex: progress.computerCellIndex,
    elapsedSec: progress.elapsedSec,
    outcome: progress.outcome,
  };
}

export function startRanked(pool: Pool, userId: string, game: RankedGame, difficulty: Difficulty) {
  const board = game === 'puzzle' ? generatePuzzle(puzzleSize(difficulty)) : Array<number>(caroCells).fill(0);
  return transact(pool, async (connection) => {
    const [insert] = await connection.execute<ResultSetHeader>(
      `INSERT INTO game_sessions (user_id, game_id, difficulty)
       SELECT CAST(? AS UNSIGNED), id, ? FROM games WHERE code = ?`,
      [userId, difficulty, game],
    );
    if (insert.affectedRows !== 1) throw new Error('Ranked game catalog entry is missing.');
    const [[{ id: sessionId }]] = await connection.query<(RowDataPacket & { id: string })[]>(
      'SELECT CAST(LAST_INSERT_ID() AS CHAR) AS id',
    );
    await connection.execute(
      'INSERT INTO ranked_game_progress (session_id, board) VALUES (CAST(? AS UNSIGNED), ?)',
      [sessionId, JSON.stringify(board)],
    );
    return { sessionId, difficulty, board, elapsedSec: 0 };
  });
}

async function loadProgress(db: Reader, userId: string, game: RankedGame, sessionId: string, lock = false) {
  const [[progress]] = await db.execute<Progress[]>(
    `SELECT s.game_id AS gameId, s.difficulty, s.status, p.board, p.move_no AS moveNo,
            p.last_cell_index AS lastCellIndex, p.computer_cell_index AS computerCellIndex,
            p.elapsed_sec AS elapsedSec, p.outcome, UNIX_TIMESTAMP(p.resolved_at) AS finishedSeconds
     FROM game_sessions AS s JOIN ranked_game_progress AS p ON p.session_id = s.id
     WHERE s.id = CAST(? AS UNSIGNED) AND s.user_id = CAST(? AS UNSIGNED)
       AND s.game_id = (SELECT id FROM games WHERE code = ?)${lock ? ' FOR UPDATE' : ''}`,
    [sessionId, userId, game],
  );
  if (!progress) throw new RankedRequestError(404, 'Không tìm thấy ván xếp hạng.');
  return progress;
}

function isRetry(progress: Progress, move: Move) {
  if (progress.moveNo === move.moveNo && progress.lastCellIndex === move.cellIndex) return true;
  if (progress.status !== 'active' || progress.outcome !== null || move.moveNo !== progress.moveNo + 1) {
    throw new RankedRequestError(409, 'Ván đã kết thúc hoặc số thứ tự nước đi không hợp lệ.');
  }
  return false;
}

function illegalMove(): never {
  throw new RankedRequestError(422, 'Ô này không thể chơi ở nước hiện tại.');
}

export async function applyRankedMove(
  pool: Pool,
  userId: string,
  game: RankedGame,
  move: Move,
  computer: CaroComputer,
) {
  let caro: { board: number[]; response: number | null; outcome: RankedOutcome | null } | undefined;
  if (game === 'caro') {
    // Calculate against an immutable snapshot without holding a database lock.
    const snapshot = await loadProgress(pool, userId, game, move.sessionId);
    if (isRetry(snapshot, move)) return receipt(game, snapshot);
    const board = cells(snapshot).slice();
    if (board[move.cellIndex] !== 0) illegalMove();
    board[move.cellIndex] = 1;
    let outcome = caroOutcome(board, move.cellIndex, 1);
    let response = null;
    if (outcome === null) {
      response = await computer(board, snapshot.difficulty);
      if (response === null || !Number.isInteger(response) || board[response] !== 0) {
        throw new RankedRequestError(503, 'Máy chưa chọn được nước hợp lệ. Vui lòng thử lại.');
      }
      board[response] = 2;
      outcome = caroOutcome(board, response, 2);
    }
    caro = { board, response, outcome };
  }

  return transact(pool, async (connection) => {
    const progress = await loadProgress(connection, userId, game, move.sessionId, true);
    // A concurrent retry or another move may have finished while Caro was thinking.
    if (isRetry(progress, move)) return receipt(game, progress);
    const board = caro ? caro.board : slidePuzzle(cells(progress), move.cellIndex);
    if (!board) illegalMove();
    const outcome = caro ? caro.outcome : isSolvedPuzzle(board) ? 'solved' : null;

    if (caro) {
      await connection.execute(
        'INSERT INTO caro_turns (session_id, move_no, player_cell, computer_cell) VALUES (CAST(? AS UNSIGNED), ?, ?, ?)',
        [move.sessionId, move.moveNo, move.cellIndex, caro.response],
      );
    }
    await connection.execute(
      `UPDATE ranked_game_progress AS p JOIN game_sessions AS s ON s.id = p.session_id
       SET p.board = ?, p.move_no = ?, p.last_cell_index = ?, p.computer_cell_index = ?,
           p.elapsed_sec = GREATEST(0, TIMESTAMPDIFF(SECOND, s.started_at, CURRENT_TIMESTAMP(3))),
           p.outcome = ?, p.resolved_at = IF(? IS NULL, NULL, CURRENT_TIMESTAMP(3))
       WHERE p.session_id = CAST(? AS UNSIGNED)`,
      [JSON.stringify(board), move.moveNo, move.cellIndex, caro?.response ?? null, outcome, outcome, move.sessionId],
    );
    return receipt(game, await loadProgress(connection, userId, game, move.sessionId, true));
  });
}

export async function caroReplay(pool: Pool, userId: string, sessionId: string) {
  const progress = await loadProgress(pool, userId, 'caro', sessionId);
  if (progress.status === 'active') throw new RankedRequestError(409, 'Ván chưa lưu kết quả.');
  const missing = () => new RankedRequestError(404, 'Ván này chưa có đủ dữ liệu xem lại.');
  if (progress.status !== 'completed') throw missing();

  const [[score]] = await pool.execute<(Score & { finishedSeconds: number | string })[]>(
    `SELECT s.score, s.duration_sec AS durationSec, UNIX_TIMESTAMP(gs.finished_at) AS finishedSeconds
     FROM scores AS s JOIN game_sessions AS gs ON gs.id = s.session_id
     WHERE s.session_id = CAST(? AS UNSIGNED)`, [sessionId],
  );
  const [turns] = await pool.execute<(RowDataPacket & { move_no: number; player_cell: number; computer_cell: number | null })[]>(
    'SELECT move_no, player_cell, computer_cell FROM caro_turns WHERE session_id = CAST(? AS UNSIGNED) ORDER BY move_no',
    [sessionId],
  );
  if (!score || !turns.length || turns.length !== progress.moveNo) throw missing();

  const board = Array<number>(caroCells).fill(0);
  const moves: { cellIndex: number; mark: 'x' | 'o' }[] = [];
  let outcome: RankedOutcome | null = null;
  const place = (cellIndex: number, mark: 1 | 2) => {
    if (outcome !== null || board[cellIndex] !== 0) throw missing();
    board[cellIndex] = mark;
    moves.push({ cellIndex, mark: mark === 1 ? 'x' : 'o' });
    outcome = caroOutcome(board, cellIndex, mark);
  };
  for (const [index, turn] of turns.entries()) {
    if (turn.move_no !== index + 1) throw missing();
    place(turn.player_cell, 1);
    if (turn.computer_cell !== null) place(turn.computer_cell, 2);
    else if (outcome === null) throw missing();
  }
  const stored = cells(progress);
  if (outcome === null || outcome !== progress.outcome || board.some((cell, index) => cell !== stored[index])) throw missing();
  return { sessionId, difficulty: progress.difficulty, outcome, score: score.score, durationSec: score.durationSec,
    finishedAt: new Date(Number(score.finishedSeconds) * 1000).toISOString(), moves };
}

export function submitRanked(pool: Pool, userId: string, game: RankedGame, sessionId: string) {
  return transact(pool, async (connection) => {
    await lockRewardAccount(connection, userId);
    const progress = await loadProgress(connection, userId, game, sessionId, true);
    const { outcome, elapsedSec, difficulty } = progress;
    if (outcome === null || progress.finishedSeconds === null || progress.status === 'abandoned') {
      throw new RankedRequestError(409, 'Ván chưa đủ điều kiện lưu điểm.');
    }
    const count = moveCount(game, cells(progress), progress.moveNo);
    let score = calculateScore(game, difficulty, outcome, elapsedSec, count);
    let durationSec = elapsedSec;
    if (progress.status === 'completed') {
      const [[stored]] = await connection.execute<Score[]>(
        'SELECT score, duration_sec AS durationSec FROM scores WHERE session_id = CAST(? AS UNSIGNED)',
        [sessionId],
      );
      if (!stored) throw new Error('Completed ranked session has no stored score.');
      ({ score, durationSec } = stored);
    } else {
      await connection.execute(
        `INSERT INTO scores (session_id, user_id, game_id, difficulty, score, duration_sec, mistakes)
         VALUES (CAST(? AS UNSIGNED), CAST(? AS UNSIGNED), ?, ?, ?, ?, 0)`,
        [sessionId, userId, progress.gameId, difficulty, score, durationSec],
      );
      const [updated] = await connection.execute<ResultSetHeader>(
        `UPDATE game_sessions AS s JOIN ranked_game_progress AS p ON p.session_id = s.id
         SET s.status = 'completed', s.finished_at = p.resolved_at
         WHERE s.id = CAST(? AS UNSIGNED) AND s.status = 'active' AND p.resolved_at IS NOT NULL`,
        [sessionId],
      );
      if (updated.affectedRows !== 1) throw new Error('Failed to complete the ranked session.');
      await awardDailyMission(connection, userId, 'ranked', progress.finishedSeconds);
    }
    return { sessionId, game, difficulty, outcome, durationSec, score, moveCount: count };
  });
}
