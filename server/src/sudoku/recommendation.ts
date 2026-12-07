import type { Pool, RowDataPacket } from 'mysql2/promise';
import type { SudokuDifficulty } from './generator.ts';

interface SudokuRound {
  difficulty: SudokuDifficulty;
  durationSec: number;
  mistakes: number;
}

type Reason = 'new_player' | 'learning' | 'raise' | 'lower' | 'steady';

interface Recommendation {
  difficulty: SudokuDifficulty;
  sampleCount: number;
  reason: Reason;
}

const levels = ['easy', 'medium', 'hard'] as const;
export const targetSeconds = { easy: 360, medium: 600, hard: 900 } as const;
const sampleSize = 5;

// Recent games are ordered newest first. A manual level change starts a new sample.
export function recommendSudokuDifficulty(recent: readonly SudokuRound[]): Recommendation {
  const difficulty = recent[0]?.difficulty;
  if (!difficulty) return { difficulty: 'easy', sampleCount: 0, reason: 'new_player' };

  const target = targetSeconds[difficulty];
  let sampleCount = 0;
  let ready = 0;
  let struggling = 0;
  for (const round of recent.slice(0, sampleSize)) {
    if (round.difficulty !== difficulty) break;
    sampleCount++;
    if (round.durationSec <= target && round.mistakes <= 1) ready++;
    if (round.durationSec > target * 2 || round.mistakes >= 3) struggling++;
  }

  if (sampleCount < 3) return { difficulty, sampleCount, reason: 'learning' };
  const threshold = Math.ceil(sampleCount * 2 / 3);
  const level = levels.indexOf(difficulty);
  if (ready >= threshold && level < levels.length - 1) {
    return { difficulty: levels[level + 1], sampleCount, reason: 'raise' };
  }
  if (struggling >= threshold && level > 0) {
    return { difficulty: levels[level - 1], sampleCount, reason: 'lower' };
  }
  return { difficulty, sampleCount, reason: 'steady' };
}

export async function sudokuRecommendation(pool: Pool, userId: string): Promise<Recommendation> {
  const [rounds] = await pool.execute<(SudokuRound & RowDataPacket)[]>(
    `SELECT s.difficulty, s.duration_sec AS durationSec, s.mistakes
     FROM scores AS s JOIN game_sessions AS gs ON gs.id = s.session_id
     WHERE s.user_id = CAST(? AS UNSIGNED)
       AND s.game_id = (SELECT id FROM games WHERE code = 'sudoku')
       AND gs.status = 'completed'
       AND gs.finished_at BETWEEN CURRENT_TIMESTAMP(3) - INTERVAL 30 DAY AND CURRENT_TIMESTAMP(3)
     ORDER BY gs.finished_at DESC, s.session_id DESC
     LIMIT ${sampleSize}`, [userId],
  );
  return recommendSudokuDifficulty(rounds);
}
