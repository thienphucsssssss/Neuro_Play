import { randomInt } from 'node:crypto';
import {
  applyMoves, cubeFromFaces, cubeFromMoves, facesFromCube, parseFaceletString,
  type Cube, type Move,
} from '@turnwise/cube-solver';

const faces = ['U', 'R', 'F', 'D', 'L', 'B'] as const;
const suffixes = ['', "'", '2'] as const;
export const solvedFacelets = faces.map(face => face.repeat(9)).join('');

export function toCubeMove(value: unknown): Move | null {
  if (typeof value !== 'string' || !/^[URFDLB](?:2|')?$/.test(value) || value.trim() !== value) return null;
  return value.replace("'", '_PRIME') as Move;
}

function faceletString(cube: Cube) {
  const sides = facesFromCube(cube);
  return faces.map(face => sides[face].join('')).join('');
}

export function applyRankedTurn(board: string, move: Move) {
  return faceletString(applyMoves(cubeFromFaces(parseFaceletString(board)), [move]));
}

export function rankedScramble(): { facelets: string; notation: string[] } {
  for (;;) {
    const notation: string[] = [];
    const moves: Move[] = [];
    for (let i = 0; i < 20; i++) {
      const allowed = faces.filter(face => face !== notation.at(-1)?.[0]);
      const move = allowed[randomInt(allowed.length)] + suffixes[randomInt(suffixes.length)];
      notation.push(move);
      moves.push(toCubeMove(move)!);
    }
    const facelets = faceletString(cubeFromMoves(moves));
    if (facelets !== solvedFacelets) return { facelets, notation };
  }
}

export function rubikScore(durationSec: number, moveCount: number, hintsUsed: number) {
  return Math.max(0, 1000 - durationSec - 5 * moveCount - 40 * hintsUsed);
}
