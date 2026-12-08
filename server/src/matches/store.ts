import { randomUUID } from 'node:crypto';
import type { Pool, PoolConnection, RowDataPacket } from 'mysql2/promise';
import { markBadgeDirty } from '../badges/dirty.ts';
import { readBadgeShowcases } from '../badges/showcase.ts';
import type { BadgeShowcaseEntry } from '../badges/showcase.ts';
import { transact } from '../config/transaction.ts';
import { caroCells, caroWins } from '../ranked/rules.ts';
import { generateSudoku, newSudokuSeed } from '../sudoku/generator.ts';
import type { SudokuDifficulty } from '../sudoku/generator.ts';
import { evaluateSudokuMove, sudokuScore } from '../sudoku/rules.ts';
import { caroWinningLine } from './caro.ts';

const inviteMs = 120_000;
const readyMs = 60_000;
const countdownMs = 3_000;
const playingMs = 1_200_000;
const reconnectMs = 45_000;

type Status = 'invited' | 'waiting' | 'countdown' | 'playing' | 'ended';
type Reason = 'declined' | 'cancelled' | 'invite_expired' | 'ready_expired' |
  'completed' | 'forfeit' | 'disconnected' | 'deadline' | 'no_contest';
type Outcome = 'win' | 'loss' | 'draw' | 'cancelled';
export type MatchCommand = 'accept' | 'decline' | 'cancel' | 'forfeit' |
  'join' | 'ready' | 'heartbeat' | 'finish' | 'move';
type Action = MatchCommand | 'read';
export type MatchGame = 'sudoku' | 'caro';
export interface MatchMove { moveNo: number; cellIndex: number; value: number }

interface CaroState extends RowDataPacket {
  board: string;
  moveNo: number;
  lastCell: number | null;
}

interface Match extends RowDataPacket {
  id: string;
  game: MatchGame;
  caro: CaroState | null;
  difficulty: SudokuDifficulty;
  seed: string;
  puzzle: string;
  status: Status;
  reason: Reason | null;
  revision: number;
  inviteUntil: number;
  readyUntil: number | null;
  startsAt: number | null;
  deadlineAt: number | null;
}

interface Player extends RowDataPacket {
  userId: string;
  username: string;
  displayName: string;
  role: 'host' | 'guest';
  board: string;
  ready: number;
  moveNo: number;
  mistakes: number;
  lastSeen: number | null;
  durationSec: number | null;
  score: number | null;
  showcase?: BadgeShowcaseEntry[];
}

interface Result extends RowDataPacket {
  userId: string;
  outcome: Outcome;
  durationSec: number | null;
  eloBefore: number;
  eloAfter: number;
}

export interface MatchSnapshot {
  id: string;
  difficulty: SudokuDifficulty;
  status: Status;
  reason: Reason | null;
  revision: number;
  serverNow: number;
  inviteUntil: number;
  readyUntil: number | null;
  startsAt: number | null;
  deadlineAt: number | null;
  puzzle: string | null;
  board: string | null;
  wrongCells: number[];
  moveNo: number;
  role: Player['role'];
  me: ReturnType<typeof playerView>;
  opponent: ReturnType<typeof playerView>;
  result: { outcome: Outcome; eloBefore: number; eloAfter: number } | null;
  game?: 'caro';
  turn?: Player['role'] | null;
  lastCell?: number | null;
  winningLine?: number[];
}

type MatchEvent = 'match:invite' | 'match:start' | 'match:progress' | 'match:result';
interface MatchUpdate { event: MatchEvent; userId: string; snapshot: MatchSnapshot }
type Publish = (updates: MatchUpdate[]) => void;
const orderIds = (a: string, b: string) => a.length - b.length || a.localeCompare(b);

export class MatchError extends Error {
  readonly status: number;

  constructor(status: number, message: string) {
    super(message);
    this.status = status;
  }
}

function playerView(player: Player, solution: number[], puzzle: string) {
  return {
    username: player.username,
    displayName: player.displayName,
    ready: Boolean(player.ready),
    correctCells: solution.reduce((count, digit, index) =>
      count + Number(puzzle[index] === '0' && player.board[index] === String(digit)), 0),
    durationSec: player.durationSec,
    mistakes: player.mistakes,
    score: player.score,
    showcase: player.showcase ?? [],
  };
}

