// Connection pool and the one helper every write goes through.
// node-postgres is a driver, not an ORM: we write the SQL ourselves and pass
// values as parameters ($1, $2 ...), so user input is never glued into SQL text.
const { Pool } = require('pg');
const config = require('./config');

const pool = new Pool({ database: config.database, max: 10 });

pool.on('error', (err) => console.error('idle PostgreSQL client error:', err.message));

// PostgreSQL error codes that mean "try the whole transaction again"
const RETRY_CODES = new Set(['40P01', '40001']); // deadlock detected, serialization failure
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

/**
 * Runs work(client) inside BEGIN ... COMMIT on one connection.
 *  - The acting user goes into the transaction setting tracklane.current_user_id
 *    (is_local = true), which the audit triggers read. Because it is local to the
 *    transaction, it can never leak to the next request that reuses the connection.
 *  - Any error rolls the whole transaction back: nothing half-done remains.
 *  - A deadlock or serialization failure is retried up to 3 times with a short
 *    random pause; the victim lost only its own transaction, and a rolled-back
 *    transaction left no history row, so a retry cannot duplicate history.
 */
async function withTransaction(actor, work) {
  for (let attempt = 1; ; attempt++) {
    const client = await pool.connect();
    try {
      await client.query('BEGIN');
      await client.query("SELECT set_config('tracklane.current_user_id', $1, true)", [String(actor)]);
      const result = await work(client);
      await client.query('COMMIT');
      return result;
    } catch (err) {
      await client.query('ROLLBACK').catch(() => {});
      if (RETRY_CODES.has(err.code) && attempt < 3) {
        await sleep(50 + Math.random() * 150);
        continue;
      }
      throw err;
    } finally {
      client.release();
    }
  }
}

module.exports = { pool, withTransaction };
