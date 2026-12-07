import type { Server, Socket } from 'socket.io';
import type { Pool } from 'mysql2/promise';
import { findLiveUser, invalidSession } from '../auth/live-session.ts';
import type { createTokens, SessionClaims } from '../auth/tokens.ts';
import { caroCells } from '../ranked/rules.ts';
import { isMatchId, isRecord } from './router.ts';
import { MatchError, MatchStore } from './store.ts';
import type { MatchMove, MatchSnapshot } from './store.ts';

type Ack = (reply: { match: MatchSnapshot } | { error: string; status: number }) => void;
const userRoom = (id: string) => `user:${id}`;
const matchRoom = (id: string) => `match:${id}`;

function integer(value: unknown, min: number, max: number): value is number {
  return typeof value === 'number' && Number.isInteger(value) && value >= min && value <= max;
}

function liveClaims(socket: Socket): SessionClaims | undefined {
  const claims = socket.data.claims as SessionClaims | undefined;
  return claims && claims.expiresAt > Date.now() / 1000 ? claims : undefined;
}

export function attachMatches(io: Server, pool: Pool, tokens: ReturnType<typeof createTokens>, store: MatchStore) {
  const namespace = io.of('/matches');
  async function validate(socket: Socket) {
    const claims = liveClaims(socket);
    if (claims && await findLiveUser(pool, claims) && socket.connected && liveClaims(socket)) return claims;
    socket.emit('match:sessionExpired');
    socket.disconnect();
    return null;
  }

  namespace.use(async (socket, next) => {
    try {
      const token: unknown = socket.handshake.auth.token;
      const claims = typeof token === 'string' && tokens.verify(token, 'access');
      if (!claims || !await findLiveUser(pool, claims)) {
        return next(Object.assign(new Error(invalidSession.error), { data: { status: 401 } }));
      }
      socket.data.claims = claims;
      next();
    } catch {
      next(new Error('Không kết nối được thách đấu.'));
    }
  });

  store.present = (id, userId) => {
    const members = namespace.adapter.rooms.get(matchRoom(id));
    return Array.from(members ?? []).some((socketId) => {
      const socket = namespace.sockets.get(socketId);
      return socket && liveClaims(socket)?.userId === userId;
    });
  };
  store.publish = (updates) => {
    for (const { userId, event, snapshot } of updates) {
      const devices = namespace.adapter.rooms.get(userRoom(userId));
      for (const socketId of devices ?? []) {
        const socket = namespace.sockets.get(socketId);
        if (socket) void validate(socket).then((session) => {
          if (session && socket.connected) socket.emit(event, snapshot);
        }).catch((error: unknown) => console.error('Match delivery failed.', error));
      }
    }
  };

  namespace.on('connection', (socket) => {
    const claims = liveClaims(socket);
    if (!claims) return socket.disconnect();
    void socket.join(userRoom(claims.userId));
    const expiry = setTimeout(() => {
      socket.emit('match:sessionExpired');
      socket.disconnect();
    }, Math.max(0, claims.expiresAt * 1000 - Date.now()));
    socket.on('disconnecting', () => {
      const rooms = [...socket.rooms].filter((room) => room.startsWith('match:'));
      for (const room of rooms) {
        void socket.leave(room);
        const id = room.slice('match:'.length);
        void store.get(claims.userId, id).catch((error: unknown) => console.error('Match disconnect failed.', error));
      }
    });
    socket.on('disconnect', () => clearTimeout(expiry));

    for (const action of ['join', 'ready', 'heartbeat', 'move', 'finish'] as const) {
      socket.on(`match:${action}`, async (input: unknown, ack: Ack) => {
        if (typeof ack !== 'function') return;
        try {
          const session = await validate(socket);
          if (!session) return ack({ error: invalidSession.error, status: 401 });
          if (!isRecord(input) || !isMatchId(input.matchId)) throw new MatchError(400, 'Mã trận không hợp lệ.');
          const id = input.matchId;
          let move: MatchMove | undefined;
          if (action === 'move') {
            const { moveNo, cellIndex, value } = input;
            if (!integer(moveNo, 1, 0xffff_ffff) || !integer(cellIndex, 0, caroCells - 1) || !integer(value, 0, 9)) {
              throw new MatchError(400, 'Nước đi không hợp lệ.');
            }
            move = { moveNo, cellIndex, value };
          }
          if (action === 'join') {
            // Verify membership before allowing this socket to affect presence.
            const match = await store.get(session.userId, id);
            if (match.status === 'ended' || match.status === 'invited') return ack({ match });
            if (!socket.connected) return;
            for (const room of socket.rooms) {
              if (room !== matchRoom(id) && room.startsWith('match:')) await socket.leave(room);
            }
            await socket.join(matchRoom(id));
          } else if (action !== 'finish' && !socket.rooms.has(matchRoom(id))) {
            throw new MatchError(409, 'Hãy kết nối lại với trận thách đấu.');
          }
          ack({ match: await store.command(session.userId, id, action, move) });
        } catch (error) {
          if (error instanceof MatchError) return ack({ error: error.message, status: error.status });
          console.error('Match socket command failed.', error);
          ack({ error: 'Máy chủ chưa xử lý được yêu cầu. Hãy thử lại.', status: 500 });
        }
      });
    }
  });

  let checking = false;
  const sweep = () => {
    if (checking) return;
    checking = true;
    void store.sweep().catch((error: unknown) => console.error('Match deadline scan failed.', error))
      .finally(() => { checking = false; });
  };
  const timer = setInterval(sweep, 500);
  timer.unref();
  sweep();
  return () => {
    clearInterval(timer);
    store.publish = () => {};
  };
}
