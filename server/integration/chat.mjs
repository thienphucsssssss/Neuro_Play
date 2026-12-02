import assert from 'node:assert/strict';
import { randomBytes, randomUUID } from 'node:crypto';
import { once } from 'node:events';
import { setTimeout as delay } from 'node:timers/promises';
import { after, test } from 'node:test';
import { createPool } from 'mysql2/promise';
import { Server as SocketServer } from 'socket.io';
import { io } from 'socket.io-client';
import { createApp } from '../src/app.ts';
import { createTokens } from '../src/auth/tokens.ts';
import { attachChat } from '../src/chat/realtime.ts';
import { ChatStore } from '../src/chat/store.ts';
import { serve } from '../test-support/http.mjs';

const env = process.env;
assert.match(env.AUTH_TEST_DB_NAME ?? '', /^[A-Za-z0-9_]+_test$/);
assert.notEqual(env.AUTH_TEST_DB_NAME.toLowerCase(), env.DB_NAME?.toLowerCase());
assert.ok(env.AUTH_TEST_DB_USER && env.AUTH_TEST_DB_PASSWORD);
const pool = createPool({
  host: env.AUTH_TEST_DB_HOST ?? '127.0.0.1',
  port: Number(env.AUTH_TEST_DB_PORT ?? 3307),
  database: env.AUTH_TEST_DB_NAME,
  user: env.AUTH_TEST_DB_USER,
  password: env.AUTH_TEST_DB_PASSWORD,
  supportBigNumbers: true,
  bigNumberStrings: true,
});
const prefix = `chat_${randomBytes(5).toString('hex')}`;
const jwtSecrets = { access: randomBytes(32), refresh: randomBytes(32) };
const path = '/api/chat/conversations';
let number = 0;

after(async () => {
  try {
    await pool.execute(
      'DELETE c FROM chat_conversations c JOIN users u ON u.id IN (c.user_low_id,c.user_high_id) WHERE u.username LIKE ?',
      [`${prefix}%`]);
    await pool.execute('DELETE FROM users WHERE username LIKE ?', [`${prefix}%`]);
  } finally {
    await pool.end();
  }
});

async function setup(context, accessTokenTtlSeconds) {
  const store = new ChatStore(pool);
  const app = createApp({ pool, jwtSecrets, accessTokenTtlSeconds, chat: store });
  const { request, server } = await serve(app);
  const ioServer = new SocketServer(server);
  const detach = attachChat(ioServer, pool, createTokens(jwtSecrets, accessTokenTtlSeconds), store);
  const clients = [];
  context.after(async () => {
    detach();
    for (const socket of clients) socket.disconnect();
    await ioServer.close();
  });

  async function http(url, user, body, status = 200) {
    const response = await request(url, { accessToken: user?.accessToken, body });
    const result = response.status === 204 ? null : await response.json();
    assert.equal(response.status, status, JSON.stringify(result));
    return result;
  }

  async function account() {
    const username = `${prefix}_${++number}`;
    const password = 'integration chat password';
    const { user } = await http('/api/auth/register', null, {
      username, email: `${username}@example.test`, password,
    }, 201);
    const tokens = await http('/api/auth/login', null, { identifier: username, password });
    return { ...user, ...tokens };
  }

  async function connect(user, denied = false) {
    const socket = io(`http://127.0.0.1:${server.address().port}/chat`, {
      transports: ['websocket'], auth: { token: user.accessToken },
      reconnection: false, forceNew: true, autoConnect: false,
    });
    clients.push(socket);
    const event = new Promise((resolve, reject) => {
      socket.once('connect', () => denied ? reject(new Error('Unexpected chat authorization')) : resolve());
      socket.once('connect_error', (error) => denied ? resolve(error) : reject(error));
    });
    socket.connect();
    const result = await event;
    return denied ? result : socket;
  }

  const open = (user, peer) => http(path, user, { username: peer.username });
  return { http, account, connect, open };
}

async function send(socket, conversationId, content, clientMessageId = randomUUID(), status) {
  const receipt = await socket.timeout(5000).emitWithAck('chat:send', { conversationId, content, clientMessageId });
  if (status) assert.equal(receipt.status, status, JSON.stringify(receipt));
  else assert.ok(receipt.message, JSON.stringify(receipt));
  return receipt.message;
}

test('opens a private pair once, serializes both directions and never duplicates a retried send', async (context) => {
  const api = await setup(context);
  const a = await api.account();
  const b = await api.account();
  const c = await api.account();
  const [left, right] = await Promise.all([api.open(a, b), api.open(b, a)]);
  assert.equal(left.id, right.id);
  assert.equal(left.peer.id, b.id);
  assert.equal(Object.hasOwn(left.peer, 'email'), false);
  const id = left.id;
  assert.deepEqual((await api.http(path, b)).conversations, []);
  const [at, bt, ct] = await Promise.all([api.connect(a), api.connect(b), api.connect(c)]);
  const content = 'Chào bạn 👋\nCó dấu tiếng Việt';
  const requestId = randomUUID();
  const incoming = once(bt, 'chat:receive', { signal: AbortSignal.timeout(5000) });
  const receivedByOutsider = [];
  ct.on('chat:receive', (message) => receivedByOutsider.push(message));
  const [first, duplicate, reply] = await Promise.all([
    send(at, id, `  ${content}  `, requestId),
    send(at, id, content, requestId),
    send(bt, id, 'Mình nhận rồi.'),
  ]);
  assert.deepEqual(first, duplicate);
  assert.deepEqual([first.seq, reply.seq].sort(), [1, 2]);
  assert.equal(first.content, content);
  assert.equal((await incoming)[0].conversationId, id);
  await send(at, id, 'Nội dung khác', requestId, 409);
  await send(ct, id, 'Outside the conversation', randomUUID(), 404);
  await api.http(`${path}/${id}/messages`, c, undefined, 404);
  await api.http(`${path}/${id}/read`, c, { through: 1 }, 404);
  await api.http(`${path}/${id}/messages`, null, undefined, 401);
  const stored = (await api.http(`${path}/${id}/messages`, a)).messages;
  assert.deepEqual(stored.map((message) => message.seq), [1, 2]);
  assert.deepEqual(receivedByOutsider, []);
  const [rows] = await pool.execute('SELECT seq, content FROM chat_messages WHERE conversation_id = CAST(? AS UNSIGNED) ORDER BY seq', [id]);
  assert.deepEqual(rows, stored.map(({ seq, content: message }) => ({ seq, content: message })));
});

