-- =====================================================================
--  TrackLane  -  Phase 7: Index evidence (EXPLAIN before and after)
--  File : TrackLane_Phase7_IndexEvidence_v1.sql
--  DBMS : PostgreSQL 13 or later (tested on PostgreSQL 16)
--  Group: TrackLane - Rana Muhammad Hamza (BCSF25M015), Muhammad Dawood Saleh Khan (BCSF25M038)
--  Run on the scaled copy only (see TrackLane_Phase7_ScaleTest_v1.sql):
--      psql -d tracklane_scale -f TrackLane_Phase7_IndexEvidence_v1.sql
--  Each plan is printed twice; read the second one (warm cache). Parallel plans
--  and JIT are switched off so the plans of one query can be compared.
-- =====================================================================

SET max_parallel_workers_per_gather = 0;
SET jit = off;

\echo '===== idx_issues_project_status: BEFORE'
DROP INDEX IF EXISTS idx_issues_project_status;
ANALYZE;
EXPLAIN (ANALYZE, BUFFERS) SELECT Issue_ID, Title, Created_At FROM ISSUES WHERE Project_ID = 1 AND Status_ID = 2;
EXPLAIN (ANALYZE, BUFFERS) SELECT Issue_ID, Title, Created_At FROM ISSUES WHERE Project_ID = 1 AND Status_ID = 2;

\echo '===== idx_issues_project_status: AFTER'
CREATE INDEX idx_issues_project_status ON ISSUES (Project_ID, Status_ID);
VACUUM ANALYZE;
EXPLAIN (ANALYZE, BUFFERS) SELECT Issue_ID, Title, Created_At FROM ISSUES WHERE Project_ID = 1 AND Status_ID = 2;
EXPLAIN (ANALYZE, BUFFERS) SELECT Issue_ID, Title, Created_At FROM ISSUES WHERE Project_ID = 1 AND Status_ID = 2;

\echo '===== idx_work_logs_issue_date: BEFORE'
DROP INDEX IF EXISTS idx_work_logs_issue_date;
ANALYZE;
EXPLAIN (ANALYZE, BUFFERS) SELECT w.User_ID, SUM(w.MinutesSpent) AS minutes FROM SPRINT_ISSUES si JOIN WORK_LOGS w ON w.Issue_ID = si.Issue_ID AND w.Work_Date BETWEEN DATE '2026-11-30' AND DATE '2026-12-13' WHERE si.Sprint_ID = 5 GROUP BY w.User_ID;
EXPLAIN (ANALYZE, BUFFERS) SELECT w.User_ID, SUM(w.MinutesSpent) AS minutes FROM SPRINT_ISSUES si JOIN WORK_LOGS w ON w.Issue_ID = si.Issue_ID AND w.Work_Date BETWEEN DATE '2026-11-30' AND DATE '2026-12-13' WHERE si.Sprint_ID = 5 GROUP BY w.User_ID;

\echo '===== idx_work_logs_issue_date: AFTER'
CREATE INDEX idx_work_logs_issue_date ON WORK_LOGS (Issue_ID, Work_Date) INCLUDE (User_ID, MinutesSpent);
VACUUM ANALYZE;
EXPLAIN (ANALYZE, BUFFERS) SELECT w.User_ID, SUM(w.MinutesSpent) AS minutes FROM SPRINT_ISSUES si JOIN WORK_LOGS w ON w.Issue_ID = si.Issue_ID AND w.Work_Date BETWEEN DATE '2026-11-30' AND DATE '2026-12-13' WHERE si.Sprint_ID = 5 GROUP BY w.User_ID;
EXPLAIN (ANALYZE, BUFFERS) SELECT w.User_ID, SUM(w.MinutesSpent) AS minutes FROM SPRINT_ISSUES si JOIN WORK_LOGS w ON w.Issue_ID = si.Issue_ID AND w.Work_Date BETWEEN DATE '2026-11-30' AND DATE '2026-12-13' WHERE si.Sprint_ID = 5 GROUP BY w.User_ID;

\echo '===== idx_audit_history_issue_changed: BEFORE'
DROP INDEX IF EXISTS idx_audit_history_issue_changed;
ANALYZE;
EXPLAIN (ANALYZE, BUFFERS) SELECT Changed_At, Field_Name, Old_Field_Value, New_Field_Value FROM AUDIT_HISTORY WHERE Issue_ID = 150 ORDER BY Changed_At;
EXPLAIN (ANALYZE, BUFFERS) SELECT Changed_At, Field_Name, Old_Field_Value, New_Field_Value FROM AUDIT_HISTORY WHERE Issue_ID = 150 ORDER BY Changed_At;

\echo '===== idx_audit_history_issue_changed: AFTER'
CREATE INDEX idx_audit_history_issue_changed ON AUDIT_HISTORY (Issue_ID, Changed_At);
VACUUM ANALYZE;
EXPLAIN (ANALYZE, BUFFERS) SELECT Changed_At, Field_Name, Old_Field_Value, New_Field_Value FROM AUDIT_HISTORY WHERE Issue_ID = 150 ORDER BY Changed_At;
EXPLAIN (ANALYZE, BUFFERS) SELECT Changed_At, Field_Name, Old_Field_Value, New_Field_Value FROM AUDIT_HISTORY WHERE Issue_ID = 150 ORDER BY Changed_At;