function snapshot(match: Match, players: Player[], user: Player, results: Result[], now: number) {
  const hasStarted = match.deadlineAt !== null;
  const solution = hasStarted && match.game === 'sudoku' ? generateSudoku(match.seed, match.difficulty).solution : [];
  const result = results.find((entry) => entry.userId === user.userId);
  const common = {
    id: match.id, difficulty: match.difficulty, status: match.status, reason: match.reason,
    revision: match.revision, serverNow: now, inviteUntil: match.inviteUntil, readyUntil: match.readyUntil,
    startsAt: match.startsAt, deadlineAt: match.deadlineAt, role: user.role,
    me: playerView(user, solution, match.puzzle),
    opponent: playerView(players.find((player) => player !== user)!, solution, match.puzzle),
    result: result ? { outcome: result.outcome, eloBefore: result.eloBefore, eloAfter: result.eloAfter } : null,
  };
  if (match.caro !== null) {
    return {
      ...common,
      game: 'caro',
      puzzle: null,
      board: hasStarted || match.status === 'countdown' ? match.caro.board : null,
      moveNo: match.caro.moveNo,
      lastCell: match.caro.lastCell,
      wrongCells: [],
      turn: match.status === 'playing' ? caroTurn(match.caro.moveNo) : null,
      winningLine: match.reason === 'completed' && match.caro.lastCell !== null
        ? caroWinningLine(match.caro.board, match.caro.lastCell) : [],
    } satisfies MatchSnapshot;
  }
  return {
    ...common,
    puzzle: hasStarted ? match.puzzle : null,
    board: hasStarted ? user.board : null,
    moveNo: user.moveNo,
    wrongCells: solution.flatMap((value, index) =>
      user.board[index] !== '0' && user.board[index] !== String(value) ? [index] : []),
  } satisfies MatchSnapshot;
}

const caroTurn = (moveNo: number) => moveNo % 2 === 0 ? 'host' : 'guest';

async function lockMatch(db: PoolConnection, id: string) {
  const [[match]] = await db.execute<Match[]>(
    `SELECT id, game, difficulty, seed, puzzle, status, reason, revision,
      invite_until + 0e0 AS inviteUntil, ready_until + 0e0 AS readyUntil,
      starts_at + 0e0 AS startsAt, deadline_at + 0e0 AS deadlineAt
     FROM matches WHERE id = ? FOR UPDATE`, [id]);
  if (!match) throw new MatchError(404, 'Không tìm thấy trận thách đấu.');
  const [players] = await db.execute<Player[]>(
    `SELECT CAST(p.user_id AS CHAR) AS userId, u.username, u.display_name AS displayName,
      p.role, p.board, p.ready, p.move_no AS moveNo, p.mistakes, p.last_seen + 0e0 AS lastSeen,
      p.duration_sec AS durationSec, p.score
     FROM match_players p JOIN users u ON u.id = p.user_id WHERE p.match_id = ?
     ORDER BY p.role`, [id]);
  match.caro = null;
  if (match.game === 'caro') {
    const [[state]] = await db.execute<CaroState[]>(
      'SELECT board, move_no AS moveNo, last_cell AS lastCell FROM caro_match_state WHERE match_id = ? FOR UPDATE', [id]);
    if (!state) throw new Error('Missing Caro match state');
    match.caro = state;
  }
  return { match, players };
}

const playerIds = (players: Player[]) => players.map((player) => player.userId).sort(orderIds);

async function lockAccounts(db: PoolConnection, players: Player[]) {
  for (const id of playerIds(players)) {
    await db.execute('SELECT id FROM users WHERE id = CAST(? AS UNSIGNED) FOR UPDATE', [id]);
  }
}

async function lockRatings(db: PoolConnection, players: Player[], game: MatchGame, rated: boolean) {
  const ratings = new Map<string, number>();
  for (const id of playerIds(players)) {
    if (game === 'caro' && rated) {
      await db.execute(
        `INSERT INTO caro_ratings (user_id) VALUES (CAST(? AS UNSIGNED))
         ON DUPLICATE KEY UPDATE user_id = user_id`, [id]);
    }
    const [[row]] = await db.execute<(RowDataPacket & { elo: number })[]>(game === 'sudoku'
      ? 'SELECT elo FROM users WHERE id = CAST(? AS UNSIGNED) FOR UPDATE'
      : `SELECT elo FROM caro_ratings WHERE user_id = CAST(? AS UNSIGNED)${rated ? ' FOR UPDATE' : ''}`, [id]);
    ratings.set(id, row?.elo ?? 1000);
  }
  return ratings;
}

