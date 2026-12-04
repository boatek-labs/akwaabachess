const { Pool } = require('pg');

let pool;
function getPool() {
  if (!process.env.DATABASE_URL) throw new Error('DATABASE_URL is not configured.');
  if (!pool) {
    pool = new Pool({
      connectionString: process.env.DATABASE_URL,
      ssl: process.env.DATABASE_SSL === 'disable' ? false : { rejectUnauthorized: false },
      max: Number(process.env.DB_POOL_SIZE || 10),
      idleTimeoutMillis: 30000,
      connectionTimeoutMillis: 8000,
    });
    pool.on('error', error => console.error('Unexpected PostgreSQL pool error:', error.message));
  }
  return pool;
}
async function query(text, params) { return getPool().query(text, params); }
async function checkDatabase() { await query('SELECT 1'); return true; }
module.exports = { query, checkDatabase };
