// TrackLane backend: Express + node-postgres. No ORM.
// Every change is ONE transaction that calls a stored procedure or runs one
// parameterized INSERT; the rules themselves are enforced by the triggers in
// db/01_triggers.sql, and their error messages are passed to the page unchanged.
const path = require('path');
const express = require('express');
const config = require('./config');
const { pool, withTransaction } = require('./db');
const { loadSnapshot } = require('./snapshot');

const app = express();
app.use(express.json({ limit: '20kb' }));

// ------------------------------------------------------------------ helpers
class BadRequest extends Error {}

function id(value, name) {
  const n = Number(value);
  if (!Number.isInteger(n) || n <= 0) throw new BadRequest(`${name} must be a positive whole number`);
  return n;
}
function optionalId(value, name) {
  return value === null || value === undefined || value === '' ? null : id(value, name);
}
function text(value, name, max) {
  if (typeof value !== 'string' || !value.trim()) throw new BadRequest(`${name} must not be empty`);
  if (value.length > max) throw new BadRequest(`${name} is longer than ${max} characters`);
  return value.trim();
}

// PostgreSQL error code -> HTTP status. The message of a rule written in the
// triggers ("BR-01: ...") is safe to show; unknown errors are logged, not shown.
function sendError(res, err) {
  if (err instanceof BadRequest) return res.status(400).json({ error: err.message });
  const byCode = {
    '42501': 403,              // insufficient_privilege: BR-20, Manager-only actions
    P0002: 404,                // no_data_found: issue or sprint does not exist
    '22023': 400,              // invalid_parameter_value: no acting user, unknown user
    '23503': 409,              // foreign_key_violation (e.g. BR-03 assignee not a member)
    '23505': 409,              // unique_violation
    '23514': 409,              // check_violation: BR-01, BR-02, BR-14, BR-19, CHECKs
    '23P01': 409,              // exclusion_violation: overlapping sprints (BR-11)
    '40P01': 503, '40001': 503 // still deadlocked after 3 tries
  };
  const status = byCode[err.code];
  if (status) {
    let msg = err.message;
    if (status === 503) msg = 'The database is busy, please try again.';
    return res.status(status).json({ error: msg, code: err.code });
  }
  console.error(err);
  return res.status(500).json({ error: 'Unexpected server error. See the backend console.' });
}

// wraps an async route so every error reaches sendError
const route = (fn) => (req, res) => fn(req, res).catch((err) => sendError(res, err));

// ------------------------------------------------------------------ reads
app.get('/api/health', route(async (req, res) => {
  const { rows } = await pool.query(
    `SELECT current_database() AS database, version() AS version,
            (SELECT count(*) FROM pg_trigger WHERE NOT tgisinternal AND tgname ~ '^(trg|ctg)_') AS triggers`);
  res.json({ ok: true, ...rows[0] });
}));

app.get('/api/data', route(async (req, res) => {
  res.set('Cache-Control', 'no-store').type('application/json').send(await loadSnapshot(pool));
}));

// The page loads <script src="data.js">. Here that file is produced live from
// the database, so the page shows the current data without running export_data.sql.
app.get('/data.js', route(async (req, res) => {
  res.set('Cache-Control', 'no-store').type('application/javascript')
     .send('window.TL_DATA = ' + await loadSnapshot(pool) + ';');
}));

// ------------------------------------------------------------------ writes
// Body of every write: { "actor": <User_ID of the person signed in>, ... }

// Move an issue (board drag-and-drop or status drop-down)
app.post('/api/issues/:id/status', route(async (req, res) => {
  const actor = id(req.body.actor, 'actor'), issue = id(req.params.id, 'issue'), status = id(req.body.status_id, 'status_id');
  await withTransaction(actor, (c) => c.query('CALL sp_change_issue_status($1, $2, $3)', [actor, issue, status]));
  res.json({ ok: true, issue_id: issue, status_id: status });
}));

// Assign, reassign or unassign (assignee_id = null)
app.post('/api/issues/:id/assignee', route(async (req, res) => {
  const actor = id(req.body.actor, 'actor'), issue = id(req.params.id, 'issue');
  const assignee = optionalId(req.body.assignee_id, 'assignee_id');
  await withTransaction(actor, (c) => c.query('CALL sp_assign_issue($1, $2, $3)', [actor, issue, assignee]));
  res.json({ ok: true, issue_id: issue, assignee_id: assignee });
}));