async function endMatch(db: PoolConnection, match: Match, players: Player[],
  now: number, reason: Reason, winner: string | null = null) {
  const [host, guest] = players;
  const rated = winner !== null || reason === 'completed';
  if (match.status !== 'invited') {
    if (rated) await lockAccounts(db, players);
    const ratings = await lockRatings(db, players, match.game, rated);
    const hostBefore = ratings.get(host.userId)!;
    const guestBefore = ratings.get(guest.userId)!;
    const score = winner === null ? 0.5 : Number(host.userId === winner);
    const expected = 1 / (1 + 10 ** ((guestBefore - hostBefore) / 400));
    const change = rated ? Math.round(32 * (score - expected)) : 0;
    for (const player of players) {
      const before = ratings.get(player.userId)!;
      const after = before + (player === host ? change : -change);
      const outcome: Outcome = !rated ? 'cancelled' :
        winner === null ? 'draw' : winner === player.userId ? 'win' : 'loss';
      if (rated) {
        await db.execute(match.game === 'sudoku'
          ? 'UPDATE users SET elo = ? WHERE id = CAST(? AS UNSIGNED)'
          : 'UPDATE caro_ratings SET elo = ?, rated_matches = rated_matches + 1 WHERE user_id = CAST(? AS UNSIGNED)',
        [after, player.userId]);
      }
      const duration = match.game === 'caro' && match.deadlineAt !== null
        ? Math.floor((now - match.startsAt!) / 1000) : player.durationSec;
      await db.execute(
        `INSERT INTO match_results (match_id, user_id, outcome, duration_sec, mistakes, score, elo_before, elo_after)
         VALUES (?, CAST(? AS UNSIGNED), ?, ?, ?, ?, ?, ?)`,
        [match.id, player.userId, outcome, duration, player.mistakes, player.score, before, after]);
    }
    if (rated) {
      for (const id of playerIds(players)) await markBadgeDirty(db, id);
    }
    await db.execute('DELETE FROM active_match_players WHERE match_id = ?', [match.id]);
  }
  match.status = 'ended';
  match.reason = reason;
  await db.execute('UPDATE matches SET ended_at = ?, winner_id = CAST(? AS UNSIGNED) WHERE id = ?', [now, winner, match.id]);
}

function winnerOfCompleted(players: Player[]) {
  const [host, guest] = players;
  const comparison = host.score! - guest.score! || guest.durationSec! - host.durationSec!;
  return comparison === 0 ? null : comparison > 0 ? host.userId : guest.userId;
}

export class MatchStore {
  publish: Publish = () => {};
  present = (_matchId: string, _userId: string) => false;

  private readonly pool: Pool;
  private readonly now: () => number;

  constructor(pool: Pool, now = Date.now) {
    this.pool = pool;
    this.now = now;
  }

  private async transaction<T>(operation: (db: PoolConnection) => Promise<T>): Promise<T> {
    for (let attempt = 0; ; attempt++) {
      try {
        return await transact(this.pool, operation);
      } catch (error) {
        if (attempt >= 2 || !(error instanceof Error) || !('code' in error) || error.code !== 'ER_LOCK_DEADLOCK') {
          throw error;
        }
      }
    }
  }

