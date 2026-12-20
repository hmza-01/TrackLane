// npm run db:test
// Runs db/03_tests.sql (each test is undone) and prints one line per test.
const fs = require('fs');
const path = require('path');
const { pool } = require('./db');

(async () => {
  const client = await pool.connect();
  try {
    const sql = fs.readFileSync(path.join(__dirname, '..', 'db', '03_tests.sql'), 'utf8');
    const results = await client.query(sql);           // several statements: an array of results
    const rows = [].concat(results).pop().rows;        // the last SELECT holds the results
    for (const r of rows) {
      console.log(`${r.result.padEnd(4)}  ${r.test_id}  ${r.what}\n            ${r.detail}`);
    }
    const failed = rows.filter((r) => r.result !== 'PASS').length;
    console.log(`\n${rows.length - failed} of ${rows.length} passed`);
    if (failed) process.exitCode = 1;
  } catch (err) {
    console.error('tests could not run:', err.message);
    process.exitCode = 1;
  } finally {
    client.release();
    await pool.end();
  }
})();
