import { parentPort, workerData } from 'node:worker_threads';
import { chooseCaroMove } from './caro-ai.ts';
import type { Difficulty } from './rules.ts';

const { board, difficulty } = workerData as { board: number[]; difficulty: Difficulty };
parentPort?.postMessage(chooseCaroMove(board, difficulty));
