CREATE TABLE IF NOT EXISTS rubik_ranked_progress (
  session_id BIGINT UNSIGNED PRIMARY KEY,
  facelets CHAR(54) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
  move_no INT UNSIGNED NOT NULL DEFAULT 0,
  last_move VARCHAR(2) CHARACTER SET ascii COLLATE ascii_bin,
  hints_used INT UNSIGNED NOT NULL DEFAULT 0,
  hint_move VARCHAR(2) CHARACTER SET ascii COLLATE ascii_bin,
  CONSTRAINT rubik_ranked_progress_session FOREIGN KEY (session_id)
    REFERENCES game_sessions (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
