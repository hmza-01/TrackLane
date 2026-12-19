-- =====================================================================
--  TrackLane  -  Phase 7: scale test data (for the index evidence only)
--  File : TrackLane_Phase7_ScaleTest_v1.sql
--  Run on a COPY of the database, never on the demo database:
--      createdb tracklane_scale
--      psql -d tracklane_scale -v ON_ERROR_STOP=1 -f TrackLane_Phase6_DDL_v2.sql
--      psql -d tracklane_scale -v ON_ERROR_STOP=1 -f TrackLane_Phase6_SampleData_v2.sql
--      psql -d tracklane_scale -v ON_ERROR_STOP=1 -f TrackLane_Phase7_ScaleTest_v1.sql
--  Adds 100,000 issues, 100,000 work logs, 200,000 history rows and puts
--  1,000 of the new issues in Sprint 5 of project 1, the sizes named in
--  NFR-01 and NFR-02. Every row copies keys of real rows, so all foreign
--  keys, including the composite member keys, stay valid.
-- =====================================================================
BEGIN;

INSERT INTO ISSUES (Project_ID, Reporter_ID, Assignee_ID, IssueType_ID, Priority_ID, Status_ID, Title, Created_At)
SELECT i.Project_ID, i.Reporter_ID, i.Assignee_ID, i.IssueType_ID, i.Priority_ID,
       1 + ((g + i.Issue_ID) % 6), 'Scale issue ' || g || '-' || i.Issue_ID, TIMESTAMP '2026-12-04 10:00'
FROM ISSUES i CROSS JOIN generate_series(1, 500) g;                       -- 200 x 500 = 100,000

INSERT INTO WORK_LOGS (Issue_ID, User_ID, MinutesSpent, Work_Date)
SELECT i.Issue_ID, COALESCE(i.Assignee_ID, i.Reporter_ID),
       15 * (1 + (i.Issue_ID % 16)), DATE '2026-10-05' + (i.Issue_ID % 70)
FROM ISSUES i WHERE i.Title LIKE 'Scale issue%';                          -- 100,000

INSERT INTO SPRINT_ISSUES (Sprint_ID, Issue_ID, Project_ID)
SELECT 5, Issue_ID, 1 FROM ISSUES
WHERE Project_ID = 1 AND Title LIKE 'Scale issue%'
ORDER BY Issue_ID LIMIT 1000;                                             -- 1,000 issues in one sprint

INSERT INTO AUDIT_HISTORY (Issue_ID, Updater_ID, Field_Name, Old_Field_Value, New_Field_Value, Changed_At)
SELECT i.Issue_ID, i.Reporter_ID, 'Priority_ID', '1', '2',
       TIMESTAMP '2026-10-05' + (g || ' hours')::interval
FROM ISSUES i CROSS JOIN generate_series(1, 2) g
WHERE i.Title LIKE 'Scale issue%';                                        -- 200,000

COMMIT;
VACUUM ANALYZE;
SELECT 'ISSUES' t, count(*) FROM ISSUES UNION ALL SELECT 'WORK_LOGS', count(*) FROM WORK_LOGS
UNION ALL SELECT 'AUDIT_HISTORY', count(*) FROM AUDIT_HISTORY UNION ALL SELECT 'SPRINT_ISSUES in sprint 5', count(*) FROM SPRINT_ISSUES WHERE Sprint_ID = 5;
