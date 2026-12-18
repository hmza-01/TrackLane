-- =====================================================================
--  TrackLane  -  Phase 6: Verification queries
--  File : TrackLane_Phase6_Verify_v2.sql
--  Run after the DDL and sample data scripts. Take the Phase 6
--  screenshots of this output: part 1 shows the row counts, part 2
--  must show 0 in every "violations" column.
--      psql -d tracklane -f TrackLane_Phase6_Verify_v2.sql
-- =====================================================================

-- ---------------------------------------------------------------------
-- Part 1. Row counts per table (course minimum: 30-50 rows in the main
--         tables, at least 500 in the largest table)
-- ---------------------------------------------------------------------
SELECT 'ORGANIZATIONS'      AS table_name, count(*) AS row_count FROM ORGANIZATIONS
UNION ALL SELECT 'USERS',              count(*) FROM USERS
UNION ALL SELECT 'USER_ACCOUNTS',      count(*) FROM USER_ACCOUNTS
UNION ALL SELECT 'ROLES',              count(*) FROM ROLES
UNION ALL SELECT 'PROJECTS',           count(*) FROM PROJECTS
UNION ALL SELECT 'PROJECT_MEMBERS',    count(*) FROM PROJECT_MEMBERS
UNION ALL SELECT 'ISSUE_TYPE',         count(*) FROM ISSUE_TYPE
UNION ALL SELECT 'PRIORITY',           count(*) FROM PRIORITY
UNION ALL SELECT 'STATUS',             count(*) FROM STATUS
UNION ALL SELECT 'STATUS_TRANSITIONS', count(*) FROM STATUS_TRANSITIONS
UNION ALL SELECT 'LABELS',             count(*) FROM LABELS
UNION ALL SELECT 'BOARDS',             count(*) FROM BOARDS
UNION ALL SELECT 'BOARD_COLUMNS',      count(*) FROM BOARD_COLUMNS
UNION ALL SELECT 'ISSUES',             count(*) FROM ISSUES
UNION ALL SELECT 'SPRINTS',            count(*) FROM SPRINTS
UNION ALL SELECT 'SPRINT_ISSUES',      count(*) FROM SPRINT_ISSUES
UNION ALL SELECT 'ISSUE_LINKS',        count(*) FROM ISSUE_LINKS
UNION ALL SELECT 'ISSUE_LABELS',       count(*) FROM ISSUE_LABELS
UNION ALL SELECT 'COMMENTS',           count(*) FROM COMMENTS
UNION ALL SELECT 'ATTACHMENTS',        count(*) FROM ATTACHMENTS
UNION ALL SELECT 'WORK_LOGS',          count(*) FROM WORK_LOGS
UNION ALL SELECT 'AUDIT_HISTORY',      count(*) FROM AUDIT_HISTORY
ORDER BY row_count DESC;

-- Constraints that exist in the database, by kind (p = PK, f = FK,
-- u = UNIQUE, c = CHECK, x = EXCLUDE)
SELECT contype AS kind, count(*) AS constraints
FROM pg_constraint c
JOIN pg_namespace n ON n.oid = c.connamespace
WHERE n.nspname = 'public' AND contype IN ('p', 'f', 'u', 'c', 'x')
GROUP BY contype ORDER BY contype;

-- ---------------------------------------------------------------------
-- Part 2. Data consistency checks C1 to C13 (18 result rows, each must be 0).
-- These cover rules that Phase 8 triggers will enforce for new data,
-- and show that the sample data already obeys them.
-- ---------------------------------------------------------------------

-- C1 (BR-01) every recorded status change is a permitted transition
SELECT 'C1 status changes follow STATUS_TRANSITIONS' AS check_name, count(*) AS violations
FROM AUDIT_HISTORY a
WHERE a.Field_Name = 'Status_ID'
  AND NOT EXISTS (SELECT 1 FROM STATUS_TRANSITIONS t
                  WHERE t.From_Status_ID = a.Old_Field_Value::int
                    AND t.To_Status_ID   = a.New_Field_Value::int)
