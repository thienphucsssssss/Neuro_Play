CREATE TABLE IF NOT EXISTS chat_conversations (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_low_id BIGINT UNSIGNED NOT NULL,
  user_high_id BIGINT UNSIGNED NOT NULL,
  last_seq INT UNSIGNED NOT NULL DEFAULT 0,
  last_activity BIGINT UNSIGNED NOT NULL DEFAULT 0,
  UNIQUE KEY chat_pair (user_low_id, user_high_id),
  CHECK (user_low_id < user_high_id),
  FOREIGN KEY (user_low_id) REFERENCES users (id),
  FOREIGN KEY (user_high_id) REFERENCES users (id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS chat_members (
  conversation_id BIGINT UNSIGNED NOT NULL,
  user_id BIGINT UNSIGNED NOT NULL,
  last_read_seq INT UNSIGNED NOT NULL DEFAULT 0,
  PRIMARY KEY (conversation_id, user_id),
  KEY member_inbox (user_id, conversation_id),
  FOREIGN KEY (conversation_id) REFERENCES chat_conversations (id) ON DELETE CASCADE,
  FOREIGN KEY (user_id) REFERENCES users (id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS chat_messages (
  conversation_id BIGINT UNSIGNED NOT NULL,
  seq INT UNSIGNED NOT NULL,
  sender_id BIGINT UNSIGNED NOT NULL,
  receiver_id BIGINT UNSIGNED NOT NULL,
  client_message_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  content TEXT NOT NULL,
  created_at BIGINT UNSIGNED NOT NULL,
  PRIMARY KEY (conversation_id, seq),
  UNIQUE KEY chat_send_id (conversation_id, sender_id, client_message_id),
  KEY chat_unread (receiver_id, conversation_id, seq),
  FOREIGN KEY (conversation_id, sender_id) REFERENCES chat_members (conversation_id, user_id) ON DELETE CASCADE,
  FOREIGN KEY (conversation_id, receiver_id) REFERENCES chat_members (conversation_id, user_id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
