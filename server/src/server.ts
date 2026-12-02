import { createServer } from 'node:http';
import { Server as SocketServer } from 'socket.io';
import { createApp } from './app.ts';
import { createDatabasePool } from './config/database.ts';
import { parsePort, readJwtSecrets } from './config/env.ts';
import { createRubikSolver } from './rubik/solver.ts';

const host = process.env.HOST ?? '127.0.0.1';
const port = parsePort(process.env.PORT ?? '3000', 'PORT');
const jwtSecrets = readJwtSecrets();
const cubeSolver = createRubikSolver();
const server = createServer(createApp({ pool: createDatabasePool(), jwtSecrets, solveCube: cubeSolver.solve }));
server.once('close', () => void cubeSolver.close());
new SocketServer(server);

server.listen(port, host, () => {
  console.log(`API listening at http://${host}:${port}`);
});
