CREATE TABLE IF NOT EXISTS badge_showcase (
  user_id BIGINT UNSIGNED NOT NULL,
  slot TINYINT UNSIGNED NOT NULL CHECK (slot BETWEEN 1 AND 3),
  badge_id VARCHAR(32) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  PRIMARY KEY (user_id, slot),
  UNIQUE KEY badge_showcase_choice (user_id, badge_id),
  FOREIGN KEY (user_id, badge_id) REFERENCES badge_progress(user_id, badge_id) ON DELETE CASCADE
) ENGINE=InnoDB;
