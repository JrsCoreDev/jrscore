-- JRS Character database installation / upgrade
CREATE TABLE IF NOT EXISTS `jrs_character_creator` (
  `id` INT NOT NULL AUTO_INCREMENT,
  `charid` INT NOT NULL,
  `peddata` LONGTEXT NOT NULL,
  `informations` LONGTEXT NOT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `jrs_character_creator_charid_unique` (`charid`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Character role-play profile fields
-- Adds role-play profile fields used by the integrated character creator.
-- This migration does not delete or modify existing character data.

ALTER TABLE `jrs_characters`
    ADD COLUMN IF NOT EXISTS `dateofbirth` DATE NULL;

ALTER TABLE `jrs_characters`
    ADD COLUMN IF NOT EXISTS `nickname` VARCHAR(50)
    CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci NOT NULL DEFAULT '';

ALTER TABLE `jrs_characters`
    ADD COLUMN IF NOT EXISTS `occupation` VARCHAR(80)
    CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci NOT NULL DEFAULT '';

-- Playtime aging fields.
ALTER TABLE `jrs_characters`
    ADD COLUMN IF NOT EXISTS `playtime_seconds` BIGINT UNSIGNED NOT NULL DEFAULT 0;

ALTER TABLE `jrs_characters`
    ADD COLUMN IF NOT EXISTS `base_age` SMALLINT UNSIGNED NULL DEFAULT NULL;

ALTER TABLE `jrs_characters`
    ADD COLUMN IF NOT EXISTS `age_years` SMALLINT UNSIGNED NULL DEFAULT NULL;


-- ---------------------------------------------------------------------------
-- v4.4.0 server features. Every statement is idempotent (safe to re-run); the
-- resource also runs the same statements on start, so importing is optional
-- when the database user may CREATE/ALTER. Requires MariaDB (IF NOT EXISTS).
-- ---------------------------------------------------------------------------

-- Soft delete: a row here hides the character; the jrs_characters row stays
-- untouched until purge_at passes (or /charpurge).
CREATE TABLE IF NOT EXISTS `jrs_character_softdelete` (
  `charid` INT NOT NULL,
  `identifier` VARCHAR(128) NOT NULL,
  `firstname` VARCHAR(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci NOT NULL DEFAULT '',
  `lastname` VARCHAR(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_general_ci NOT NULL DEFAULT '',
  `deleted_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `purge_at` DATETIME NULL DEFAULT NULL,
  `deleted_by` VARCHAR(128) NOT NULL DEFAULT '',
  `reason` VARCHAR(64) NOT NULL DEFAULT '',
  PRIMARY KEY (`charid`),
  KEY `jrs_character_softdelete_identifier_idx` (`identifier`),
  KEY `jrs_character_softdelete_purge_idx` (`purge_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Appearance snapshots (previous state captured before every save).
CREATE TABLE IF NOT EXISTS `jrs_character_appearance_history` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `charid` INT NOT NULL,
  `reason` VARCHAR(32) NOT NULL DEFAULT 'save',
  `actor` VARCHAR(128) NOT NULL DEFAULT '',
  `peddata` LONGTEXT NULL,
  `skin` LONGTEXT NULL,
  `comp` LONGTEXT NULL,
  `hairstyle` LONGTEXT NULL,
  `overlays` LONGTEXT NULL,
  `permanentoverlay` LONGTEXT NULL,
  `barber_outfit_id` VARCHAR(64) NULL,
  `clothes` LONGTEXT NULL,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `jrs_character_appearance_history_char_idx` (`charid`, `id`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Structured audit trail (no IPs, tokens or secrets).
CREATE TABLE IF NOT EXISTS `jrs_character_audit` (
  `id` BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
  `created_at` TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `event` VARCHAR(48) NOT NULL,
  `identifier` VARCHAR(128) NULL,
  `charid` INT NULL,
  `details` TEXT NULL,
  PRIMARY KEY (`id`),
  KEY `jrs_character_audit_created_idx` (`created_at`),
  KEY `jrs_character_audit_char_idx` (`charid`),
  KEY `jrs_character_audit_identifier_idx` (`identifier`, `created_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Index for the per-account character list / count (a duplicate index only
-- wastes space if jrs_core already indexes jrs_characters.identifier).
ALTER TABLE `jrs_characters` ADD INDEX IF NOT EXISTS `jrs_characters_identifier_idx` (`identifier`);
