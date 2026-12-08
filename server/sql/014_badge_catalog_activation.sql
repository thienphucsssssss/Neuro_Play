CREATE TABLE IF NOT EXISTS badge_catalog_activations (
  version SMALLINT UNSIGNED PRIMARY KEY,
  cutoff_at TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3)
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS badge_weekly_goal_history (
  id BIGINT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
  user_id BIGINT UNSIGNED NOT NULL,
  goal TINYINT UNSIGNED NOT NULL CHECK (goal BETWEEN 1 AND 99),
  changed_at TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  KEY badge_weekly_goal_changes (user_id, changed_at, id),
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE IF NOT EXISTS badge_weekly_goal_due (
  user_id BIGINT UNSIGNED PRIMARY KEY,
  due_at TIMESTAMP(3) NOT NULL,
  KEY badge_weekly_goal_due_order (due_at, user_id),
  FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
) ENGINE=InnoDB;

INSERT INTO badge_catalog_activations (version) VALUES (2)
ON DUPLICATE KEY UPDATE version = badge_catalog_activations.version;

-- Existing settings are known from this cutoff onward. There is no history for older weeks.
INSERT INTO badge_weekly_goal_history (user_id, goal, changed_at)
SELECT p.user_id, p.weekly_goal, r.cutoff_at
FROM profile_preferences p JOIN badge_catalog_activations r ON r.version = 2
LEFT JOIN badge_weekly_goal_history h ON h.user_id = p.user_id
WHERE p.weekly_goal IS NOT NULL AND h.user_id IS NULL;

-- Synced accounts must replay once for the newly enabled badges, even without a new game.
INSERT INTO badge_dirty_accounts (user_id)
SELECT a.user_id FROM badge_accounts a
JOIN badge_catalog_activations r ON r.version = 2 AND a.synced_at <= r.cutoff_at
UNION
SELECT p.user_id FROM profile_preferences p LEFT JOIN badge_accounts a ON a.user_id = p.user_id
WHERE p.weekly_goal IS NOT NULL AND a.user_id IS NULL
ON DUPLICATE KEY UPDATE queued_at = badge_dirty_accounts.queued_at;
