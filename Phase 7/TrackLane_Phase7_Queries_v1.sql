-- =====================================================================
--  TrackLane  -  Phase 7: Queries
--  File : TrackLane_Phase7_Queries_v1.sql
--  DBMS : PostgreSQL 13 or later (tested on PostgreSQL 16)
--  Group: TrackLane - Rana Muhammad Hamza (BCSF25M015), Muhammad Dawood Saleh Khan (BCSF25M038)
--  Run after TrackLane_Phase7_Views_v1.sql (Q15, Q17 to Q19 and Q23 use views):
--      psql -d tracklane -f TrackLane_Phase7_Queries_v1.sql
--  23 queries: 6 JOIN (4 with an outer join), 3 GROUP BY/HAVING, 3 subquery (2 correlated),
--  4 window/CTE (2 recursive), 3 sprint reports, 3 set operations, 1 audit trail.
-- =====================================================================

-- Q01  Work division of one project, including idle members  [FR-22, E6 (outer join)]
-- Question: For project 1 (WEB, SE Lab): how many issues does each member have assigned, how many are still open, and who has none?
SELECT p.Project_Key, u.User_Name, r.Role_Name,
       COUNT(i.Issue_ID)                               AS assigned_issues,
       COUNT(i.Issue_ID) FILTER (WHERE NOT s.Is_Final) AS open_issues
FROM PROJECTS p
JOIN PROJECT_MEMBERS m ON m.Project_ID = p.Project_ID
JOIN USERS u           ON u.User_ID = m.User_ID
JOIN ROLES r           ON r.Role_ID = m.Role_ID
LEFT JOIN ISSUES i     ON i.Project_ID = m.Project_ID AND i.Assignee_ID = m.User_ID
LEFT JOIN STATUS s     ON s.Status_ID = i.Status_ID
WHERE p.Project_ID = 1
GROUP BY p.Project_Key, u.User_ID, u.User_Name, r.Role_Name
ORDER BY assigned_issues DESC, u.User_Name;

-- Q02  Minutes logged per member and project  [FR-22]
-- Question: How many minutes has each person logged in each project, highest first?
SELECT p.Project_Key, o.Organization_Name, u.User_Name, SUM(w.MinutesSpent) AS minutes_logged
FROM WORK_LOGS w
JOIN ISSUES i        ON i.Issue_ID = w.Issue_ID
JOIN PROJECTS p      ON p.Project_ID = i.Project_ID
JOIN ORGANIZATIONS o ON o.Organization_ID = p.Organization_ID
JOIN USERS u         ON u.User_ID = w.User_ID
GROUP BY p.Project_ID, p.Project_Key, o.Organization_Name, u.User_ID, u.User_Name
ORDER BY minutes_logged DESC, u.User_Name
LIMIT 10;

-- Q03  Readable issue list with unassigned issues  [FR-06, FR-08, E5 (outer join)]
-- Question: List the issues of project 1 with type, priority, status, reporter and assignee; show 'Unassigned' where nobody is assigned.
SELECT p.Project_Key || '-' || ROW_NUMBER() OVER (ORDER BY i.Issue_ID) AS issue_key,
       i.Title, t.IssueType_Name, pr.Priority_Name, s.Status_Name,
       ur.User_Name AS reporter, COALESCE(ua.User_Name, 'Unassigned') AS assignee
FROM ISSUES i
JOIN PROJECTS p     ON p.Project_ID = i.Project_ID
JOIN ISSUE_TYPE t   ON t.IssueType_ID = i.IssueType_ID
JOIN PRIORITY pr    ON pr.Priority_ID = i.Priority_ID
JOIN STATUS s       ON s.Status_ID = i.Status_ID
JOIN USERS ur       ON ur.User_ID = i.Reporter_ID
LEFT JOIN USERS ua  ON ua.User_ID = i.Assignee_ID
WHERE i.Project_ID = 1
ORDER BY i.Issue_ID
LIMIT 8;