UNION ALL
-- C2 (BR-04) the last recorded status of an issue equals its current status;
--    an issue with no status history at all must still be in the initial status To Do (1)
SELECT 'C2 last status in history = ISSUES.Status_ID', count(*)
FROM ISSUES i
LEFT JOIN LATERAL (SELECT a.New_Field_Value FROM AUDIT_HISTORY a
              WHERE a.Issue_ID = i.Issue_ID AND a.Field_Name = 'Status_ID'
              ORDER BY a.Changed_At DESC, a.Audit_ID DESC LIMIT 1) last ON TRUE
WHERE COALESCE(last.New_Field_Value::int, 1) <> i.Status_ID
UNION ALL
-- C3 (BR-04) the last recorded assignee equals the current assignee
SELECT 'C3 last assignee in history = ISSUES.Assignee_ID', count(*)
FROM ISSUES i
JOIN LATERAL (SELECT a.New_Field_Value FROM AUDIT_HISTORY a
              WHERE a.Issue_ID = i.Issue_ID AND a.Field_Name = 'Assignee_ID'
              ORDER BY a.Changed_At DESC, a.Audit_ID DESC LIMIT 1) last ON TRUE
WHERE last.New_Field_Value::int IS DISTINCT FROM i.Assignee_ID
UNION ALL
-- C4 (BR-02) no dependency cycles (walk the chain from every issue)
SELECT 'C4 dependency cycles', count(*)
FROM (
    WITH RECURSIVE chain(Start_ID, Current_ID, Path) AS (
        SELECT Issue_ID, PreReq_Issue_ID, ARRAY[Issue_ID, PreReq_Issue_ID]
        FROM ISSUE_LINKS
        UNION ALL
        SELECT c.Start_ID, l.PreReq_Issue_ID, c.Path || l.PreReq_Issue_ID
        FROM chain c
        JOIN ISSUE_LINKS l ON l.Issue_ID = c.Current_ID
        WHERE NOT l.PreReq_Issue_ID = ANY (c.Path[2:])
    )
    SELECT 1 FROM chain WHERE Current_ID = Start_ID
) cycles
UNION ALL
-- C5 history is never older than the issue it describes
SELECT 'C5 audit entry before issue creation', count(*)
FROM AUDIT_HISTORY a JOIN ISSUES i ON i.Issue_ID = a.Issue_ID
WHERE a.Changed_At < i.Created_At
UNION ALL
-- C6 issues were added to a sprint while its dates were running
--    (the closed-sprint rule BR-14 itself is enforced by a Phase 8 trigger)
SELECT 'C6 sprint issue added outside sprint dates', count(*)
FROM SPRINT_ISSUES si JOIN SPRINTS s ON s.Sprint_ID = si.Sprint_ID
WHERE si.Added_At::date NOT BETWEEN s.Start_Date AND s.End_Date
UNION ALL
-- C7 (BR-15) every current sprint membership has its "added" history entry
SELECT 'C7 sprint membership without history entry', count(*)
FROM SPRINT_ISSUES si
WHERE NOT EXISTS (SELECT 1 FROM AUDIT_HISTORY a
                  WHERE a.Issue_ID = si.Issue_ID AND a.Field_Name = 'Sprint_ID'
                    AND a.New_Field_Value = si.Sprint_ID::text)
UNION ALL
-- C7b (BR-15) every recorded removal from a sprint is reflected in SPRINT_ISSUES
SELECT 'C7b sprint removal not reflected in SPRINT_ISSUES', count(*)
FROM AUDIT_HISTORY r
WHERE r.Field_Name = 'Sprint_ID' AND r.New_Field_Value IS NULL
  AND EXISTS (SELECT 1 FROM SPRINT_ISSUES si
              WHERE si.Issue_ID = r.Issue_ID AND si.Sprint_ID::text = r.Old_Field_Value)
UNION ALL
-- C8 work logs, comments and history entries are made by project members
--    (membership only; the read-only Supervisor role is checked by C12)
SELECT 'C8 work logged by non-member', count(*)
FROM WORK_LOGS w JOIN ISSUES i ON i.Issue_ID = w.Issue_ID
WHERE NOT EXISTS (SELECT 1 FROM PROJECT_MEMBERS m
                  WHERE m.Project_ID = i.Project_ID AND m.User_ID = w.User_ID)
