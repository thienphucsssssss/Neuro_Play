import { caroCells, caroRuns, caroSide, caroWins } from './rules.ts';
import type { Difficulty } from './rules.ts';

const win = 100_000_000;
const depth = { easy: 1, medium: 2, hard: 4 };
const budgetExhausted = Symbol('Caro search budget');
const middle = Math.floor(caroSide / 2);

function weight(length: number, open: number) {
  if (open === 0) return 0;
  const base = [0, 1, 10, 100, 1000][Math.min(length, 4)];
  return open === 2 ? 10 * base : base;
}

function centerDistance(index: number) {
  return Math.abs(Math.floor(index / caroSide) - middle) + Math.abs(index % caroSide - middle);
}

export function chooseCaroMove(position: readonly number[], level: Difficulty, maxNodes = 25_000) {
  const cells = [...position];
  const occupied = cells.filter(Boolean).length;
  if (occupied === caroCells) return null;
  let nodes = 0;

  function potential(index: number, mark: number) {
    let score = 0;
    for (const run of caroRuns(cells, index, mark)) {
      if (run.length >= 5) return win;
      score += weight(run.length, run.open);
    }
    return score;
  }

  function candidates(mark: number) {
    const nearby = new Set<number>();
    for (let index = 0; index < cells.length; index++) {
      if (cells[index] === 0) continue;
      const r = Math.floor(index / caroSide);
      const c = index % caroSide;
      for (let row = Math.max(0, r - 2); row <= Math.min(caroSide - 1, r + 2); row++) {
        for (let col = Math.max(0, c - 2); col <= Math.min(caroSide - 1, c + 2); col++) {
          const candidate = row * caroSide + col;
          if (cells[candidate] === 0) nearby.add(candidate);
        }
      }
    }
    if (nearby.size === 0) return [middle * caroSide + middle];
    const ranked = [...nearby].map((index) => {
      const own = potential(index, mark);
      const other = potential(index, 3 - mark);
      return { index, own, other, priority: own === win ? 2 : other === win ? 1 : 0 };
    }).sort((a, b) => b.priority - a.priority || b.own + b.other - a.own - a.other ||
      centerDistance(a.index) - centerDistance(b.index) || a.index - b.index);
    if (ranked[0].priority === 2) return [ranked[0].index];
    return (ranked[0].priority === 1 ? ranked.filter(({ priority }) => priority === 1) : ranked.slice(0, 12))
      .map(({ index }) => index);
  }

  function evaluate() {
    let result = 0;
    for (let index = 0; index < cells.length; index++) {
      const mark = cells[index];
      if (mark === 0) continue;
      for (const run of caroRuns(cells, index, mark)) {
        if (run.first) result += (mark === 2 ? 1 : -1) * weight(run.length, run.open);
      }
    }
    return result;
  }

  function play(index: number, mark: number, remaining: number, ply: number, lower: number, upper: number): number {
    if (nodes >= maxNodes) throw budgetExhausted;
    nodes++;
    cells[index] = mark;
    try {
      if (caroWins(cells, index, mark)) return mark === 2 ? win - ply : -win + ply;
      if (occupied + ply === caroCells) return 0;
      if (remaining === 1) return evaluate();
      const next = 3 - mark;
      let best = next === 2 ? -win - 1 : win + 1;
      for (const candidate of candidates(next)) {
        const result = play(candidate, next, remaining - 1, ply + 1, lower, upper);
        if (next === 2) {
          best = Math.max(best, result);
          lower = Math.max(lower, best);
        } else {
          best = Math.min(best, result);
          upper = Math.min(upper, best);
        }
        if (lower >= upper) break;
      }
      return best;
    } finally {
      cells[index] = 0;
    }
  }

  const choices = candidates(2);
  let best = choices[0];
  for (let limit = 1; limit <= depth[level]; limit++) {
    try {
      let score = -win - 1;
      let nextBest = best;
      for (const index of [best, ...choices.filter((candidate) => candidate !== best)]) {
        const value = play(index, 2, limit, 1, score, win + 1);
        if (value > score) {
          nextBest = index;
          score = value;
        }
      }
      best = nextBest;
      if (score >= win - limit) break;
    } catch (error) {
      if (error === budgetExhausted) break;
      throw error;
    }
  }
  return best;
}
