-- Existing bank_users and inventory storage identifiers are preserved.
CREATE TABLE IF NOT EXISTS bank_users (
 id INT NOT NULL AUTO_INCREMENT PRIMARY KEY,
 name VARCHAR(50) NOT NULL, identifier VARCHAR(50) NOT NULL, charidentifier INT NOT NULL,
 money DOUBLE(22,2) NOT NULL DEFAULT 0, gold DOUBLE(22,2) NOT NULL DEFAULT 0,
 items LONGTEXT DEFAULT '[]', invspace INT NOT NULL DEFAULT 10,
 UNIQUE KEY jrs_bank_account (charidentifier,name)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
CREATE TABLE IF NOT EXISTS jrs_bank_ledger (
 id BIGINT NOT NULL AUTO_INCREMENT PRIMARY KEY, charidentifier INT NOT NULL,
 identifier VARCHAR(80) NOT NULL, branch VARCHAR(50) NOT NULL, destination VARCHAR(50) DEFAULT NULL,
 action VARCHAR(16) NOT NULL, currency VARCHAR(8) NOT NULL, amount DECIMAL(16,2) NOT NULL,
 received DECIMAL(16,2) NOT NULL DEFAULT 0, status VARCHAR(24) NOT NULL DEFAULT 'prepared',
 created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
 INDEX jrs_bank_history (charidentifier,id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
