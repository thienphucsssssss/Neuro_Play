import type { SudokuDifficulty } from './generator.ts';

const scoreMaximums: Record<SudokuDifficulty, number> = { easy: 1000, medium: 1500, hard: 2000 };

export function sudokuScore(difficulty: SudokuDifficulty, durationSec: number, mistakes: number) {
  return Math.max(0, scoreMaximums[difficulty] - 2 * durationSec - 50 * mistakes);
}

export function evaluateSudokuMove(board: string, solution: number[], index: number, value: number) {
  const digit = String(value);
  const correct = value === 0 ? null : value === solution[index];
  return {
    board: board.slice(0, index) + digit + board.slice(index + 1),
    correct,
    mistake: Number(board[index] !== digit && correct === false),
  };
}
