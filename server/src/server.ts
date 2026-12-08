import { createServer } from 'node:http';
import { Server as SocketServer } from 'socket.io';
import { createApp } from './app.ts';
import { createDatabasePool } from './config/database.ts';
import { parsePort, readJwtSecrets } from './config/env.ts';
import { createRubikSolver } from './rubik/solver.ts';
import { createTokens } from './auth/tokens.ts';
import { startBadgeWorker } from './badges/worker.ts';
import { attachMatches } from './matches/realtime.ts';
import { MatchStore } from './matches/store.ts';
import { ChatStore } from './chat/store.ts';
import { attachChat } from './chat/realtime.ts';
import { coachFromEnvironment } from './sudoku/coach.ts';

const host = process.env.HOST ?? '127.0.0.1';
const port = parsePort(process.env.PORT ?? '3000', 'PORT');
const jwtSecrets = readJwtSecrets();
const cubeSolver = createRubikSolver();
const pool = createDatabasePool();
const matches = new MatchStore(pool);
const chat = new ChatStore(pool);
const server = createServer(createApp({
  pool, jwtSecrets, solveCube: cubeSolver.solve, matches, chat, coach: coachFromEnvironment(),
}));
server.once('close', () => void cubeSolver.close());
const io = new SocketServer(server, { pingInterval: 5_000, pingTimeout: 8_000, maxHttpBufferSize: 16_384 });
const tokens = createTokens(jwtSecrets);
server.once('close', attachMatches(io, pool, tokens, matches));
server.once('close', attachChat(io, pool, tokens, chat));
server.once('close', startBadgeWorker(pool));

server.listen(port, host, () => {
  console.log(`API listening at http://${host}:${port}`);
});
