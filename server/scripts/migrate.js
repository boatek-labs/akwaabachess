const fs = require('node:fs');
const path = require('node:path');
const { Pool } = require('pg');

async function main() {
  if (!process.env.DATABASE_URL) throw new Error('DATABASE_URL is required.');
  const pool = new Pool({
    connectionString: process.env.DATABASE_URL,
    ssl: process.env.DATABASE_SSL === 'disable' ? false : { rejectUnauthorized: false },
    max: 1,
  });
  try {
    await pool.query(`CREATE TABLE IF NOT EXISTS schema_migrations (
      filename TEXT PRIMARY KEY,
      applied_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
    )`);
    const dir = path.join(__dirname, '../../database/migrations');
    const files = fs.readdirSync(dir).filter(name => name.endsWith('.sql')).sort();
    for (const filename of files) {
      const exists = await pool.query('SELECT 1 FROM schema_migrations WHERE filename=$1', [filename]);
      if (exists.rowCount) { console.log('Already applied:', filename); continue; }
      const sql = fs.readFileSync(path.join(dir, filename), 'utf8');
      const client = await pool.connect();
      try {
        await client.query('BEGIN');
        await client.query(sql);
        await client.query('INSERT INTO schema_migrations(filename) VALUES($1)', [filename]);
        await client.query('COMMIT');
        console.log('Applied:', filename);
      } catch (error) {
        await client.query('ROLLBACK');
        throw new Error('Migration failed (' + filename + '): ' + error.message);
      } finally { client.release(); }
    }
    console.log('Database migrations complete.');
  } finally { await pool.end(); }
}
main().catch(error => { console.error(error.message); process.exitCode = 1; });