// Add a comment (trigger T9 checks the author, BR-20)
app.post('/api/issues/:id/comments', route(async (req, res) => {
  const actor = id(req.body.actor, 'actor'), issue = id(req.params.id, 'issue');
  const body = text(req.body.text, 'comment', 5000);
  const { rows } = await withTransaction(actor, (c) => c.query(
    'INSERT INTO COMMENTS (Issue_ID, Author_ID, Description) VALUES ($1, $2, $3) RETURNING Comment_ID',
    [issue, actor, body]));
  res.status(201).json({ ok: true, comment_id: rows[0].comment_id });
}));

// Log work (trigger T9 checks the writer; the CHECKs of Phase 6 check the minutes)
app.post('/api/issues/:id/worklogs', route(async (req, res) => {
  const actor = id(req.body.actor, 'actor'), issue = id(req.params.id, 'issue');
  const minutes = Number(req.body.minutes);
  if (!Number.isInteger(minutes)) throw new BadRequest('minutes must be a whole number');
  const note = typeof req.body.note === 'string' && req.body.note.trim() ? req.body.note.trim().slice(0, 2000) : null;
  const { rows } = await withTransaction(actor, (c) => c.query(
    `INSERT INTO WORK_LOGS (Issue_ID, User_ID, MinutesSpent, Work_Date, Note)
     VALUES ($1, $2, $3, CURRENT_DATE, $4) RETURNING WorkLog_ID`,
    [issue, actor, minutes, note]));
  res.status(201).json({ ok: true, worklog_id: rows[0].worklog_id });
}));

// Close a sprint and carry its unfinished issues into the next open sprint
app.post('/api/sprints/:id/close', route(async (req, res) => {
  const actor = id(req.body.actor, 'actor'), sprint = id(req.params.id, 'sprint');
  let next = optionalId(req.body.next_sprint_id, 'next_sprint_id');
  const out = await withTransaction(actor, async (c) => {
    if (next === null) {   // the next open sprint of the same project, if any
      const r = await c.query(
        `SELECT n.Sprint_ID FROM SPRINTS s
         JOIN SPRINTS n ON n.Project_ID = s.Project_ID AND n.Sprint_State = 'OPEN' AND n.Start_Date > s.End_Date
         WHERE s.Sprint_ID = $1 ORDER BY n.Start_Date LIMIT 1`, [sprint]);
      next = r.rows.length ? r.rows[0].sprint_id : null;
    }
    const r = await c.query('CALL sp_close_sprint($1, $2, $3, NULL)', [actor, sprint, next]);
    return { carried: r.rows[0].p_carried, next_sprint_id: next };
  });
  res.json({ ok: true, sprint_id: sprint, ...out });
}));

// Plan the next two-week sprint of a project
app.post('/api/projects/:id/sprints', route(async (req, res) => {
  const actor = id(req.body.actor, 'actor'), project = id(req.params.id, 'project');
  const sprint = await withTransaction(actor, async (c) => {
    const r = await c.query('SELECT fn_plan_sprint($1, $2) AS sprint_id', [actor, project]);
    const s = await c.query(
      `SELECT Sprint_ID, Sprint_Name, to_char(Start_Date, 'YYYY-MM-DD') AS start_date,
              to_char(End_Date, 'YYYY-MM-DD') AS end_date FROM SPRINTS WHERE Sprint_ID = $1`, [r.rows[0].sprint_id]);
    return s.rows[0];
  });
  res.status(201).json({ ok: true, ...sprint });
}));

// ------------------------------------------------------------------ the page
app.get('/favicon.ico', (req, res) => res.status(204).end());
app.use(express.static(path.join(__dirname, '..', 'public')));
app.use('/api', (req, res) => res.status(404).json({ error: 'unknown API route' }));

if (require.main === module) {
  pool.query('SELECT 1')
    .then(() => app.listen(config.port, () =>
      console.log(`TrackLane backend on http://localhost:${config.port}  (database: ${config.database})`)))
    .catch((err) => {
      console.error('Cannot connect to PostgreSQL:', err.message);
      console.error('Check the PG... values in Backend/.env (see .env.example).');
      process.exit(1);
    });
}

module.exports = app;
