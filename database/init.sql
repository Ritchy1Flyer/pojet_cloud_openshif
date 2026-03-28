-- =============================================================================
-- init.sql — Initialisation de la base de données MySQL pour VM3
-- Projet : Architecture Réseau 3-Tiers sur OpenShift
-- Exécuter : sudo mysql -u root -p < init.sql
-- =============================================================================

-- Créer la base de données
CREATE DATABASE IF NOT EXISTS appdb
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_unicode_ci;

USE appdb;

-- =============================================================================
-- UTILISATEUR MySQL pour l'application web (VM2)
-- CRITIQUE : Accessible uniquement depuis le réseau LAN (192.168.10.%)
-- VM2 est dans la DMZ (192.168.100.x) — accès via VM1 (routage LAN)
-- =============================================================================

-- Créer l'utilisateur 'webuser' accessible depuis le LAN
CREATE USER IF NOT EXISTS 'webuser'@'192.168.10.%'
    IDENTIFIED BY 'SecurePass123!';

-- Donner les droits uniquement sur la base appdb
GRANT SELECT, INSERT, UPDATE, DELETE ON appdb.* TO 'webuser'@'192.168.10.%';

-- Utilisateur admin local (pour maintenance depuis VM1)
CREATE USER IF NOT EXISTS 'admin'@'192.168.10.1'
    IDENTIFIED BY 'AdminSecure456!';
GRANT ALL PRIVILEGES ON appdb.* TO 'admin'@'192.168.10.1';

-- Appliquer les changements
FLUSH PRIVILEGES;

-- =============================================================================
-- TABLES DE L'APPLICATION
-- =============================================================================

-- Table des utilisateurs
CREATE TABLE IF NOT EXISTS users (
    id         INT           AUTO_INCREMENT PRIMARY KEY,
    name       VARCHAR(100)  NOT NULL,
    email      VARCHAR(255)  NOT NULL UNIQUE,
    role       ENUM('user', 'admin') DEFAULT 'user',
    created_at TIMESTAMP     DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP     DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    INDEX idx_email (email),
    INDEX idx_created (created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Table des produits/items (exemple)
CREATE TABLE IF NOT EXISTS items (
    id          INT           AUTO_INCREMENT PRIMARY KEY,
    name        VARCHAR(200)  NOT NULL,
    description TEXT,
    price       DECIMAL(10,2) DEFAULT 0.00,
    stock       INT           DEFAULT 0,
    created_at  TIMESTAMP     DEFAULT CURRENT_TIMESTAMP,
    INDEX idx_name (name)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Table des logs d'accès (pour audit)
CREATE TABLE IF NOT EXISTS access_logs (
    id         INT          AUTO_INCREMENT PRIMARY KEY,
    user_id    INT,
    action     VARCHAR(100) NOT NULL,
    ip_address VARCHAR(45),
    user_agent TEXT,
    created_at TIMESTAMP    DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE SET NULL,
    INDEX idx_created (created_at),
    INDEX idx_user (user_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- =============================================================================
-- DONNÉES INITIALES
-- =============================================================================

-- Insérer des utilisateurs de test
INSERT IGNORE INTO users (name, email, role) VALUES
    ('Administrateur', 'admin@projet.local', 'admin'),
    ('Utilisateur Test', 'user@projet.local', 'user'),
    ('Dr. BABOU', 'babou@universite.sn', 'admin');

-- Insérer des items de test
INSERT IGNORE INTO items (name, description, price, stock) VALUES
    ('Produit Alpha', 'Premier produit de test', 29.99, 100),
    ('Produit Beta',  'Deuxième produit de test', 49.99, 50),
    ('Produit Gamma', 'Troisième produit de test', 9.99, 200);

-- =============================================================================
-- VÉRIFICATION
-- =============================================================================
SELECT '====== Initialisation terminée ======' AS status;
SELECT 'Base de données appdb créée' AS info;
SELECT CONCAT('Tables créées : ', COUNT(*)) AS tables
FROM information_schema.tables
WHERE table_schema = 'appdb';
SELECT CONCAT('Utilisateurs MySQL : ', COUNT(*)) AS mysql_users
FROM mysql.user
WHERE User IN ('webuser', 'admin');
SELECT '=====================================' AS status;
