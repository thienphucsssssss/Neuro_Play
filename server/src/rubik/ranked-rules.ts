import { randomInt } from 'node:crypto';
import {
  applyMoves, cubeFromFaces, cubeFromMoves, facesFromCube, parseFaceletString,
  type Cube, type Move,
} from '@turnwise/cube-solver';

const faces = ['U', 'R', 'F', 'D', 'L', 'B'] as const;
const suffixes = ['', "'", '2'] as const;
export const solvedFacelets = faces.map(face => face.repeat(9)).join('');

const sliceFaces: Readonly<Record<string, readonly [string, string] | undefined>> = {
  M: ['L', 'R'],
  E: ['D', 'U'],
  S: ['F', 'B'],
};
type RankedMove = `${typeof faces[number] | 'M' | 'E' | 'S'}${typeof suffixes[number]}`;

export function toCubeMove(value: unknown): RankedMove | null {
  if (typeof value !== 'string' || !/^[URFDLBMES](?:2|')?$/.test(value) || value.trim() !== value) return null;
  return value as RankedMove;
}

function solverMove(notation: string): Move {
  return notation.replace("'", '_PRIME') as Move;
}

function faceletString(cube: Cube) {
  const sides = facesFromCube(cube);
  return faces.map(face => sides[face].join('')).join('');
}

export function applyRankedTurn(board: string, move: RankedMove) {
  const pair = sliceFaces[move[0]];
  const suffix = move.slice(1);
  const inverse = suffix === '2' ? '2' : suffix === "'" ? '' : "'";
  // Express a middle turn in the fixed-center reference frame used by the solver.
  const turns = pair ? [solverMove(pair[0] + inverse), solverMove(pair[1] + suffix)] : [solverMove(move)];
  return faceletString(applyMoves(cubeFromFaces(parseFaceletString(board)), turns));
}

export function rankedScramble(): { facelets: string; notation: string[] } {
  for (;;) {
    const notation: string[] = [];
    const moves: Move[] = [];
    for (let i = 0; i < 20; i++) {
      const allowed = faces.filter(face => face !== notation.at(-1)?.[0]);
      const move = allowed[randomInt(allowed.length)] + suffixes[randomInt(suffixes.length)];
      notation.push(move);
      moves.push(solverMove(move));
    }
    const facelets = faceletString(cubeFromMoves(moves));
    if (facelets !== solvedFacelets) return { facelets, notation };
  }
}

export function rubikScore(durationSec: number, moveCount: number, hintsUsed: number) {
  return Math.max(0, 1000 - durationSec - 5 * moveCount - 40 * hintsUsed);
}
