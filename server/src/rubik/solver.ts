import { Worker } from 'node:worker_threads';
import { CubeSolveError } from './contracts.ts';
import type { Solution, SolveCube, WorkerReply } from './contracts.ts';

interface Job {
  id: number;
  facelets: string;
  timer: NodeJS.Timeout;
  resolve: (solution: Solution) => void;
  reject: (error: CubeSolveError) => void;
}

const unavailable = () => new CubeSolveError('SOLVER_UNAVAILABLE', 'Bộ giải chưa sẵn sàng. Hãy thử lại.');

const workerFile = new URL(import.meta.url.endsWith('.ts') ? './worker.ts' : './worker.js', import.meta.url);

export function createRubikSolver({
  createWorker = () => new Worker(workerFile, { execArgv: [] }),
  timeoutMs = 10_000,
}: { createWorker?: () => Worker; timeoutMs?: number } = {}) {
  const waiting: Job[] = [];
  let worker: Worker | undefined;
  let active: Job | undefined;
  let ready = false;
  let closed = false;
  let nextId = 0;

  function fail(job: Job, error: CubeSolveError) {
    clearTimeout(job.timer);
    job.reject(error);
  }

  function disconnect(current: Worker) {
    if (worker !== current) return;
    worker = undefined;
    ready = false;
    if (active) fail(active, unavailable());
    active = undefined;
    for (const job of waiting.splice(0)) fail(job, unavailable());
  }

  function dispatch() {
    if (!worker || !ready || active) return;
    const job = waiting.shift();
    if (!job) return;
    active = job;
    worker.postMessage({ id: job.id, facelets: job.facelets });
  }

  function start() {
    const current = createWorker();
    worker = current;
    const startupTimer = setTimeout(() => {
      disconnect(current);
      void current.terminate();
    }, 30_000).unref();
    current.on('message', (message: WorkerReply) => {
      if (current !== worker) return;
      if (message.kind === 'ready') {
        clearTimeout(startupTimer);
        ready = true;
        dispatch();
        return;
      }
      const job = active;
      if (!job || job.id !== message.id) return;
      active = undefined;
      if (message.kind === 'done') {
        clearTimeout(job.timer);
        job.resolve(message.result);
      } else {
        fail(job, new CubeSolveError(message.code, message.message));
      }
      dispatch();
    });
    current.on('error', (error) => {
      console.error('Cube worker error:', error);
      disconnect(current);
    });
    current.once('exit', () => {
      clearTimeout(startupTimer);
      disconnect(current);
    });
    current.unref();
  }

  const solve: SolveCube = (facelets) => {
    if (closed) return Promise.reject(unavailable());
    if (waiting.length >= 6) {
      return Promise.reject(new CubeSolveError('SOLVER_BUSY', 'Bộ giải đang bận. Hãy thử lại sau ít giây.'));
    }
    if (!worker) start();
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => {
        const error = new CubeSolveError('SOLVER_TIMEOUT', 'Bộ giải quá thời gian. Hãy thử giải lại.');
        if (active === job) {
          active = undefined;
          const current = worker!;
          disconnect(current);
          void current.terminate();
        } else {
          waiting.splice(waiting.indexOf(job), 1);
        }
        fail(job, error);
      }, timeoutMs);
      const job: Job = { id: ++nextId, facelets, timer, resolve, reject };
      waiting.push(job);
      dispatch();
    });
  };

  start();
  return {
    solve,
    async close() {
      closed = true;
      const current = worker;
      if (!current) return;
      disconnect(current);
      await current.terminate();
    },
  };
}
