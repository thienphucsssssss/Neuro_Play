import type { Pool, PoolConnection, RowDataPacket } from 'mysql2/promise';
import { transact } from '../config/transaction.ts';
import { ChatError } from './input.ts';

export interface ChatMessage {
  conversationId: string;
  seq: number;
  senderId: string;
  clientMessageId: string;
  content: string;
  createdAt: number;
}

interface InboxRow extends RowDataPacket {
  id: string;
  userId: string;
  username: string;
  displayName: string;
  avatarUrl: string | null;
  lastSeq: number;
  lastReadSeq: number;
  lastActivity: number;
  preview: string | null;
  unread: number;
}

const summary = `
  SELECT CAST(c.id AS CHAR) AS id, CAST(u.id AS CHAR) AS userId,
    u.username, u.display_name AS displayName, u.avatar_url AS avatarUrl,
    c.last_seq AS lastSeq, me.last_read_seq AS lastReadSeq,
    c.last_activity + 0e0 AS lastActivity, m.content AS preview,
    (SELECT COUNT(*) + 0e0 FROM chat_messages unread
       WHERE unread.conversation_id = c.id AND unread.receiver_id = me.user_id
         AND unread.seq > me.last_read_seq) AS unread
  FROM chat_members me JOIN chat_conversations c ON c.id = me.conversation_id
  JOIN users u ON u.id = IF(me.user_id = c.user_low_id, c.user_high_id, c.user_low_id)
  LEFT JOIN chat_messages m ON m.conversation_id = c.id AND m.seq = c.last_seq
  WHERE me.user_id = CAST(? AS UNSIGNED)`;

const messageColumns = `CAST(conversation_id AS CHAR) AS conversationId, seq,
  CAST(sender_id AS CHAR) AS senderId, client_message_id AS clientMessageId,
  content, created_at + 0e0 AS createdAt`;

const missingChat = () => new ChatError(404, 'Không tìm thấy cuộc trò chuyện.');
const inboxSize = 20;
const historySize = 30;

async function member(db: Pool | PoolConnection, userId: string, id: string, lock = false) {
  if (lock) {
    // Take the conversation lock first, including when the two people send concurrently.
    const [[row]] = await db.execute<RowDataPacket[]>(
      `SELECT id FROM chat_conversations WHERE id = CAST(? AS UNSIGNED)
       AND CAST(? AS UNSIGNED) IN (user_low_id, user_high_id) FOR UPDATE`, [id, userId]);
    if (!row) throw missingChat();
  }
  const [[row]] = await db.execute<(RowDataPacket & {
    lastSeq: number; lastReadSeq: number; peer: string; lastActivity: number;
  })[]>(
    `SELECT c.last_seq AS lastSeq, p.last_read_seq AS lastReadSeq, c.last_activity + 0e0 AS lastActivity,
       CAST(IF(p.user_id = c.user_low_id, c.user_high_id, c.user_low_id) AS CHAR) AS peer
     FROM chat_conversations c JOIN chat_members p ON p.conversation_id = c.id
     WHERE c.id = CAST(? AS UNSIGNED) AND p.user_id = CAST(? AS UNSIGNED)`,
    [id, userId]);
  if (!row) throw missingChat();
  return row;
}

export class ChatStore {
  private readonly pool: Pool;
  online = (_userId: string) => false;
  publish = (_users: string[], _message?: ChatMessage) => {};

  constructor(pool: Pool) { this.pool = pool; }

  private view(row: InboxRow) {
    const { id, userId, username, displayName, avatarUrl, lastSeq, lastReadSeq, lastActivity, preview, unread } = row;
    return {
      id, peer: { id: userId, username, displayName, avatarUrl, online: lastSeq > 0 && this.online(userId) },
      lastSeq, lastReadSeq, lastActivity, preview, unread,
    };
  }

  async inbox(userId: string, cursor?: { activity: number; id: string }) {
    return transact(this.pool, async (db) => {
      const boundary = cursor
        ? 'AND (c.last_activity < ? OR (c.last_activity = ? AND c.id < CAST(? AS UNSIGNED)))' : '';
      const [rows] = await db.execute<InboxRow[]>(
        `${summary} AND c.last_seq > 0 ${boundary}
         ORDER BY c.last_activity DESC, c.id DESC LIMIT ${inboxSize + 1}`,
        cursor ? [userId, cursor.activity, cursor.activity, cursor.id] : [userId]);
      const [[{ totalUnread }]] = await db.execute<(RowDataPacket & { totalUnread: number })[]>(
        `SELECT COUNT(*) + 0e0 AS totalUnread
         FROM chat_members p JOIN chat_messages m
           ON m.conversation_id = p.conversation_id AND m.receiver_id = p.user_id
          AND m.seq > p.last_read_seq
         WHERE p.user_id = CAST(? AS UNSIGNED)`, [userId]);
      const last = rows[inboxSize - 1];
      return {
        conversations: rows.slice(0, inboxSize).map((row) => this.view(row)),
        totalUnread,
        nextCursor: rows.length > inboxSize ? `${last.lastActivity}:${last.id}` : null,
      };
    });
  }

