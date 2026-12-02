export type SolverErrorCode = 'UNSOLVABLE_STATE' | 'SOLVER_TIMEOUT' | 'SOLVER_UNAVAILABLE' | 'SOLVER_BUSY';

export class CubeSolveError extends Error {
  readonly code: SolverErrorCode;

  constructor(code: SolverErrorCode, message: string) {
    super(message);
    this.code = code;
  }
}

export interface Solution {
  moves: string[];
  durationMs: number;
}

export type SolveCube = (facelets: string) => Promise<Solution>;
export type WorkerReply = { kind: 'ready' } | { kind: 'done'; id: number; result: Solution }
  | { kind: 'error'; id: number; code: SolverErrorCode; message: string };