-- Q04  Blocked issues and their direct blockers  [FR-24, S7]
-- Question: Which issues are blocked, and which unfinished issue blocks each of them, who is working on it and in what status?
SELECT p.Project_Key, d.Title AS blocked_issue, sd.Status_Name AS blocked_status,
       b.Title AS blocking_issue, sb.Status_Name AS blocker_status,
       COALESCE(u.User_Name, 'Unassigned') AS blocker_assignee
FROM ISSUE_LINKS l
JOIN ISSUES d   ON d.Issue_ID = l.Issue_ID
JOIN ISSUES b   ON b.Issue_ID = l.PreReq_Issue_ID
JOIN STATUS sd  ON sd.Status_ID = d.Status_ID
JOIN STATUS sb  ON sb.Status_ID = b.Status_ID
JOIN PROJECTS p ON p.Project_ID = d.Project_ID
LEFT JOIN USERS u ON u.User_ID = b.Assignee_ID
WHERE NOT sb.Is_Final
ORDER BY p.Project_ID, d.Issue_ID
LIMIT 8;

-- Q05  Board layout  [FR-18, S9]
-- Question: Show the columns of the boards of project 1 in order, with the workflow status each column displays and whether it is an end state.
SELECT p.Project_Key, b.Board_Name, COALESCE(b.Swimlane_Type, 'none') AS swimlanes,
       c.Position, c.Column_Name, s.Status_Name, s.Is_Final
FROM BOARD_COLUMNS c
JOIN BOARDS b   ON b.Board_ID = c.Board_ID
JOIN PROJECTS p ON p.Project_ID = b.Project_ID
JOIN STATUS s   ON s.Status_ID = c.Status_ID
WHERE p.Project_ID = 1
ORDER BY b.Board_ID, c.Position;

-- Q06  Users without a login account  [FR-02, BR-16 (1:1 with optional side)]
-- Question: Which people exist in the system but have no login account yet?
SELECT u.User_ID, u.User_Name, o.Organization_Name
FROM USERS u
JOIN ORGANIZATIONS o ON o.Organization_ID = u.Organization_ID
LEFT JOIN USER_ACCOUNTS a ON a.User_ID = u.User_ID
WHERE a.Account_ID IS NULL
ORDER BY u.User_ID;

-- Q07  Overloaded members  [FR-22]
-- Question: Which members carry five or more unfinished issues in one project?
SELECT p.Project_ID, p.Project_Key, u.User_Name, COUNT(*) AS unfinished_issues
FROM ISSUES i
JOIN STATUS s   ON s.Status_ID = i.Status_ID
JOIN USERS u    ON u.User_ID = i.Assignee_ID
JOIN PROJECTS p ON p.Project_ID = i.Project_ID
WHERE NOT s.Is_Final
GROUP BY p.Project_ID, p.Project_Key, u.User_ID, u.User_Name
HAVING COUNT(*) >= 5
ORDER BY unfinished_issues DESC, u.User_Name;

-- Q08  Popular labels  [FR-17]
-- Question: Which labels are used on at least 25 issues, and how many of those issues are already Done?
SELECT l.Label_Name, COUNT(*) AS issues_tagged,
       COUNT(*) FILTER (WHERE s.Is_Final) AS done_issues
FROM LABELS l
JOIN ISSUE_LABELS il ON il.Label_ID = l.Label_ID
JOIN ISSUES i        ON i.Issue_ID = il.Issue_ID
JOIN STATUS s        ON s.Status_ID = i.Status_ID
GROUP BY l.Label_ID, l.Label_Name
HAVING COUNT(*) >= 25
ORDER BY issues_tagged DESC;

-- Q09  Contribution report  [FR-23, BR-04]
-- Question: Who created issues, changed assignments, changed statuses or planned sprints? Show people with at least 40 recorded changes.
SELECT u.User_Name,
       (SELECT COUNT(*) FROM ISSUES r WHERE r.Reporter_ID = u.User_ID) AS issues_reported,
       COUNT(*) FILTER (WHERE a.Field_Name = 'Assignee_ID') AS assignment_changes,
       COUNT(*) FILTER (WHERE a.Field_Name = 'Status_ID')   AS status_changes,
       COUNT(*) FILTER (WHERE a.Field_Name = 'Sprint_ID')   AS sprint_changes,
       COUNT(*)                                             AS total_changes
