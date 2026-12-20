// npm run db:setup
// Installs the backend's triggers and procedures (db/01_triggers.sql, db/02_procedures.sql)
// into the database named in .env. Safe to run again: everything is CREATE OR REPLACE.
// The TrackLane tables, views and data (Phases 6 and 7) must already be there.
const fs = require('fs');
const path = require('path');
const { pool } = require('./db');

(async () => {
  try {
    const { rows } = await pool.query(
      "SELECT to_regclass('public.issues') AS issues, to_regclass('public.v_issue_overview') AS view");
    if (!rows[0].issues || !rows[0].view) {
      throw new Error('Run the Phase 6 scripts (DDL, SampleData) and the Phase 7 views first.');
    }
    for (const file of ['01_triggers.sql', '02_procedures.sql']) {
      const sql = fs.readFileSync(path.join(__dirname, '..', 'db', file), 'utf8');
      await pool.query(sql);           // the files hold their own BEGIN ... COMMIT
      console.log('applied', file);
    }
    const t = await pool.query(
      "SELECT count(*)::int AS n FROM pg_trigger WHERE NOT tgisinternal AND tgname ~ '^(trg|ctg)_'");
    console.log(`done: ${t.rows[0].n} triggers installed`);
  } catch (err) {
    console.error('setup failed:', err.message);
    process.exitCode = 1;
  } finally {
    await pool.end();
  }
})();
