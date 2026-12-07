-- Keep the existing Sudoku match lifecycle and ledger, with a separate Caro board and rating.
SET @neuro_match_game_ddl = IF(
  EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = DATABASE() AND table_name = 'matches' AND column_name = 'game'
  ),
  'SELECT 1',
  'ALTER TABLE matches ADD COLUMN game ENUM(''sudoku'', ''caro'') NOT NULL DEFAULT ''sudoku'''
);
PREPARE neuro_match_game FROM @neuro_match_game_ddl;
EXECUTE neuro_match_game;
DEALLOCATE PREPARE neuro_match_game;

CREATE TABLE IF NOT EXISTS caro_match_state (
  match_id CHAR(36) CHARACTER SET ascii COLLATE ascii_bin PRIMARY KEY,
  board CHAR(225) CHARACTER SET ascii NOT NULL,
  move_no SMALLINT UNSIGNED NOT NULL DEFAULT 0,
  last_cell TINYINT UNSIGNED NULL,
  CONSTRAINT caro_state_match FOREIGN KEY (match_id) REFERENCES matches(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS caro_ratings (
  user_id BIGINT UNSIGNED PRIMARY KEY,
  elo INT NOT NULL DEFAULT 1000,
  rated_matches INT UNSIGNED NOT NULL DEFAULT 0,
  KEY caro_elo (elo DESC, user_id),
  CONSTRAINT caro_rating_user FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;