FROM USERS u
JOIN AUDIT_HISTORY a ON a.Updater_ID = u.User_ID
GROUP BY u.User_ID, u.User_Name
HAVING COUNT(*) >= 40
ORDER BY total_changes DESC
LIMIT 10;

-- Q10  Issues that cost more than average (correlated)  [FR-22 (correlated subquery)]
-- Question: Which issues took more logged minutes than the average issue of their own project?
SELECT p.Project_Key, i.Title, SUM(w.MinutesSpent) AS minutes
FROM ISSUES i
JOIN PROJECTS p  ON p.Project_ID = i.Project_ID
JOIN WORK_LOGS w ON w.Issue_ID = i.Issue_ID
GROUP BY i.Issue_ID, i.Project_ID, p.Project_Key, i.Title
HAVING SUM(w.MinutesSpent) >
       (SELECT AVG(x.m)
        FROM (SELECT SUM(w2.MinutesSpent) AS m
              FROM ISSUES i2 JOIN WORK_LOGS w2 ON w2.Issue_ID = i2.Issue_ID
              WHERE i2.Project_ID = i.Project_ID          -- correlated with the outer row
              GROUP BY i2.Issue_ID) x)
ORDER BY minutes DESC
LIMIT 8;

-- Q11  Backlog (NOT EXISTS)  [FR-20, FR-21 (correlated NOT EXISTS)]
-- Question: Which issues are in no sprint at the moment?
SELECT p.Project_Key, i.Issue_ID, i.Title, s.Status_Name
FROM ISSUES i
JOIN PROJECTS p ON p.Project_ID = i.Project_ID
JOIN STATUS s   ON s.Status_ID = i.Status_ID
WHERE NOT EXISTS (SELECT 1 FROM SPRINT_ISSUES si WHERE si.Issue_ID = i.Issue_ID)
ORDER BY i.Issue_ID
LIMIT 8;

-- Q12  People working in more than one project (IN)  [FR-05, BR-09]
-- Question: Who is a member of more than one project, and in which roles?
SELECT u.User_Name,
       STRING_AGG(p.Project_Key || ' (' || r.Role_Name || ')', ', ' ORDER BY p.Project_ID) AS memberships
FROM USERS u
JOIN PROJECT_MEMBERS m ON m.User_ID = u.User_ID
JOIN PROJECTS p        ON p.Project_ID = m.Project_ID
JOIN ROLES r           ON r.Role_ID = m.Role_ID
WHERE u.User_ID IN (SELECT User_ID FROM PROJECT_MEMBERS GROUP BY User_ID HAVING COUNT(*) > 1)
GROUP BY u.User_ID, u.User_Name
ORDER BY u.User_Name;

-- Q13  Top contributors per project (RANK)  [FR-22 (window function)]
-- Question: Who are the three members with the most logged minutes in each project?
WITH per_member AS (
    SELECT i.Project_ID, w.User_ID, SUM(w.MinutesSpent) AS minutes
    FROM WORK_LOGS w JOIN ISSUES i ON i.Issue_ID = w.Issue_ID
    GROUP BY i.Project_ID, w.User_ID
), ranked AS (
    SELECT pm.*, RANK() OVER (PARTITION BY pm.Project_ID ORDER BY pm.minutes DESC) AS rnk
    FROM per_member pm
)
SELECT p.Project_Key, p.Project_Name, rk.rnk, u.User_Name, rk.minutes
FROM ranked rk
JOIN PROJECTS p ON p.Project_ID = rk.Project_ID
JOIN USERS u    ON u.User_ID = rk.User_ID
WHERE rk.rnk <= 3 AND p.Project_ID IN (1, 7)
ORDER BY p.Project_ID, rk.rnk;

