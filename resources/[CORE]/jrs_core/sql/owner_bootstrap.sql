-- Owner bootstrap state. No account identifiers are shipped in this schema.
CREATE TABLE IF NOT EXISTS `jrs_core_bootstrap` (
  `id` TINYINT UNSIGNED NOT NULL,
  `state` VARCHAR(16) NOT NULL DEFAULT 'available',
  `owner_identifier` VARCHAR(50) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NULL DEFAULT NULL,
  `claimed_at` TIMESTAMP NULL DEFAULT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