  async open(userId: string, username: string) {
    const conversationId = await transact(this.pool, async (db) => {
      const [[peer]] = await db.execute<(RowDataPacket & { id: string })[]>(
        'SELECT CAST(id AS CHAR) AS id FROM users WHERE username = ?', [username]);
      if (!peer) throw new ChatError(404, 'Không tìm thấy tên tài khoản.');
      if (userId === peer.id) throw new ChatError(400, 'Hãy chọn một tài khoản khác.');
      const [low, high] = BigInt(userId) < BigInt(peer.id) ? [userId, peer.id] : [peer.id, userId];
      await db.execute(
        `INSERT INTO chat_conversations (user_low_id, user_high_id)
         VALUES (CAST(? AS UNSIGNED), CAST(? AS UNSIGNED)) ON DUPLICATE KEY UPDATE id = LAST_INSERT_ID(id)`,
        [low, high]);
      const [[{ id }]] = await db.query<(RowDataPacket & { id: string })[]>(
        'SELECT CAST(LAST_INSERT_ID() AS CHAR) AS id');
      await db.execute(
        `INSERT INTO chat_members (conversation_id, user_id)
         VALUES (CAST(? AS UNSIGNED), CAST(? AS UNSIGNED)), (CAST(? AS UNSIGNED), CAST(? AS UNSIGNED))
         ON DUPLICATE KEY UPDATE last_read_seq = chat_members.last_read_seq`, [id, low, id, high]);
      return id;
    });
    // A concurrent opener may have committed after the username lookup's snapshot was taken.
    const [[row]] = await this.pool.execute<InboxRow[]>(
      `${summary} AND c.id = CAST(? AS UNSIGNED)`, [userId, conversationId]);
    return this.view(row);
  }

  async history(userId: string, id: string, before?: number, after?: number) {
    return transact(this.pool, async (db) => {
      const chat = await member(db, userId, id);
      const bound = after !== undefined ? 'AND seq > ?' : before !== undefined ? 'AND seq < ?' : '';
      const cursor = after ?? before;
      const [rows] = await db.execute<(RowDataPacket & ChatMessage)[]>(
        `SELECT ${messageColumns} FROM chat_messages WHERE conversation_id = CAST(? AS UNSIGNED) ${bound}
         ORDER BY seq ${after === undefined ? 'DESC' : 'ASC'} LIMIT ${historySize + 1}`,
        cursor === undefined ? [id] : [id, cursor]);
      const messages = rows.slice(0, historySize);
      return {
        messages: after === undefined ? messages.reverse() : messages,
        hasMore: rows.length > historySize, lastReadSeq: chat.lastReadSeq,
        lastSeq: chat.lastSeq, online: chat.lastSeq > 0 && this.online(chat.peer),
      };
    });
  }

  async read(userId: string, id: string, through: number) {
    const receipt = await transact(this.pool, async (db) => {
      const { lastReadSeq, lastSeq } = await member(db, userId, id, true);
      if (through > lastSeq) throw new ChatError(400, 'Mốc đã đọc không hợp lệ.');
      if (through <= lastReadSeq) return { lastReadSeq, changed: false };
      await db.execute(
        `UPDATE chat_members SET last_read_seq = ?
         WHERE conversation_id = CAST(? AS UNSIGNED) AND user_id = CAST(? AS UNSIGNED)`, [through, id, userId]);
      return { lastReadSeq: through, changed: true };
    });
    if (receipt.changed) this.publish([userId]);
    return { lastReadSeq: receipt.lastReadSeq };
  }

  async send(userId: string, id: string, clientMessageId: string, content: string) {
    const { message, peer, changed } = await transact(this.pool, async (db) => {
      const { peer, lastSeq, lastActivity } = await member(db, userId, id, true);
      const [[prior]] = await db.execute<(RowDataPacket & ChatMessage)[]>(
        `SELECT ${messageColumns} FROM chat_messages WHERE conversation_id = CAST(? AS UNSIGNED)
           AND sender_id = CAST(? AS UNSIGNED) AND client_message_id = ?`, [id, userId, clientMessageId]);
      if (prior) {
        if (prior.content !== content) throw new ChatError(409, 'Mã gửi đã được dùng cho tin nhắn khác.');
        return { message: prior, peer, changed: false };
      }
      const seq = lastSeq + 1;
      const createdAt = Math.max(Date.now(), lastActivity);
      await db.execute(
        `INSERT INTO chat_messages (conversation_id, seq, sender_id, receiver_id, client_message_id, content, created_at)
         VALUES (CAST(? AS UNSIGNED), ?, CAST(? AS UNSIGNED), CAST(? AS UNSIGNED), ?, ?, ?)`,
        [id, seq, userId, peer, clientMessageId, content, createdAt]);
      await db.execute(
        'UPDATE chat_conversations SET last_seq = ?, last_activity = ? WHERE id = CAST(? AS UNSIGNED)',
        [seq, createdAt, id]);
      const message: ChatMessage = { conversationId: id, seq, senderId: userId, clientMessageId, content, createdAt };
      return { message, peer, changed: true };
    });
    if (changed) this.publish([userId, peer], message);
    return message;
  }

  async contacts(userId: string) {
    const [rows] = await this.pool.execute<(RowDataPacket & { userId: string })[]>(
      `SELECT CAST(IF(c.user_low_id = p.user_id, c.user_high_id, c.user_low_id) AS CHAR) AS userId
       FROM chat_members p JOIN chat_conversations c ON c.id = p.conversation_id
       WHERE p.user_id = CAST(? AS UNSIGNED) AND c.last_seq > 0`, [userId]);
    return rows.map((row) => row.userId);
  }
}