  async invite(userId: string, username: string, difficulty: SudokuDifficulty, requestId: string, game: MatchGame = 'sudoku') {
    const id = await this.transaction(async (db) => {
      await db.execute('SELECT id FROM users WHERE id = CAST(? AS UNSIGNED) FOR UPDATE', [userId]);
      const [[request]] = await db.execute<(RowDataPacket & { id: string; username: string; difficulty: SudokuDifficulty; game: MatchGame })[]>(
        `SELECT r.match_id AS id, u.username, m.difficulty, m.game FROM match_invite_requests r
         JOIN matches m ON m.id = r.match_id
         JOIN match_players p ON p.match_id = m.id AND p.role = 'guest'
         JOIN users u ON u.id = p.user_id
         WHERE r.host_id = CAST(? AS UNSIGNED) AND r.request_id = ?`, [userId, requestId]);
      if (request) {
        if (request.username !== username || request.difficulty !== difficulty || request.game !== game) {
          throw new MatchError(409, 'Mã lời mời đã được dùng cho một yêu cầu khác.');
        }
        return request.id;
      }
      const [[guest]] = await db.execute<(RowDataPacket & { id: string })[]>(
        'SELECT CAST(id AS CHAR) AS id FROM users WHERE username = ?', [username]);
      if (!guest) throw new MatchError(404, 'Không tìm thấy tài khoản được mời.');
      if (userId === guest.id) throw new MatchError(400, 'Hãy mời một tài khoản khác.');
      const now = this.now();
      const [pending] = await db.execute<(RowDataPacket & { id: string; guestId: string; difficulty: SudokuDifficulty; game: MatchGame })[]>(
        `SELECT m.id, CAST(g.user_id AS CHAR) AS guestId, m.difficulty, m.game
         FROM match_players p JOIN matches m ON m.id = p.match_id
         JOIN match_players g ON g.match_id = m.id AND g.role = 'guest'
         WHERE p.user_id = CAST(? AS UNSIGNED) AND p.role = 'host' AND m.status = 'invited' AND m.invite_until > ?`,
        [userId, now]);
      let id = pending.find((item) => item.guestId === guest.id && item.difficulty === difficulty && item.game === game)?.id;
      if (!id) {
        if (pending.length >= 5) throw new MatchError(409, 'Bạn đã có 5 lời mời đang chờ.');
        id = randomUUID();
        const seed = game === 'sudoku' ? newSudokuSeed() : '';
        const puzzle = game === 'sudoku' ? generateSudoku(seed, difficulty).puzzle.join('') : '0'.repeat(81);
        await db.execute(
          `INSERT INTO matches (id, game, difficulty, seed, puzzle, status, created_at, invite_until)
           VALUES (?, ?, ?, ?, ?, 'invited', ?, ?)`, [id, game, difficulty, seed, puzzle, now, now + inviteMs]);
        await db.execute(
          `INSERT INTO match_players (match_id, user_id, role, board)
           VALUES (?, CAST(? AS UNSIGNED), 'host', ?), (?, CAST(? AS UNSIGNED), 'guest', ?)`,
          [id, userId, puzzle, id, guest.id, puzzle]);
        if (game === 'caro') {
          await db.execute('INSERT INTO caro_match_state (match_id, board) VALUES (?, ?)', [id, '0'.repeat(caroCells)]);
        }
      }
      await db.execute(
        'INSERT INTO match_invite_requests (host_id, request_id, match_id) VALUES (CAST(? AS UNSIGNED), ?, ?)',
        [userId, requestId, id]);
      return id;
    });
    return this.run(id, userId, 'read', undefined, true);
  }

  async list(userId: string, game: MatchGame = 'sudoku') {
    const now = this.now();
    const [rows] = await this.pool.execute<(RowDataPacket & { id: string })[]>(
      `SELECT m.id FROM match_players p JOIN matches m ON m.id = p.match_id
       WHERE p.user_id = CAST(? AS UNSIGNED) AND m.game = ? AND (
          (m.status = 'invited' AND m.invite_until > ?) OR m.status IN ('waiting', 'countdown', 'playing')
          OR m.ended_at > ?)
       ORDER BY FIELD(m.status, 'playing', 'countdown', 'waiting', 'invited', 'ended'), m.created_at DESC LIMIT 40`,
      [userId, game, now, now - 86_400_000]);
    // Read snapshots sequentially on the same request to avoid exhausting the pool.
    const matches: MatchSnapshot[] = [];
    for (const { id } of rows) matches.push(await this.get(userId, id));
    return matches;
  }

  get(userId: string, id: string) { return this.run(id, userId, 'read'); }

  command(userId: string, id: string, command: MatchCommand, move?: MatchMove) {
    return this.run(id, userId, command, move);
  }

  async sweep() {
    const now = this.now();
    const [rows] = await this.pool.execute<(RowDataPacket & { id: string })[]>(
      `SELECT m.id FROM matches m
       WHERE (m.status = 'invited' AND m.invite_until <= ?)
          OR (m.status = 'waiting' AND m.ready_until <= ?)
          OR m.status = 'countdown'
          OR (m.status = 'playing' AND (m.deadline_at <= ? OR EXISTS (
            SELECT 1 FROM match_players p WHERE p.match_id = m.id AND p.duration_sec IS NULL AND p.last_seen <= ?
          )))`, [now, now, now, now - reconnectMs]);
    for (const { id } of rows) {
      await this.run(id, null, 'read').catch((error: unknown) => {
        if (!(error instanceof MatchError && error.status === 404)) console.error('Match deadline check failed.', error);
      });
    }
  }

