# TrackLane backend

A small backend that connects the TrackLane frontend to the PostgreSQL database built in Phases 6 and 7.

- **Node.js + Express** for the web server.
- **node-postgres (`pg`)** to talk to PostgreSQL. It is a driver, **not an ORM**: every query is written by hand in SQL, with values passed as parameters (`$1`, `$2`, ...).
- **The business rules are PostgreSQL triggers** (`db/01_triggers.sql`). The backend does not re-check them in JavaScript; it sends the change, and the database accepts it or refuses it with the rule's own message (`BR-01: ...`), which the page shows.
- **Nothing in the TrackLane folder is changed.** The setup only *adds* triggers and routines to the database; it does not add, change or drop a table, column or view. `db/99_uninstall.sql` removes them again.

## How a change travels

```
browser (public/index.html)            backend (src/server.js)                     PostgreSQL
──────────────────────────             ───────────────────────                     ──────────
drag WEB-10 to "In Progress"  ── POST /api/issues/71/status {actor: 3, status_id: 2} ──►
                                        BEGIN
                                        SELECT set_config('tracklane.current_user_id','3',true)
                                        CALL sp_change_issue_status($1,$2,$3)  ───►  locks the issue row,
                                                                                     checks the caller (BR-20),
                                                                                     UPDATE ISSUES ...
                                                                                       T1: permitted move? (BR-01, BR-19)
                                                                                       T2: writes AUDIT_HISTORY (BR-04)
                                        COMMIT   (or ROLLBACK on any error)
toast "WEB-10 moved"  ◄── 200 {ok}      or  409 {"error":"BR-01: status change To Do -> Done is not a permitted transition"}
reload GET /api/data  ──►               one REPEATABLE READ snapshot of the tables and the Phase 7 views
```

- One request = one transaction. If any step fails, nothing of it remains.
- The acting user travels in the transaction setting `tracklane.current_user_id` (local to the transaction, so it cannot leak to the next request on a pooled connection). The audit triggers read it.
- A deadlock or serialization failure (`40P01`, `40001`) is retried up to 3 times; a rolled-back try leaves no history row, so a retry never duplicates history.

## Requirements

- Node.js 18 or later (`node -v`)
- PostgreSQL with the TrackLane database built from the repository:

```
createdb tracklane
psql -d tracklane -v ON_ERROR_STOP=1 -f "Phase 6/TrackLane_Phase6_DDL_v3.sql"
psql -d tracklane -v ON_ERROR_STOP=1 -f "Phase 6/TrackLane_Phase6_SampleData_v2.sql"
psql -d tracklane -v ON_ERROR_STOP=1 -f "Phase 7/TrackLane_Phase7_Views_v1.sql"
psql -d tracklane -v ON_ERROR_STOP=1 -f "Phase 7/TrackLane_Phase7_Indexes_v1.sql"
```

The sample data must be loaded **before** `npm run db:setup`: it inserts history rows directly and its closed sprints already contain their issues, which the triggers would (correctly) refuse.

## Run it

```
cd Backend
npm install
cp .env.example .env          # Windows: copy .env.example .env   - then put your user and password in it
npm run db:setup              # installs the triggers and procedures (safe to run again)
npm run db:test               # 28 tests of the triggers and procedures, all undone afterwards
npm start                     # http://localhost:3000
```

Open **http://localhost:3000**. In a second terminal, `npm run smoke` checks the API (16 requests that change nothing).

## What is in the folder

| Path | Contents |
|---|---|
| `db/01_triggers.sql` | Helper functions and the 13 triggers (table below) |
| `db/02_procedures.sql` | `sp_change_issue_status`, `sp_assign_issue`, `sp_close_sprint`, `fn_plan_sprint` |
| `db/03_tests.sql` | 28 tests; each runs in a sub-transaction and is undone |
| `db/99_uninstall.sql` | Drops everything `db/01` and `db/02` added |
| `src/server.js` | The routes; every write is one transaction |
| `src/db.js` | Connection pool and `withTransaction` (acting user, rollback, retry) |
| `src/snapshot.js` | The live data for the page: the same query as `Frontend/export_data.sql` |
| `src/setup.js`, `src/run-tests.js` | `npm run db:setup`, `npm run db:test` |
| `src/config.js` | Reads `.env` (no extra package) |
| `scripts/smoke.js` | `npm run smoke` |
| `public/index.html` | The frontend, served by the backend (see below) |

