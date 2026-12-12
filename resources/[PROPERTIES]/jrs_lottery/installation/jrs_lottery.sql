CREATE TABLE IF NOT EXISTS `jrs_lottery_state` (
  `id` TINYINT UNSIGNED NOT NULL,
  `round_id` BIGINT UNSIGNED NOT NULL DEFAULT 1,
  `next_draw` BIGINT UNSIGNED NOT NULL,
  `jackpot` DECIMAL(12,2) NOT NULL DEFAULT 0.00,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `jrs_lottery_tickets` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `round_id` BIGINT UNSIGNED NOT NULL,
  `identifier` VARCHAR(128) NOT NULL,
  `char_id` BIGINT UNSIGNED NOT NULL,
  `firstname` VARCHAR(100) NOT NULL,
  `lastname` VARCHAR(100) NOT NULL,
  `price` DECIMAL(12,2) NOT NULL,
  `status` VARCHAR(16) NOT NULL DEFAULT 'preparing',
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `round_status` (`round_id`,`status`),
  KEY `owner_round` (`identifier`,`char_id`,`round_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `jrs_lottery_draws` (
  `round_id` BIGINT UNSIGNED NOT NULL,
  `ticket_id` BIGINT UNSIGNED NULL,
  `winner_name` VARCHAR(201) NULL,
  `amount` DECIMAL(12,2) NOT NULL DEFAULT 0.00,
  `drawn_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`round_id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

CREATE TABLE IF NOT EXISTS `jrs_lottery_rewards` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `round_id` BIGINT UNSIGNED NOT NULL,
  `identifier` VARCHAR(128) NOT NULL,
  `char_id` BIGINT UNSIGNED NOT NULL,
  `amount` DECIMAL(12,2) NOT NULL,
  `status` VARCHAR(16) NOT NULL DEFAULT 'pending',
  `claim_token` VARCHAR(80) NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `paid_at` TIMESTAMP NULL,
  PRIMARY KEY (`id`),
  UNIQUE KEY `one_reward_per_draw` (`round_id`),
  KEY `owner_status` (`identifier`,`char_id`,`status`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;

