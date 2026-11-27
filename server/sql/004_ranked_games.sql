CREATE TABLE IF NOT EXISTS ranked_game_progress (
  session_id BIGINT UNSIGNED PRIMARY KEY,
  board JSON NOT NULL,
  move_no INT UNSIGNED NOT NULL DEFAULT 0,
  last_cell_index SMALLINT UNSIGNED,
  computer_cell_index SMALLINT UNSIGNED,
  elapsed_sec INT UNSIGNED NOT NULL DEFAULT 0,
  outcome ENUM('solved', 'win', 'draw', 'loss'),
  resolved_at TIMESTAMP(3),
  CONSTRAINT ranked_game_progress_session FOREIGN KEY (session_id)
    REFERENCES game_sessions (id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
