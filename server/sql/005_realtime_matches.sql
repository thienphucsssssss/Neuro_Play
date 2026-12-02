-- Match timestamps are Unix milliseconds from the server clock.
CREATE TABLE IF NOT EXISTS matches (
  id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin PRIMARY KEY,
  difficulty ENUM('easy', 'medium', 'hard') NOT NULL,
  seed VARCHAR(64) CHARACTER SET ascii NOT NULL,
  puzzle CHAR(81) CHARACTER SET ascii NOT NULL,
  status ENUM('invited', 'waiting', 'countdown', 'playing', 'ended') NOT NULL,
  reason ENUM('declined', 'cancelled', 'invite_expired', 'ready_expired',
    'completed', 'forfeit', 'disconnected', 'deadline', 'no_contest'),
  revision INT UNSIGNED NOT NULL DEFAULT 1,
  created_at BIGINT UNSIGNED NOT NULL,
  invite_until BIGINT UNSIGNED NOT NULL,
  ready_until BIGINT UNSIGNED,
  starts_at BIGINT UNSIGNED,
  deadline_at BIGINT UNSIGNED,
  ended_at BIGINT UNSIGNED,
  winner_id BIGINT UNSIGNED,
  KEY pending_matches (status, invite_until),
  KEY recent_matches (ended_at),
  FOREIGN KEY (winner_id) REFERENCES users (id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS match_players (
  match_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  user_id BIGINT UNSIGNED NOT NULL,
  role ENUM('host', 'guest') NOT NULL,
  board CHAR(81) CHARACTER SET ascii NOT NULL,
  ready BOOLEAN NOT NULL DEFAULT FALSE,
  move_no INT UNSIGNED NOT NULL DEFAULT 0,
  mistakes INT UNSIGNED NOT NULL DEFAULT 0,
  last_seen BIGINT UNSIGNED,
  duration_sec INT UNSIGNED,
  score INT UNSIGNED,
  PRIMARY KEY (match_id, user_id),
  UNIQUE KEY match_role (match_id, role),
  KEY user_matches (user_id, role, match_id),
  FOREIGN KEY (match_id) REFERENCES matches (id) ON DELETE CASCADE,
  FOREIGN KEY (user_id) REFERENCES users (id)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS match_invite_requests (
  host_id BIGINT UNSIGNED NOT NULL,
  request_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  match_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  PRIMARY KEY (host_id, request_id),
  FOREIGN KEY (match_id, host_id) REFERENCES match_players (match_id, user_id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS active_match_players (
  user_id BIGINT UNSIGNED PRIMARY KEY,
  match_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  FOREIGN KEY (match_id, user_id) REFERENCES match_players (match_id, user_id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS match_moves (
  match_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  user_id BIGINT UNSIGNED NOT NULL,
  move_no INT UNSIGNED NOT NULL,
  cell_index TINYINT UNSIGNED NOT NULL,
  digit TINYINT UNSIGNED NOT NULL,
  PRIMARY KEY (match_id, user_id, move_no),
  FOREIGN KEY (match_id, user_id) REFERENCES match_players (match_id, user_id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS match_results (
  match_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  user_id BIGINT UNSIGNED NOT NULL,
  outcome ENUM('win', 'loss', 'draw', 'cancelled') NOT NULL,
  duration_sec INT UNSIGNED,
  mistakes INT UNSIGNED NOT NULL,
  score INT UNSIGNED,
  elo_before INT NOT NULL,
  elo_after INT NOT NULL,
  PRIMARY KEY (match_id, user_id),
  FOREIGN KEY (match_id, user_id) REFERENCES match_players (match_id, user_id) ON DELETE CASCADE
) ENGINE=InnoDB;

SET @neuro_week9_elo_ddl = IF(
  EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = DATABASE() AND table_name = 'users' AND column_name = 'elo'
  ),
  'SELECT 1',
  'ALTER TABLE users ADD COLUMN elo INT NOT NULL DEFAULT 1000'
);
PREPARE neuro_week9_elo FROM @neuro_week9_elo_ddl;
EXECUTE neuro_week9_elo;
DEALLOCATE PREPARE neuro_week9_elo;
