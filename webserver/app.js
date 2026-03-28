/**
 * app.js — Application Node.js pour VM2 (Serveur Web)
 * Projet : Architecture Réseau 3-Tiers sur OpenShift
 *
 * Ce serveur Express se connecte à MySQL sur VM3 (LAN)
 * via la passerelle VM1 (firewall).
 *
 * Routes :
 *   GET /           → Page d'accueil
 *   GET /health     → Vérification de santé
 *   GET /db-test    → Test de connexion à la BDD
 *   GET /users      → Liste des utilisateurs (depuis BDD)
 *   POST /users     → Créer un utilisateur
 */

const express = require('express');
const mysql2  = require('mysql2/promise');
const os      = require('os');

const app  = express();
const PORT = 3000;

// Middleware
app.use(express.json());
app.use(express.urlencoded({ extended: true }));

// Logging simple
app.use((req, res, next) => {
  const now = new Date().toISOString();
  console.log(`[${now}] ${req.method} ${req.url} — IP: ${req.ip}`);
  next();
});

// Configuration de la connexion MySQL (VM3)
const dbConfig = {
  host     : process.env.DB_HOST     || '192.168.10.10',  // VM3 - réseau LAN
  port     : parseInt(process.env.DB_PORT || '3306'),
  user     : process.env.DB_USER     || 'webuser',
  password : process.env.DB_PASSWORD || 'SecurePass123!',
  database : process.env.DB_NAME     || 'appdb',
  waitForConnections: true,
  connectionLimit   : 10,
  queueLimit        : 0
};

// Pool de connexions
let pool;
(async () => {
  try {
    pool = mysql2.createPool(dbConfig);
    console.log(`Connexion MySQL configurée vers ${dbConfig.host}:${dbConfig.port}`);
  } catch (err) {
    console.error('Erreur initialisation pool MySQL:', err.message);
  }
})();

// ==========================================
// ROUTES
// ==========================================

/**
 * GET / — Page d'accueil
 */
app.get('/', (req, res) => {
  res.json({
    message    : 'Serveur Web opérationnel — Architecture 3-tiers',
    vm         : 'VM2 - Serveur Web (DMZ)',
    hostname   : os.hostname(),
    ip         : '192.168.100.10',
    zone       : 'DMZ - 192.168.100.0/24',
    timestamp  : new Date().toISOString(),
    services   : {
      webserver : 'Nginx (reverse proxy)',
      app       : 'Node.js + Express',
      database  : 'MySQL sur VM3 (192.168.10.10)'
    }
  });
});

/**
 * GET /health — Vérification de santé (pour monitoring)
 */
app.get('/health', (req, res) => {
  res.json({
    status    : 'OK',
    uptime    : process.uptime(),
    memory    : process.memoryUsage(),
    timestamp : new Date().toISOString()
  });
});

/**
 * GET /db-test — Tester la connexion à MySQL (VM3)
 */
app.get('/db-test', async (req, res) => {
  if (!pool) {
    return res.status(503).json({ error: 'Pool MySQL non initialisé' });
  }
  try {
    const [rows] = await pool.query('SELECT 1 AS connected, NOW() AS server_time');
    res.json({
      status      : 'Connexion MySQL réussie',
      db_host     : dbConfig.host,
      db_name     : dbConfig.database,
      server_time : rows[0].server_time,
      note        : 'VM3 accessible depuis VM2 via VM1 (LAN)'
    });
  } catch (err) {
    res.status(500).json({
      error   : 'Échec connexion MySQL',
      message : err.message,
      db_host : dbConfig.host
    });
  }
});

/**
 * GET /users — Récupérer tous les utilisateurs
 */
app.get('/users', async (req, res) => {
  if (!pool) {
    return res.status(503).json({ error: 'Base de données non disponible' });
  }
  try {
    const [rows] = await pool.query(
      'SELECT id, name, email, created_at FROM users ORDER BY created_at DESC'
    );
    res.json({ count: rows.length, users: rows });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

/**
 * POST /users — Créer un utilisateur
 * Body: { name: string, email: string }
 */
app.post('/users', async (req, res) => {
  const { name, email } = req.body;
  if (!name || !email) {
    return res.status(400).json({ error: 'Champs name et email requis' });
  }
  if (!pool) {
    return res.status(503).json({ error: 'Base de données non disponible' });
  }
  try {
    const [result] = await pool.query(
      'INSERT INTO users (name, email) VALUES (?, ?)',
      [name, email]
    );
    res.status(201).json({
      message    : 'Utilisateur créé',
      id         : result.insertId,
      name,
      email
    });
  } catch (err) {
    res.status(500).json({ error: err.message });
  }
});

// ==========================================
// DÉMARRAGE DU SERVEUR
// ==========================================
app.listen(PORT, '0.0.0.0', () => {
  console.log('=============================================');
  console.log(` Serveur Node.js démarré sur le port ${PORT}`);
  console.log(` VM2 — Zone DMZ — 192.168.100.10`);
  console.log(` BDD cible : MySQL sur ${dbConfig.host}`);
  console.log('=============================================');
});

module.exports = app;
