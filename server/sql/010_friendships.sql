CREATE TABLE IF NOT EXISTS friendships (
  user_low BIGINT UNSIGNED NOT NULL,
  user_high BIGINT UNSIGNED NOT NULL,
  requested_by_low BOOLEAN NOT NULL,
  accepted_at TIMESTAMP(3) NULL,
  created_at TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (user_low, user_high),
  KEY friendships_high (user_high, user_low),
  CONSTRAINT friendships_low_user FOREIGN KEY (user_low) REFERENCES users(id) ON DELETE CASCADE,
  CONSTRAINT friendships_high_user FOREIGN KEY (user_high) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
