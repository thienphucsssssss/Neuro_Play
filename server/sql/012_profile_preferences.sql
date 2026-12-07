CREATE TABLE IF NOT EXISTS profile_preferences (
  user_id BIGINT UNSIGNED PRIMARY KEY,
  avatar_character ENUM('minh', 'an', 'linh', 'robot') NULL,
  avatar_jpeg BLOB NULL,
  weekly_goal TINYINT UNSIGNED NULL,
  share_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  CONSTRAINT profile_preferences_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT profile_weekly_goal CHECK (weekly_goal BETWEEN 1 AND 99),
  CONSTRAINT profile_single_avatar CHECK (avatar_character IS NULL OR avatar_jpeg IS NULL)
) ENGINE=InnoDB;