-- Q14  Time spent in each status (LEAD)  [FR-11, FR-28 (window function)]
-- Question: On average, how many days does an issue stay in each workflow status before it moves on?
WITH stays AS (
    SELECT a.Issue_ID, a.New_Field_Value::int AS Status_ID, a.Changed_At AS entered_at,
           LEAD(a.Changed_At) OVER (PARTITION BY a.Issue_ID ORDER BY a.Changed_At, a.Audit_ID) AS left_at
    FROM AUDIT_HISTORY a
    WHERE a.Field_Name = 'Status_ID'
)
SELECT s.Status_Name, COUNT(*) AS completed_stays,
       ROUND(AVG(EXTRACT(EPOCH FROM (st.left_at - st.entered_at)) / 86400)::numeric, 1) AS avg_days
FROM stays st
JOIN STATUS s ON s.Status_ID = st.Status_ID
WHERE st.left_at IS NOT NULL
GROUP BY s.Status_ID, s.Status_Name
ORDER BY s.Status_ID;

-- Q15  Dependency chains (recursive CTE)  [FR-13, FR-14, FR-24 (recursive CTE, self-referencing relationship)]
-- Question: Show every direct and indirect prerequisite of each issue with its depth, and whether the prerequisite is still unfinished.
WITH RECURSIVE chain AS (
    SELECT l.Issue_ID AS start_issue, l.PreReq_Issue_ID AS prereq, 1 AS depth,
           ARRAY[l.Issue_ID, l.PreReq_Issue_ID] AS path
    FROM ISSUE_LINKS l
    UNION ALL
    SELECT c.start_issue, l.PreReq_Issue_ID, c.depth + 1, c.path || l.PreReq_Issue_ID
    FROM chain c
    JOIN ISSUE_LINKS l ON l.Issue_ID = c.prereq
    WHERE NOT l.PreReq_Issue_ID = ANY (c.path)          -- stops on any cycle
)
SELECT c.depth, d.Issue_Key AS issue, p.Issue_Key AS prerequisite,
       p.Status AS prerequisite_status,
       CASE WHEN p.Is_Final THEN 'finished' ELSE 'UNFINISHED' END AS state,
       (SELECT STRING_AGG(x::text, ' -> ') FROM UNNEST(c.path) x) AS path
FROM chain c
JOIN v_issue_overview d ON d.Issue_ID = c.start_issue
JOIN v_issue_overview p ON p.Issue_ID = c.prereq
WHERE c.depth > 1 OR NOT p.Is_Final          -- chains longer than one link, or ending in unfinished work
ORDER BY c.depth DESC, d.Issue_ID, p.Issue_ID
LIMIT 10;

-- Q16  Reachable statuses (recursive CTE on STATUS_TRANSITIONS)  [FR-09, BR-01 (recursive CTE, ALLOWS_TRANSITION)]
-- Question: Starting from To Do, which statuses can an issue reach and in how many moves at least?
WITH RECURSIVE reach AS (
    SELECT t.To_Status_ID AS Status_ID, 1 AS moves, ARRAY[t.From_Status_ID, t.To_Status_ID] AS path
    FROM STATUS_TRANSITIONS t
    WHERE t.From_Status_ID = (SELECT Status_ID FROM STATUS WHERE Status_Name = 'To Do')
    UNION ALL
    SELECT t.To_Status_ID, r.moves + 1, r.path || t.To_Status_ID
    FROM reach r
    JOIN STATUS_TRANSITIONS t ON t.From_Status_ID = r.Status_ID
    WHERE NOT t.To_Status_ID = ANY (r.path)
)
SELECT s.Status_Name, MIN(r.moves) AS fewest_moves
FROM reach r JOIN STATUS s ON s.Status_ID = r.Status_ID
GROUP BY s.Status_ID, s.Status_Name
ORDER BY fewest_moves, s.Status_ID;

-- Q17  Compare the sprints of a project  [FR-25, FR-27, S12, S14]
-- Question: For project 1, compare all sprints side by side: planned, completed, unfinished, completion rate and minutes logged inside the sprint.
SELECT Sprint_Name, Sprint_State, Planned, Completed, Unfinished,
       Completion_Rate_Pct, Minutes_Logged
FROM v_sprint_summary
WHERE Project_ID = 1
ORDER BY Sprint_ID;

