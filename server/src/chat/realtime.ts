import type { Namespace, Server, Socket } from 'socket.io';
import type { Pool } from 'mysql2/promise';
import { findLiveUser, invalidSession } from '../auth/live-session.ts';
import type { createTokens, SessionClaims } from '../auth/tokens.ts';
import { ChatError, chatInput } from './input.ts';
import type { ChatMessage, ChatStore } from './store.ts';

const room = (userId: string) => `user:${userId}`;
type Ack = (result: { message: ChatMessage } | { status: number; error: string }) => void;

function claimsOf(socket: Socket) {
  const claims = socket.data.claims as SessionClaims | undefined;
  return claims && claims.expiresAt > Date.now() / 1000 ? claims : undefined;
}

function roomSockets(namespace: Namespace, userId: string) {
  return Array.from(namespace.adapter.rooms.get(room(userId)) ?? [])
    .map((id) => namespace.sockets.get(id))
    .filter((socket): socket is Socket => Boolean(socket?.connected));
}

export function attachChat(io: Server, pool: Pool, tokens: ReturnType<typeof createTokens>, store: ChatStore) {
  const namespace = io.of('/chat');
  const charged = new Map<string, number>();
  let closed = false;

  async function validate(socket: Socket) {
    const claims = claimsOf(socket);
    if (claims && socket.connected && await findLiveUser(pool, claims) && socket.connected && claimsOf(socket)) {
      return claims;
    }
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
      next(new Error('Không kết nối được tin nhắn.'));
    }
  });

  store.online = (userId) => roomSockets(namespace, userId).some((socket) => claimsOf(socket));

  function deliver(userId: string, send: (socket: Socket) => void) {
    if (closed) return;
    for (const socket of roomSockets(namespace, userId)) {
      void validate(socket).then((claims) => {
        if (claims && socket.connected && !closed) send(socket);
      }).catch(() => console.error('Chat delivery failed.'));
    }
  }

  async function presence(userId: string) {
    try {
      for (const peer of await store.contacts(userId)) {
        deliver(peer, (socket) => socket.emit('chat:presence', { userId, online: store.online(userId) }));
      }
    } catch {
      if (!closed) console.error('Chat presence update failed.');
    }
  }

  store.publish = (users, message) => {
    for (const userId of users) {
      deliver(userId, (socket) => {
        if (message) socket.emit('chat:receive', message);
        socket.emit('chat:inbox');
      });
    }
  };

  namespace.on('connection', (socket) => {
    const claims = claimsOf(socket);
    if (!claims) return socket.disconnect();
    const userId = claims.userId;
    const wasOnline = store.online(userId);
    void socket.join(room(userId));
    if (!wasOnline) void presence(userId);
    const expiry = setTimeout(() => socket.disconnect(), Math.max(0, claims.expiresAt * 1000 - Date.now()));
    socket.on('disconnect', () => {
      clearTimeout(expiry);
      if (!closed && !store.online(userId)) void presence(userId);
    });
    socket.on('chat:send', async (input: unknown, ack: Ack) => {
      if (typeof ack !== 'function') return;
      try {
        const live = await validate(socket);
        if (!live) return ack({ ...invalidSession, status: 401 });
        const { conversationId, clientMessageId, content } = chatInput(input);
        const sends = charged.get(live.userId) ?? 0;
        if (sends >= 30) throw new ChatError(429, 'Bạn đang gửi quá nhanh. Hãy thử lại sau.');
        charged.set(live.userId, sends + 1);
        ack({ message: await store.send(live.userId, conversationId, clientMessageId, content) });
      } catch (error) {
        if (error instanceof ChatError) return ack({ status: error.status, error: error.message });
        console.error('Chat send failed.');
        ack({ status: 500, error: 'Chưa xác nhận gửi tin nhắn. Hãy thử lại.' });
      }
    });
  });

  let checking = false;
  const check = setInterval(() => {
    if (checking) return;
    checking = true;
    void Promise.allSettled(Array.from(namespace.sockets.values(), validate)).finally(() => { checking = false; });
  }, 5_000);
  const limits = setInterval(() => charged.clear(), 10_000);
  check.unref();
  limits.unref();
  return () => {
    closed = true;
    clearInterval(check);
    clearInterval(limits);
    store.online = () => false;
    store.publish = () => {};
  };
}