  private async run(id: string, userId: string | null, action: Action, move?: MatchMove, announce = false) {
    const { response, updates, failure } = await this.transaction(async (db) => {
      const { match, players } = await lockMatch(db, id);
      const user = players.find((player) => player.userId === userId);
      if (userId !== null && !user) throw new MatchError(404, 'Không tìm thấy trận thách đấu.');
      const now = this.now();
      const previous = match.status;
      let changed = await this.advance(db, match, players, now);
      let failure: MatchError | undefined;
      if (user && action !== 'read') {
        try {
          changed = await this.apply(db, match, players, now, user, action, move) || changed;
        } catch (error) {
          if (!(error instanceof MatchError)) throw error;
          failure = error;
        }
      }
      if (changed) {
        match.revision++;
        await db.execute(
          `UPDATE matches SET status = ?, reason = ?, revision = ?, ready_until = ?, starts_at = ?, deadline_at = ? WHERE id = ?`,
          [match.status, match.reason, match.revision, match.readyUntil, match.startsAt, match.deadlineAt, id]);
      }
      const event: MatchEvent = match.status === 'ended' ? 'match:result' :
        match.status === 'playing' && previous !== 'playing' ? 'match:start' :
        match.status === 'invited' ? 'match:invite' : 'match:progress';
      const updates: MatchUpdate[] = [];
      let results: Result[] = [];
      if (match.status === 'ended' && (user || changed)) {
        [results] = await db.execute<Result[]>(
          `SELECT CAST(user_id AS CHAR) AS userId, outcome, duration_sec AS durationSec,
                  elo_before AS eloBefore, elo_after AS eloAfter
           FROM match_results WHERE match_id = ?`, [id]);
        if (match.caro !== null) {
          for (const player of players) {
            player.durationSec = results.find((entry) => entry.userId === player.userId)?.durationSec ?? null;
          }
        }
      }
      const shouldPublish = changed || (announce && match.status === 'invited');
      if (user || shouldPublish) {
        const showcases = await readBadgeShowcases(db, players.map(({ userId }) => userId));
        for (const player of players) player.showcase = showcases.get(player.userId);
      }
      if (shouldPublish) {
        for (const player of players) updates.push({
          event, userId: player.userId, snapshot: snapshot(match, players, player, results, now),
        });
      }
      return { response: user ? snapshot(match, players, user, results, now) : null, updates, failure };
    });
    if (updates.length) this.publish(updates);
    if (failure) throw failure;
    // Callers with an account have already passed the membership check.
    return response!;
  }

  private async advance(db: PoolConnection, match: Match, players: Player[], now: number) {
    if (match.status === 'invited' && now >= match.inviteUntil) {
      await endMatch(db, match, players, now, 'invite_expired');
      return true;
    }
    if (match.status === 'waiting' && now >= match.readyUntil!) {
      await endMatch(db, match, players, now, 'ready_expired');
      return true;
    }
    if (match.status === 'countdown' || match.status === 'waiting') {
      const absent = players.filter((player) => player.ready && !this.present(match.id, player.userId));
      if (absent.length) {
        if (now >= match.readyUntil!) {
          await endMatch(db, match, players, now, 'ready_expired');
          return true;
        }
        for (const player of absent) {
          player.ready = 0;
          await db.execute('UPDATE match_players SET ready = FALSE WHERE match_id = ? AND user_id = CAST(? AS UNSIGNED)',
            [match.id, player.userId]);
        }
        match.status = 'waiting';
        match.startsAt = null;
        return true;
      }
      if (match.status === 'countdown' && now >= match.startsAt!) {
        match.status = 'playing';
        match.deadlineAt = match.startsAt! + playingMs;
        for (const player of players) await this.touch(db, match, player, match.startsAt!);
        return true;
      }
      return false;
    }
    if (match.status !== 'playing') return false;
    const expired = players.filter((player) => player.durationSec === null && now >= player.lastSeen! + reconnectMs);
    if (expired.length === 2) {
      await endMatch(db, match, players, now, 'no_contest');
      return true;
    }
    if (expired.length === 1) {
      const opponent = players.find((player) => player !== expired[0])!;
      if (opponent.durationSec !== null || this.present(match.id, opponent.userId)) {
        await endMatch(db, match, players, now, 'disconnected', opponent.userId);
        return true;
      }
    }
    if (now >= match.deadlineAt!) {
      const finisher = players.find((player) => player.durationSec !== null);
      await endMatch(db, match, players, now, finisher ? 'deadline' : 'no_contest', finisher?.userId);
      return true;
    }
    return false;
  }

