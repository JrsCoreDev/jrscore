-- Copyright (c) JRS. Same horse schema as JRS Core; preserves existing tables.
CREATE TABLE IF NOT EXISTS `player_horses` (
  `id` INT(11) NOT NULL AUTO_INCREMENT,
  `identifier` VARCHAR(50) NOT NULL,
  `charid` INT(11) NOT NULL,
  `selected` INT(11) NOT NULL DEFAULT 0,
  `name` VARCHAR(100) NOT NULL,
  `model` VARCHAR(100) NOT NULL,
  `components` VARCHAR(5000) NOT NULL DEFAULT '{}',
  `gender` ENUM('male', 'female') DEFAULT 'male',
  `xp` INT(11) NOT NULL DEFAULT 0,
  `captured` INT(11) NOT NULL DEFAULT 0,
  `born` DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `health` INT(11) NOT NULL DEFAULT 50,
  `stamina` INT(11) NOT NULL DEFAULT 50,
  `writhe` INT(11) NOT NULL DEFAULT 0,
  `dead` INT(11) NOT NULL DEFAULT 0,
  PRIMARY KEY (`id`),
  KEY `idx_charid` (`charid`),
  KEY `idx_identifier` (`identifier`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