-- Q18  Minutes per member inside one sprint  [FR-25, E12]
-- Question: In Sprint 4 of project 1, how many minutes did each member log inside the sprint dates?
SELECT Sprint_Name, User_Name, Minutes
FROM v_sprint_member_minutes
WHERE Sprint_ID = 4
ORDER BY Minutes DESC, User_Name;

-- Q19  Unfinished issues and the sprint they moved to  [FR-21, FR-26, S13, E10 (window LEAD + CTE)]
-- Question: Which issues were still unfinished when each closed sprint of project 1 ended, and into which later sprint was each carried over?
WITH planned AS (
    SELECT s.Sprint_ID, s.Sprint_Name, s.Start_Date, vs.Issue_ID, vs.Status_ID_At_Judgement,
           LEAD(s.Sprint_Name) OVER (PARTITION BY vs.Issue_ID ORDER BY s.Start_Date) AS carried_to
    FROM SPRINTS s
    JOIN v_sprint_issue_status vs ON vs.Sprint_ID = s.Sprint_ID
    WHERE s.Project_ID = 1
)
SELECT pl.Sprint_Name, o.Issue_Key, o.Title, st.Status_Name AS status_at_sprint_end,
       COALESCE(pl.carried_to, 'not carried over') AS carried_to
FROM planned pl
JOIN SPRINTS s       ON s.Sprint_ID = pl.Sprint_ID AND s.Sprint_State = 'CLOSED'
JOIN STATUS st       ON st.Status_ID = pl.Status_ID_At_Judgement
JOIN v_issue_overview o ON o.Issue_ID = pl.Issue_ID
WHERE NOT st.Is_Final
ORDER BY s.Start_Date, o.Issue_ID
LIMIT 10;

-- Q20  Everyone who took part (UNION)  [FR-15, FR-16 (UNION)]
-- Question: Who wrote a comment or logged work, in any project? (each person once)
SELECT u.User_ID, u.User_Name
FROM USERS u
WHERE u.User_ID IN (SELECT Author_ID FROM COMMENTS
                    UNION
                    SELECT User_ID FROM WORK_LOGS)
ORDER BY u.User_ID
LIMIT 8;

-- Q21  Members who never logged work (EXCEPT)  [FR-22, E6 (EXCEPT)]
-- Question: Which project members other than supervisors have never logged work on an issue of that project?
SELECT p.Project_Key, u.User_Name, r.Role_Name
FROM (SELECT m.Project_ID, m.User_ID
      FROM PROJECT_MEMBERS m JOIN ROLES r ON r.Role_ID = m.Role_ID
      WHERE r.Role_Name <> 'Supervisor'
      EXCEPT
      SELECT i.Project_ID, w.User_ID
      FROM WORK_LOGS w JOIN ISSUES i ON i.Issue_ID = w.Issue_ID) never
JOIN PROJECTS p        ON p.Project_ID = never.Project_ID
JOIN USERS u           ON u.User_ID = never.User_ID
JOIN PROJECT_MEMBERS m ON m.Project_ID = never.Project_ID AND m.User_ID = never.User_ID
JOIN ROLES r           ON r.Role_ID = m.Role_ID
ORDER BY p.Project_ID, u.User_Name;

-- Q22  Reporters who also comment (INTERSECT)  [FR-06, FR-16 (INTERSECT)]
-- Question: Which people both reported at least one issue and wrote at least one comment?
SELECT u.User_ID, u.User_Name
FROM USERS u
WHERE u.User_ID IN (SELECT Reporter_ID FROM ISSUES
                    INTERSECT
                    SELECT Author_ID FROM COMMENTS)
ORDER BY u.User_ID
LIMIT 8;

-- Q23  Full history of one issue in time order  [FR-11, FR-28, S16, BR-04]
-- Question: Show everything that ever changed on issue 107 (the item detail page bug), who changed it and when.
SELECT Changed_At, Changed_By, Field_Name, Old_Field_Value, New_Field_Value
FROM v_issue_history
WHERE Issue_ID = 107
ORDER BY Changed_At, Audit_ID;