  private async touch(db: PoolConnection, match: Match, player: Player, now: number) {
    player.lastSeen = now;
    await db.execute('UPDATE match_players SET last_seen = ? WHERE match_id = ? AND user_id = CAST(? AS UNSIGNED)',
      [now, match.id, player.userId]);
  }

  private async apply(db: PoolConnection, match: Match, players: Player[], now: number,
    user: Player, action: MatchCommand, move?: MatchMove): Promise<boolean> {
    if (action === 'finish' && match.caro !== null) {
      throw new MatchError(409, 'Trận Cờ Caro kết thúc theo kết quả trên bàn cờ.');
    }
    if (action === 'move' && move && !validMove(match.game, move)) {
      throw new MatchError(400, 'Nước đi không hợp lệ.');
    }
    if (action === 'move' && move && move.moveNo <= (match.caro?.moveNo ?? user.moveNo)) {
      const [[receipt]] = await db.execute<(RowDataPacket & { cellIndex: number; value: number })[]>(
        `SELECT cell_index AS cellIndex, digit AS value FROM match_moves
         WHERE match_id = ? AND user_id = CAST(? AS UNSIGNED) AND move_no = ?`, [match.id, user.userId, move.moveNo]);
      if (receipt?.cellIndex === move.cellIndex && receipt.value === move.value) return false;
      throw new MatchError(409, 'Nước đi đã được xác nhận với nội dung khác.');
    }
    if (action === 'join' || action === 'heartbeat') {
      if (match.status === 'playing' && user.durationSec === null && now < user.lastSeen! + reconnectMs) {
        await this.touch(db, match, user, now);
      }
      return false;
    }
    if (action === 'finish' && user.durationSec !== null ||
        action === 'accept' && user.role === 'guest' && match.readyUntil !== null ||
        action === 'decline' && user.role === 'guest' && match.reason === 'declined' ||
        action === 'cancel' && user.role === 'host' && match.reason === 'cancelled' ||
        action === 'forfeit' && match.reason === 'forfeit') return false;

    if (action === 'accept' && user.role === 'guest' && match.status === 'invited') {
      await lockAccounts(db, players);
      const [occupied] = await db.execute<RowDataPacket[]>(
        'SELECT user_id FROM active_match_players WHERE user_id IN (CAST(? AS UNSIGNED), CAST(? AS UNSIGNED)) FOR UPDATE',
        players.map((player) => player.userId));
      if (occupied.length) throw new MatchError(409, 'Một người chơi đang có trận thách đấu khác.');
      await db.execute(
        `INSERT INTO active_match_players (user_id, match_id)
         SELECT user_id, match_id FROM match_players WHERE match_id = ?`, [match.id]);
      match.status = 'waiting';
      match.readyUntil = now + readyMs;
      return true;
    }
    if (match.status === 'invited' &&
        ((action === 'decline' && user.role === 'guest') || (action === 'cancel' && user.role === 'host'))) {
      await endMatch(db, match, players, now, action === 'decline' ? 'declined' : 'cancelled');
      return true;
    }
    if (action === 'ready' && user.ready && (match.status === 'waiting' || match.status === 'countdown')) return false;
    if (action === 'ready' && match.status === 'waiting' && this.present(match.id, user.userId)) {
      user.ready = 1;
      await db.execute('UPDATE match_players SET ready = TRUE WHERE match_id = ? AND user_id = CAST(? AS UNSIGNED)',
        [match.id, user.userId]);
      if (players.every((player) => player.ready && this.present(match.id, player.userId))) {
        match.status = 'countdown';
        match.startsAt = now + countdownMs;
      }
      return true;
    }
    if (match.status === 'playing' && user.durationSec === null && now < user.lastSeen! + reconnectMs) {
      if (action === 'forfeit') {
        await endMatch(db, match, players, now, 'forfeit', players.find((player) => player !== user)!.userId);
        return true;
      }
      if (action === 'move' && move) {
        return match.caro === null
          ? this.move(db, match, players, user, move, now)
          : this.moveCaro(db, match, match.caro, players, user, move, now);
      }
    }
    throw new MatchError(409, 'Không thể thực hiện thao tác ở trạng thái trận hiện tại.');
  }

