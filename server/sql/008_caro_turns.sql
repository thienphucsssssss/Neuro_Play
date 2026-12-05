CREATE TABLE IF NOT EXISTS caro_turns (
  session_id BIGINT UNSIGNED NOT NULL,
  move_no INT UNSIGNED NOT NULL,
  player_cell TINYINT UNSIGNED NOT NULL,
  computer_cell TINYINT UNSIGNED,
  PRIMARY KEY (session_id, move_no),
  FOREIGN KEY (session_id) REFERENCES game_sessions (id) ON DELETE CASCADE,
  CHECK (move_no BETWEEN 1 AND 113),
  CHECK (player_cell < 225),
  CHECK (computer_cell IS NULL OR computer_cell < 225)
) ENGINE=InnoDB;
