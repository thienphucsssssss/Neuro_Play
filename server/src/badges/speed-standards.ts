import { targetSeconds } from '../sudoku/recommendation.ts';

export const badgeSpeedStandards = {
  sudoku: targetSeconds,
  rubik: 180,
  puzzle: 120,
  caro: null,
} as const;