test('online reflects all live devices and counts unread with a shared monotonic cursor', async (context) => {
  const api = await setup(context);
  const a = await api.account();
  const b = await api.account();
  const { id } = await api.open(a, b);
  const at = await api.connect(a);
  const bt = await api.connect(b);
  await send(at, id, 'Một');
  let box = await api.http(path, b);
  assert.equal(box.conversations[0].peer.online, true);
  assert.equal(box.totalUnread, 1);
  const otherB = await api.connect(b);
  bt.disconnect();
  assert.equal((await api.http(path, a)).conversations[0].peer.online, true);
  const offline = once(at, 'chat:presence', { signal: AbortSignal.timeout(5000) });
  otherB.disconnect();
  assert.deepEqual((await offline)[0], { userId: b.id, online: false });
  await send(at, id, 'Hai');
  box = await api.http(path, b);
  assert.equal(box.totalUnread, 2);
  assert.equal(box.conversations[0].unread, 2);
  const online = once(at, 'chat:presence', { signal: AbortSignal.timeout(5000) });
  const back = await api.connect(b);
  assert.deepEqual((await online)[0], { userId: b.id, online: true });
  const synced = await api.http(`${path}/${id}/messages?after=0`, b);
  assert.deepEqual(synced.messages.map((m) => m.content), ['Một', 'Hai']);
  assert.equal((await api.http(path, b)).totalUnread, 2);
  const inboxUpdate = once(back, 'chat:inbox', { signal: AbortSignal.timeout(5000) });
  await api.http(`${path}/${id}/read`, b, { through: 2 });
  await inboxUpdate;
  assert.deepEqual(await api.http(`${path}/${id}/read`, b, { through: 1 }), { lastReadSeq: 2 });
  await api.http(`${path}/${id}/read`, b, { through: 3 }, 400);
  assert.equal((await api.http(path, b)).totalUnread, 0);
  await send(at, id, 'Ba');
  assert.equal((await api.http(path, b)).totalUnread, 1);
});

test('paginates both directions, validates Unicode length and supports reconnect catch-up', async (context) => {
  const api = await setup(context);
  const a = await api.account();
  const b = await api.account();
  const { id } = await api.open(a, b);
  const at = await api.connect(a);
  const bt = await api.connect(b);
  await send(at, id, '🚀'.repeat(1001), randomUUID(), 400);
  await send(at, id, '   ', randomUUID(), 400);
  await send(at, id, '🚀'.repeat(1000));
  // Use both authenticated accounts so the socket rate limit stays active.
  for (let seq = 2; seq <= 36; seq++) {
    await send(seq % 2 ? at : bt, id, `Tin ${seq}`);
  }
  const latest = await api.http(`${path}/${id}/messages`, b);
  assert.equal(latest.messages.length, 30);
  assert.equal(latest.messages[0].seq, 7);
  assert.equal(latest.hasMore, true);
  const older = await api.http(`${path}/${id}/messages?before=7`, b);
  assert.deepEqual(older.messages.map((m) => m.seq), [1, 2, 3, 4, 5, 6]);
  assert.equal(older.messages[0].content, '🚀'.repeat(1000));
  const catchUp1 = await api.http(`${path}/${id}/messages?after=0`, b);
  assert.equal(catchUp1.messages.at(-1).seq, 30);
  assert.equal(catchUp1.hasMore, true);
  const catchUp2 = await api.http(`${path}/${id}/messages?after=30`, b);
  assert.deepEqual(catchUp2.messages.map((m) => m.seq), [31, 32, 33, 34, 35, 36]);
  assert.equal(catchUp2.hasMore, false);
});

test('an expired or revoked access session cannot receive or send chat', async (context) => {
  const api = await setup(context, 4);
  const a = await api.account();
  const b = await api.account();
  const { id } = await api.open(a, b);
  const bt = await api.connect(b);
  const disconnect = once(bt, 'disconnect', { signal: AbortSignal.timeout(6000) });
  await api.http('/api/auth/logout', null, { refreshToken: b.refreshToken }, 204);
  bt.emit('chat:send', { conversationId: id, content: 'blocked', clientMessageId: randomUUID() }, () => {});
  await disconnect;
  assert.equal((await api.connect(b, true)).data.status, 401);
  const claims = JSON.parse(Buffer.from(a.accessToken.split('.')[1], 'base64url'));
  await delay(Math.max(0, claims.exp * 1000 - Date.now() + 20));
  assert.equal((await api.connect(a, true)).data.status, 401);
  const [[{ count }]] = await pool.execute('SELECT COUNT(*) + 0e0 AS count FROM chat_messages WHERE conversation_id = CAST(? AS UNSIGNED)', [id]);
  assert.equal(count, 0);
});
