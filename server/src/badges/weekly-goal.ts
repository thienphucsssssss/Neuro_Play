import { periodStart } from '../scores/query.ts';

interface WeeklyRound {
  row: { finishedAt: number | string | null };
  multiplayer: boolean;
  at: number;
}

export interface GoalChange {
  at: number;
  goal: number;
}

export interface WeeklyGoalEvent {
  type: 'weeklyGoal';
  key: string;
  at: number;
}

const weekMs = 7 * 86_400_000;

export function evaluateWeeklyGoals(rounds: readonly WeeklyRound[], changes: readonly GoalChange[], asOf: number) {
  const events: WeeklyGoalEvent[] = [];
  if (!changes.length) return { events, nextCutoff: null };
  const confirmationsByCutoff = new Map<number, number[]>();
  for (const { row: { finishedAt }, multiplayer, at } of rounds) {
    // This is the same set of server-saved solo rounds shown in the profile's weekly goal.
    if (multiplayer || finishedAt === null || at > asOf) continue;
    const cutoff = periodStart('week', Number(finishedAt))! + weekMs;
    const confirmations = confirmationsByCutoff.get(cutoff) ?? [];
    confirmations.push(at);
    confirmationsByCutoff.set(cutoff, confirmations);
  }

  let nextCutoff: number | null = null;
  let changeIndex = 0;
  let goal: number | undefined;
  for (const cutoff of [...confirmationsByCutoff.keys()].sort((a, b) => a - b)) {
    while (changeIndex < changes.length && changes[changeIndex].at < cutoff && changes[changeIndex].at <= asOf) {
      goal = changes[changeIndex++].goal;
    }
    const confirmations = confirmationsByCutoff.get(cutoff)!;
    if (goal === undefined || confirmations.length < goal) continue;
    if (cutoff > asOf) {
      nextCutoff = cutoff;
      break;
    }
    confirmations.sort((a, b) => a - b);
    events.push({
      type: 'weeklyGoal', key: `weekly-goal:${cutoff}`, at: Math.max(cutoff, confirmations[goal - 1]),
    });
  }
  return { events, nextCutoff };
}
