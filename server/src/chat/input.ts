export class ChatError extends Error {
  readonly status: number;
  constructor(status: number, message: string) {
    super(message);
    this.status = status;
  }
}

export function validId(value: unknown): value is string {
  return typeof value === 'string' && /^[1-9][0-9]{0,19}$/.test(value) &&
    (value.length < 20 || value <= '18446744073709551615');
}

export function seqNumber(value: unknown): value is number {
  return typeof value === 'number' && Number.isInteger(value) && value >= 0 && value <= 0xffff_ffff;
}

export function record(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

export function chatInput(value: unknown) {
  if (!record(value)) throw new ChatError(400, 'Tin nhắn không hợp lệ.');
  const { conversationId, clientMessageId, content } = value;
  if (!validId(conversationId) || typeof clientMessageId !== 'string' ||
      !/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/.test(clientMessageId) ||
      typeof content !== 'string') {
    throw new ChatError(400, 'Tin nhắn không hợp lệ.');
  }
  const trimmed = content.replace(/\r\n?/g, '\n').trim();
  if (!trimmed || [...trimmed].length > 1000 || /[\u0000-\u0008\u000b-\u001f\p{Cs}]/u.test(trimmed)) {
    throw new ChatError(400, 'Tin nhắn cần từ 1 đến 1.000 ký tự hợp lệ.');
  }
  return { conversationId, clientMessageId, content: trimmed };
}
