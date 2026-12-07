import { randomInt } from 'node:crypto';

export type RankedGame = 'puzzle' | 'caro';
export type ScoreGame = RankedGame | 'sudoku' | 'rubik';
export type Difficulty = 'easy' | 'medium' | 'hard';
export type RankedOutcome = 'solved' | 'win' | 'draw' | 'loss';

export function isDifficulty(value: unknown): value is Difficulty {
  return value === 'easy' || value === 'medium' || value === 'hard';
}

export function isScoreGame(value: unknown): value is ScoreGame {
  return value === 'sudoku' || value === 'puzzle' || value === 'caro' || value === 'rubik';
}

export function isSessionId(value: unknown): value is string {
  return typeof value === 'string' && /^[1-9][0-9]{0,19}$/.test(value) &&
    (value.length < 20 || value <= '18446744073709551615');
}

export const caroSide = 15;
export const caroCells = caroSide * caroSide;
const directions = [[0, 1], [1, 0], [1, 1], [1, -1]] as const;

export function puzzleSize(difficulty: Difficulty) {
  return difficulty === 'easy' ? 3 : 4;
}

export function neighbors(index: number, size: number) {
  const row = Math.floor(index / size);
  const col = index % size;
  return [
    ...(row > 0 ? [index - size] : []),
    ...(col > 0 ? [index - 1] : []),
    ...(col < size - 1 ? [index + 1] : []),
    ...(row < size - 1 ? [index + size] : []),
  ];
}

export function slidePuzzle(board: readonly number[], index: number) {
  const blank = board.indexOf(0);
  if (!neighbors(blank, Math.sqrt(board.length)).includes(index)) return null;
  const next = [...board];
  next[blank] = next[index];
  next[index] = 0;
  return next;
}

export function isSolvedPuzzle(board: readonly number[]) {
  return board.every((value, i) => value === (i + 1) % board.length);
}

export function generatePuzzle(size: 3 | 4, chooseIndex = randomInt) {
  const goal = Array.from({ length: size * size }, (_, i) => (i + 1) % (size * size));
  const steps = size === 3 ? 12 : 24;
  for (;;) {
    let board = goal;
    let previous = -1;
    for (let step = 0; step < steps; step++) {
      const blank = board.indexOf(0);
      const choices = neighbors(blank, size).filter((index) => index !== previous);
      board = slidePuzzle(board, choices[chooseIndex(choices.length)])!;
      previous = blank;
    }
    if (!isSolvedPuzzle(board)) return board;
  }
}

function walk(board: readonly number[], r: number, c: number, dr: number, dc: number, mark: number) {
  let length = 0;
  for (r += dr, c += dc; r >= 0 && c >= 0 && r < caroSide && c < caroSide; r += dr, c += dc) {
    const cell = board[r * caroSide + c];
    if (cell !== mark) return { length, open: Number(cell === 0) };
    length++;
  }
  return { length, open: 0 };
}

// Also supports an empty center when searching candidate moves.
export function* caroRuns(board: readonly number[], index: number, mark: number) {
  const r = Math.floor(index / caroSide);
  const c = index % caroSide;
  for (const [dr, dc] of directions) {
    const before = walk(board, r, c, -dr, -dc, mark);
    const after = walk(board, r, c, dr, dc, mark);
    yield { length: before.length + 1 + after.length, open: before.open + after.open, first: before.length === 0 };
  }
}

export function caroWins(board: readonly number[], index: number, mark: number) {
  for (const run of caroRuns(board, index, mark)) {
    if (run.length >= 5) return true;
  }
  return false;
}

export function caroOutcome(board: readonly number[], index: number, mark: 1 | 2): RankedOutcome | null {
  if (caroWins(board, index, mark)) return mark === 1 ? 'win' : 'loss';
  return board.includes(0) ? null : 'draw';
}

export function calculateScore(game: RankedGame, difficulty: Difficulty, outcome: RankedOutcome, elapsed: number, moves: number) {
  if (game === 'puzzle') {
    return Math.max(0, (difficulty === 'easy' ? 1000 : 2000) - 2 * elapsed - 5 * moves);
  }
  if (outcome !== 'win') return 0;
  return Math.max(0, { easy: 1000, medium: 1500, hard: 2000 }[difficulty] - 2 * elapsed);
}
