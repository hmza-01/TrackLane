// npm run smoke     (the backend must be running: npm start)
// Checks the API without changing any data: reads, plus requests that the
// database must REFUSE. Every refusal must carry the rule's own message.
// Optional: BASE=http://localhost:3000 npm run smoke
const BASE = process.env.BASE || `http://localhost:${process.env.PORT || 3000}`;

const tests = [
  ['health', 'GET', '/api/health', null, 200, '"ok":true'],
  ['live data.js', 'GET', '/data.js', null, 200, 'window.TL_DATA'],
  ['live data', 'GET', '/api/data', null, 200, '"v_sprint_summary"'],
  ['the page', 'GET', '/', null, 200, 'TrackLane'],
  ['To Do -> Done (BR-01)', 'POST', '/api/issues/2/status', { actor: 8, status_id: 6 }, 409, 'BR-01'],
  ['Supervisor moves an issue (BR-20)', 'POST', '/api/issues/2/status', { actor: 1, status_id: 2 }, 403, 'BR-20'],
  ['non-member comments (BR-20)', 'POST', '/api/issues/2/comments', { actor: 9, text: 'hello' }, 403, 'BR-20'],
  ['0 minutes of work (CHECK)', 'POST', '/api/issues/2/worklogs', { actor: 4, minutes: 0 }, 409, 'ck_work_logs_minutes_positive'],
  ['developer assigns somebody else', 'POST', '/api/issues/2/assignee', { actor: 5, assignee_id: 6 }, 403, 'only a Manager'],
  ['assignee from another organization (BR-03 FK)', 'POST', '/api/issues/2/assignee', { actor: 3, assignee_id: 23 }, 409, 'fk_issues_assignee_member'],
  ['developer closes a sprint', 'POST', '/api/sprints/5/close', { actor: 4 }, 403, 'only a Manager'],
  ['close a closed sprint', 'POST', '/api/sprints/4/close', { actor: 3 }, 409, 'already closed'],
  ['developer plans a sprint', 'POST', '/api/projects/1/sprints', { actor: 4 }, 403, 'only a Manager'],
  ['issue that does not exist', 'POST', '/api/issues/99999/status', { actor: 3, status_id: 2 }, 404, 'does not exist'],
  ['no actor', 'POST', '/api/issues/2/status', { status_id: 2 }, 400, 'actor'],
  ['empty comment', 'POST', '/api/issues/2/comments', { actor: 4, text: '  ' }, 400, 'must not be empty'],
];

(async () => {
  let failed = 0;
  for (const [name, method, path, body, status, expect] of tests) {
    let line;
    try {
      const r = await fetch(BASE + path, {
        method, headers: body ? { 'Content-Type': 'application/json' } : {}, body: body ? JSON.stringify(body) : undefined,
      });
      const t = await r.text();
      const ok = r.status === status && t.includes(expect);
      if (!ok) failed++;
      line = `${ok ? 'PASS' : 'FAIL'}  ${String(r.status).padEnd(3)}  ${name}` + (path.startsWith('/api/') && method === 'POST' ? `\n           ${t.slice(0, 120)}` : '');
    } catch (err) {
      failed++;
      line = `FAIL  ---  ${name}: ${err.message} (is the backend running on ${BASE}?)`;
    }
    console.log(line);
  }
  console.log(`\n${tests.length - failed} of ${tests.length} passed`);
  process.exitCode = failed ? 1 : 0;
})();
