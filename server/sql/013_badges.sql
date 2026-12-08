-- Fix the rollout boundary once. A rerun preserves both the cutoff and the backfill cursor.
CREATE TABLE IF NOT EXISTS badge_rollout (
  id TINYINT UNSIGNED PRIMARY KEY CHECK (id = 1),
  cutoff_at TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  backfill_max_user_id BIGINT UNSIGNED NOT NULL,
  backfill_cursor BIGINT UNSIGNED NOT NULL DEFAULT 0
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS badge_accounts (
  user_id BIGINT UNSIGNED PRIMARY KEY,
  synced_at TIMESTAMP(3) NOT NULL,
  equipped_frame_id VARCHAR(32) CHARACTER SET ascii COLLATE ascii_bin NULL,
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS badge_dirty_accounts (
  user_id BIGINT UNSIGNED PRIMARY KEY,
  queued_at TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  KEY badge_work_order (queued_at, user_id),
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS badge_progress (
  user_id BIGINT UNSIGNED NOT NULL,
  badge_id VARCHAR(32) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  metric_value BIGINT UNSIGNED NULL,
  tier TINYINT UNSIGNED NOT NULL CHECK (tier <= 3),
  PRIMARY KEY (user_id, badge_id),
  FOREIGN KEY (user_id) REFERENCES badge_accounts(user_id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS badge_tiers (
  user_id BIGINT UNSIGNED NOT NULL,
  badge_id VARCHAR(32) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  tier TINYINT UNSIGNED NOT NULL CHECK (tier BETWEEN 1 AND 3),
  unlocked_at TIMESTAMP(3) NOT NULL,
  claimed_at TIMESTAMP(3) NULL,
  xp SMALLINT UNSIGNED NOT NULL,
  PRIMARY KEY (user_id, badge_id, tier),
  FOREIGN KEY (user_id, badge_id) REFERENCES badge_progress(user_id, badge_id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS badge_presentations (
  event_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin PRIMARY KEY,
  user_id BIGINT UNSIGNED NOT NULL,
  badge_id VARCHAR(32) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  source_key VARCHAR(64) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  previous_tier TINYINT UNSIGNED NOT NULL,
  tier TINYINT UNSIGNED NOT NULL,
  xp SMALLINT UNSIGNED NOT NULL,
  state ENUM('pending', 'deferred', 'acknowledged') NOT NULL DEFAULT 'pending',
  unlocked_at TIMESTAMP(3) NOT NULL,
  badge_xp_after_claim SMALLINT UNSIGNED NULL,
  CONSTRAINT badge_presentation_tiers CHECK (tier BETWEEN 1 AND 3 AND tier > previous_tier),
  UNIQUE KEY badge_source (user_id, badge_id, source_key, tier),
  KEY badge_user_presentations (user_id, state, unlocked_at, event_id),
  FOREIGN KEY (user_id, badge_id) REFERENCES badge_progress(user_id, badge_id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS badge_backfill_notices (
  user_id BIGINT UNSIGNED PRIMARY KEY,
  event_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin NOT NULL UNIQUE,
  badge_count SMALLINT UNSIGNED NOT NULL,
  acknowledged_at TIMESTAMP(3) NULL,
  FOREIGN KEY (user_id) REFERENCES badge_accounts(user_id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS badge_friend_history (
  user_id BIGINT UNSIGNED NOT NULL,
  friend_user_id BIGINT UNSIGNED NOT NULL,
  first_accepted_at TIMESTAMP(3) NOT NULL,
  PRIMARY KEY (user_id, friend_user_id),
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;

INSERT INTO badge_rollout (id, backfill_max_user_id)
SELECT 1, COALESCE(MAX(id), 0) FROM users
ON DUPLICATE KEY UPDATE id = badge_rollout.id;

INSERT INTO badge_friend_history (user_id, friend_user_id, first_accepted_at)
SELECT user_low, user_high, accepted_at FROM friendships WHERE accepted_at IS NOT NULL
ON DUPLICATE KEY UPDATE first_accepted_at = badge_friend_history.first_accepted_at;

INSERT INTO badge_friend_history (user_id, friend_user_id, first_accepted_at)
SELECT user_high, user_low, accepted_at FROM friendships WHERE accepted_at IS NOT NULL
ON DUPLICATE KEY UPDATE first_accepted_at = badge_friend_history.first_accepted_at;
