// Reads Backend/.env (if present) into process.env, without any extra package.
// Lines look like NAME=value; lines starting with # are comments. Values already
// set in the real environment win over the file.
const fs = require('fs');
const path = require('path');

const file = path.join(__dirname, '..', '.env');
if (fs.existsSync(file)) {
  for (const raw of fs.readFileSync(file, 'utf8').split(/\r?\n/)) {
    const line = raw.trim();
    if (!line || line.startsWith('#')) continue;
    const eq = line.indexOf('=');
    if (eq < 1) continue;
    const name = line.slice(0, eq).trim();
    let value = line.slice(eq + 1).trim();
    if (/^(['"]).*\1$/.test(value)) value = value.slice(1, -1);
    if (process.env[name] === undefined) process.env[name] = value;
  }
}

module.exports = {
  port: Number(process.env.PORT || 3000),
  // node-postgres reads PGHOST, PGPORT, PGDATABASE, PGUSER and PGPASSWORD itself
  database: process.env.PGDATABASE || 'tracklane',
};