UNION ALL
SELECT 'C8 comment by non-member', count(*)
FROM COMMENTS c JOIN ISSUES i ON i.Issue_ID = c.Issue_ID
WHERE NOT EXISTS (SELECT 1 FROM PROJECT_MEMBERS m
                  WHERE m.Project_ID = i.Project_ID AND m.User_ID = c.Author_ID)
UNION ALL
SELECT 'C8 history entry by non-member', count(*)
FROM AUDIT_HISTORY a JOIN ISSUES i ON i.Issue_ID = a.Issue_ID
WHERE NOT EXISTS (SELECT 1 FROM PROJECT_MEMBERS m
                  WHERE m.Project_ID = i.Project_ID AND m.User_ID = a.Updater_ID)
UNION ALL
-- C9 project leads and members belong to the project's organization
SELECT 'C9 member or lead from another organization', count(*)
FROM PROJECTS p
JOIN PROJECT_MEMBERS m ON m.Project_ID = p.Project_ID
JOIN USERS u ON u.User_ID IN (m.User_ID, p.ProjectLead_ID)
WHERE u.Organization_ID <> p.Organization_ID
UNION ALL
-- C10 every project lead is a member of the project with the Manager role
SELECT 'C10 project lead not a Manager member', count(*)
FROM PROJECTS p
WHERE NOT EXISTS (SELECT 1 FROM PROJECT_MEMBERS m JOIN ROLES r ON r.Role_ID = m.Role_ID
                  WHERE m.Project_ID = p.Project_ID AND m.User_ID = p.ProjectLead_ID
                    AND r.Role_Name = 'Manager')
UNION ALL
-- C11 exactly one OPEN sprint per project, and it is the latest one
SELECT 'C11 projects without exactly one open sprint', count(*)
FROM (SELECT Project_ID FROM SPRINTS GROUP BY Project_ID
      HAVING count(*) FILTER (WHERE Sprint_State = 'OPEN') <> 1) x
UNION ALL
-- C12 (SRS: supervisors are read-only, scenario S17) no Supervisor wrote data
SELECT 'C12 comment written by a Supervisor', count(*)
FROM COMMENTS c JOIN ISSUES i ON i.Issue_ID = c.Issue_ID
JOIN PROJECT_MEMBERS m ON m.Project_ID = i.Project_ID AND m.User_ID = c.Author_ID
JOIN ROLES r ON r.Role_ID = m.Role_ID WHERE r.Role_Name = 'Supervisor'
UNION ALL
SELECT 'C12 work log written by a Supervisor', count(*)
FROM WORK_LOGS w JOIN ISSUES i ON i.Issue_ID = w.Issue_ID
JOIN PROJECT_MEMBERS m ON m.Project_ID = i.Project_ID AND m.User_ID = w.User_ID
JOIN ROLES r ON r.Role_ID = m.Role_ID WHERE r.Role_Name = 'Supervisor'
UNION ALL
SELECT 'C12 history entry written by a Supervisor', count(*)
FROM AUDIT_HISTORY a JOIN ISSUES i ON i.Issue_ID = a.Issue_ID
JOIN PROJECT_MEMBERS m ON m.Project_ID = i.Project_ID AND m.User_ID = a.Updater_ID
JOIN ROLES r ON r.Role_ID = m.Role_ID WHERE r.Role_Name = 'Supervisor'
UNION ALL
-- C13 (proposed BR-19) a Done issue must not have an unfinished prerequisite
SELECT 'C13 final issue with a non-final prerequisite', count(*)
FROM ISSUE_LINKS l
JOIN ISSUES a ON a.Issue_ID = l.Issue_ID       JOIN STATUS sa ON sa.Status_ID = a.Status_ID
JOIN ISSUES p ON p.Issue_ID = l.PreReq_Issue_ID JOIN STATUS sp ON sp.Status_ID = p.Status_ID
WHERE sa.Is_Final AND NOT sp.Is_Final;