  private async move(db: PoolConnection, match: Match, players: Player[], user: Player, move: MatchMove, now: number) {
    const { moveNo, cellIndex, value } = move;
    if (moveNo !== user.moveNo + 1) throw new MatchError(409, 'Số thứ tự nước đi không hợp lệ.');
    if (match.puzzle[cellIndex] !== '0') throw new MatchError(400, 'Không thể sửa ô cho sẵn.');
    const { solution } = generateSudoku(match.seed, match.difficulty);
    const { board, mistake } = evaluateSudokuMove(user.board, solution, cellIndex, value);
    user.board = board;
    user.moveNo = moveNo;
    user.mistakes += mistake;
    user.lastSeen = now;
    if (board === solution.join('')) {
      user.durationSec = Math.floor((now - match.startsAt!) / 1000);
      user.score = sudokuScore(match.difficulty, user.durationSec, user.mistakes);
    }
    await db.execute(
      `UPDATE match_players SET board = ?, move_no = ?, mistakes = ?, last_seen = ?, duration_sec = ?, score = ?
       WHERE match_id = ? AND user_id = CAST(? AS UNSIGNED)`,
      [board, moveNo, user.mistakes, now, user.durationSec, user.score, match.id, user.userId]);
    await db.execute(
      `INSERT INTO match_moves (match_id, user_id, move_no, cell_index, digit) VALUES (?, CAST(? AS UNSIGNED), ?, ?, ?)`,
      [match.id, user.userId, moveNo, cellIndex, value]);
    if (players.every((player) => player.durationSec !== null)) {
      await endMatch(db, match, players, now, 'completed', winnerOfCompleted(players));
    }
    return true;
  }

  private async moveCaro(db: PoolConnection, match: Match, state: CaroState, players: Player[],
    user: Player, move: MatchMove, now: number) {
    const { moveNo, cellIndex, value } = move;
    if (moveNo !== state.moveNo + 1) throw new MatchError(409, 'Số thứ tự nước đi không hợp lệ.');
    if (user.role !== caroTurn(state.moveNo)) throw new MatchError(409, 'Chưa đến lượt của bạn.');
    const mark = user.role === 'host' ? 1 : 2;
    if (value !== mark) throw new MatchError(400, 'Quân cờ không hợp lệ.');
    if (state.board[cellIndex] !== '0') throw new MatchError(409, 'Ô này đã có quân cờ.');

    state.board = state.board.slice(0, cellIndex) + mark + state.board.slice(cellIndex + 1);
    state.moveNo = moveNo;
    state.lastCell = cellIndex;
    await db.execute('UPDATE caro_match_state SET board = ?, move_no = ?, last_cell = ? WHERE match_id = ?',
      [state.board, moveNo, cellIndex, match.id]);
    await db.execute('INSERT INTO match_moves (match_id, user_id, move_no, cell_index, digit) VALUES (?, CAST(? AS UNSIGNED), ?, ?, ?)',
      [match.id, user.userId, moveNo, cellIndex, mark]);
    await this.touch(db, match, user, now);
    const won = caroWins(Array.from(state.board, Number), cellIndex, mark);
    if (won || moveNo === caroCells) {
      await endMatch(db, match, players, now, 'completed', won ? user.userId : null);
    }
    return true;
  }
}

function validMove(game: MatchGame, { moveNo, cellIndex, value }: MatchMove) {
  const caro = game === 'caro';
  return Number.isInteger(moveNo) && moveNo > 0 && moveNo <= (caro ? caroCells : 0xffff_ffff) &&
    Number.isInteger(cellIndex) && cellIndex >= 0 && cellIndex < (caro ? caroCells : 81) &&
    Number.isInteger(value) && (caro ? value === 1 || value === 2 : value >= 0 && value <= 9);
}