## Triggers

| Trigger | Table and event | Rule |
|---|---|---|
| `trg_issues_status_rules` | ISSUES, BEFORE UPDATE OF Status_ID | BR-01 only permitted moves (STATUS_TRANSITIONS); BR-19 no final status while a prerequisite is unfinished |
| `trg_issues_audit` | ISSUES, AFTER UPDATE | BR-04 one AUDIT_HISTORY row per changed field, with the acting user; none for a no-op |
| `trg_audit_no_change`, `trg_audit_no_truncate` | AUDIT_HISTORY, BEFORE UPDATE/DELETE/TRUNCATE | BR-05 history is append-only |
| `trg_issue_links_rules` | ISSUE_LINKS, BEFORE INSERT/UPDATE | BR-02 no dependency cycles (recursive CTE); BR-19 |
| `trg_sprint_issues_open_sprint` | SPRINT_ISSUES, BEFORE INSERT/UPDATE/DELETE | BR-14 a closed sprint is frozen |
| `trg_sprint_issues_audit` | SPRINT_ISSUES, AFTER INSERT/UPDATE/DELETE | BR-15 sprint membership history |
| `trg_pm_same_org`, `trg_proj_same_org` | PROJECT_MEMBERS, PROJECTS | BR-17 members and leads are in the project's organization |
| `ctg_proj_lead_is_manager`, `ctg_pm_lead_is_manager` | PROJECTS, PROJECT_MEMBERS (deferred to COMMIT) | BR-18 the lead is a Manager member |
| `trg_work_logs_writer`, `trg_comments_writer` | WORK_LOGS, COMMENTS, BEFORE INSERT/UPDATE | BR-20 only non-Supervisor members write |

The Phase 6 constraints keep working as before (for example the composite foreign key for BR-03 and the CHECK `MinutesSpent > 0`).

## API

Every write takes JSON with `actor` = the `User_ID` chosen in "Signed in as".

| Method and path | Body | Runs in PostgreSQL |
|---|---|---|
| `GET /api/health` | | connection and trigger count |
| `GET /api/data` | | one snapshot of the tables and the views `v_issue_overview`, `v_sprint_summary`, `v_work_division`, `v_blocked_issues` |
| `GET /data.js` | | the same snapshot as `window.TL_DATA = ...;` (what the page loads) |
| `POST /api/issues/:id/status` | `actor, status_id` | `CALL sp_change_issue_status($1, $2, $3)` |
| `POST /api/issues/:id/assignee` | `actor, assignee_id` (or `null`) | `CALL sp_assign_issue($1, $2, $3)` |
| `POST /api/issues/:id/comments` | `actor, text` | `INSERT INTO COMMENTS ... VALUES ($1, $2, $3)` |
| `POST /api/issues/:id/worklogs` | `actor, minutes, note` | `INSERT INTO WORK_LOGS ... VALUES ($1, $2, $3, CURRENT_DATE, $4)` |
| `POST /api/sprints/:id/close` | `actor` (optional `next_sprint_id`) | `CALL sp_close_sprint($1, $2, $3, NULL)`; unfinished issues go to the next open sprint |
| `POST /api/projects/:id/sprints` | `actor` | `SELECT fn_plan_sprint($1, $2)` |

Errors come back as `{"error": "<database message>"}` with status 400 (bad input), 403 (not allowed: BR-20, Manager-only), 404 (no such issue or sprint), 409 (a rule or constraint refused it) or 503 (still deadlocked after 3 tries).

## The frontend

The original `Frontend` folder is not changed; opened on its own it still works as the offline demo. The backend serves `public/index.html`, a copy of `Frontend/index.html` in which only the six action functions (`moveIssue`, `assignIssue`, `addComment`, `addWork`, `closeSprint`, `planSprint`) and four labels differ: each action now sends a request to the API and then reloads the live data. Its `data.js` is no longer a file: the backend produces it from the database on every load, so `export_data.sql` is not needed.

## Limits

- **No login.** As in the frontend, "Signed in as" picks the acting user; the backend trusts it. A real deployment would authenticate users first and connect with a database role that has only the rights it needs.
- Use one database user in `.env` that may read and write the TrackLane tables (the owner of the tables is simplest).
