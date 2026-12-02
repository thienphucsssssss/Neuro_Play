import { parentPort } from 'node:worker_threads';
import {
  CornerTwistError, EdgeFlipError, FaceletStringError, InvalidCubeError, ParityError,
  cubeFromFaces, formatAlgorithm, isSolved, parseFaceletString, prepare, solve,
} from '@turnwise/cube-solver';
import type { WorkerReply } from './contracts.ts';

const port = parentPort;
if (!port) throw new Error('Missing Cube solver worker port.');

const reply = (message: WorkerReply) => port.postMessage(message);

function invalidCubeMessage(error: Error) {
  if (error instanceof CornerTwistError) return 'Hướng các góc chưa hợp lệ. Kiểm tra lại màu ở các góc.';
  if (error instanceof EdgeFlipError) return 'Hướng các cạnh chưa hợp lệ. Kiểm tra lại màu ở các cạnh.';
  if (error instanceof ParityError) return 'Vị trí các mảnh chưa hợp lệ. Kiểm tra thứ tự và hướng của sáu mặt.';
  return 'Các mảnh không tạo thành một khối có thể giải. Kiểm tra lại màu và hướng của sáu mặt.';
}

// prepare initializes the two-phase tables once for the lifetime of this worker.
prepare();
reply({ kind: 'ready' });

port.on('message', ({ id, facelets }: { id: number; facelets: string }) => {
  const start = performance.now();
  try {
    const cube = cubeFromFaces(parseFaceletString(facelets));
    const moves = isSolved(cube) ? [] : formatAlgorithm(solve(cube)).split(' ');
    reply({ kind: 'done', id, result: { moves, durationMs: performance.now() - start } });
  } catch (error) {
    if (error instanceof InvalidCubeError || error instanceof FaceletStringError) {
      reply({ kind: 'error', id, code: 'UNSOLVABLE_STATE', message: invalidCubeMessage(error) });
    } else {
      console.error('Cube solver failed:', error);
      reply({ kind: 'error', id, code: 'SOLVER_UNAVAILABLE', message: 'Bộ giải đang gặp lỗi. Hãy thử lại.' });
    }
  }
});
