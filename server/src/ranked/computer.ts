import { Worker } from 'node:worker_threads';
import { RankedRequestError } from './errors.ts';
import type { Difficulty } from './rules.ts';

export type CaroComputer = (board: number[], difficulty: Difficulty) => Promise<number | null>;

export function createCaroComputer(): CaroComputer {
  let active = 0;
  const url = new URL(import.meta.url.endsWith('.ts') ? './caro-worker.ts' : './caro-worker.js', import.meta.url);
  const unavailable = () => new RankedRequestError(503, 'Máy đang bận. Vui lòng thử lại nước đi.');

  return async (board, difficulty) => {
    if (active >= 2) throw unavailable();
    active++;
    let worker: Worker | undefined;
    let timeout: ReturnType<typeof setTimeout> | undefined;
    try {
      worker = new Worker(url, { workerData: { board, difficulty }, execArgv: [] });
      return await new Promise<number | null>((resolve, reject) => {
        timeout = setTimeout(() => reject(unavailable()), 3_500);
        worker!.once('message', resolve);
        worker!.once('error', () => reject(unavailable()));
        worker!.once('exit', () => reject(unavailable()));
      });
    } finally {
      clearTimeout(timeout);
      try {
        await worker?.terminate();
      } finally {
        active--;
      }
    }
  };
}
