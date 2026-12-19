-- =====================================================================
--  TrackLane  -  Phase 7: Views
--  File : TrackLane_Phase7_Views_v1.sql
--  DBMS : PostgreSQL 13 or later (tested on PostgreSQL 16)
--  Group: TrackLane - Rana Muhammad Hamza (BCSF25M015), Muhammad Dawood Saleh Khan (BCSF25M038)
--  Run after the three Phase 6 v2 scripts:
--      psql -d tracklane -v ON_ERROR_STOP=1 -f TrackLane_Phase7_Views_v1.sql
--  Views only read data. Rights on them (supervisors read through views only,
--  NFR-06) are granted in Phase 8. Order matters: some views use earlier ones.
-- =====================================================================

-- v_user_directory  [Security (access restriction)]  FR-29, NFR-07
-- People and their organization without any credential: no e-mail, no password hash. Supervisors and the application read users through this view, never through USER_ACCOUNTS.
CREATE OR REPLACE VIEW v_user_directory AS
SELECT u.User_ID, u.User_Name, o.Organization_Name,
       (a.Account_ID IS NOT NULL) AS Has_Login_Account
FROM USERS u
JOIN ORGANIZATIONS o ON o.Organization_ID = u.Organization_ID
LEFT JOIN USER_ACCOUNTS a ON a.User_ID = u.User_ID;

-- v_issue_overview  [Reporting]  FR-06, FR-08, FR-22
-- One readable row per issue: display key (WEB-7), type, priority, status, reporter and assignee names. Unassigned issues show 'Unassigned' (edge case E5). The issue number is the position of the issue inside its project, as in Phase 5 Proof A.
CREATE OR REPLACE VIEW v_issue_overview AS
SELECT i.Issue_ID, i.Project_ID, p.Organization_ID,
       p.Project_Key || '-' || ROW_NUMBER() OVER (PARTITION BY i.Project_ID ORDER BY i.Issue_ID) AS Issue_Key,
       i.Title, t.IssueType_Name AS Issue_Type, pr.Priority_Name AS Priority,
       s.Status_Name AS Status, s.Is_Final,
       ur.User_Name AS Reporter, COALESCE(ua.User_Name, 'Unassigned') AS Assignee,
       i.Created_At
FROM ISSUES i
JOIN PROJECTS p     ON p.Project_ID = i.Project_ID
JOIN ISSUE_TYPE t   ON t.IssueType_ID = i.IssueType_ID
JOIN PRIORITY pr    ON pr.Priority_ID = i.Priority_ID
JOIN STATUS s       ON s.Status_ID = i.Status_ID
JOIN USERS ur       ON ur.User_ID = i.Reporter_ID
LEFT JOIN USERS ua  ON ua.User_ID = i.Assignee_ID;

-- v_work_division  [Reporting]  FR-22, E5, E6
-- Work division per project: for every member the issues assigned, how many are still open and the minutes logged, plus one 'Unassigned' row per project. A member without issues or logs still appears (zero effort, E6).
CREATE OR REPLACE VIEW v_work_division AS
SELECT p.Project_ID, p.Project_Key, m.User_ID, u.User_Name, r.Role_Name,
       COUNT(i.Issue_ID)                                  AS Assigned_Issues,
       COUNT(i.Issue_ID) FILTER (WHERE NOT s.Is_Final)    AS Open_Issues,
       COALESCE(w.Minutes, 0)                             AS Logged_Minutes
FROM PROJECTS p
JOIN PROJECT_MEMBERS m ON m.Project_ID = p.Project_ID
JOIN USERS u           ON u.User_ID = m.User_ID
JOIN ROLES r           ON r.Role_ID = m.Role_ID
LEFT JOIN ISSUES i     ON i.Project_ID = m.Project_ID AND i.Assignee_ID = m.User_ID
LEFT JOIN STATUS s     ON s.Status_ID = i.Status_ID
LEFT JOIN (SELECT i2.Project_ID, wl.User_ID, SUM(wl.MinutesSpent) AS Minutes
           FROM WORK_LOGS wl JOIN ISSUES i2 ON i2.Issue_ID = wl.Issue_ID
           GROUP BY i2.Project_ID, wl.User_ID) w
       ON w.Project_ID = m.Project_ID AND w.User_ID = m.User_ID
GROUP BY p.Project_ID, p.Project_Key, m.User_ID, u.User_Name, r.Role_Name, w.Minutes
UNION ALL
SELECT p.Project_ID, p.Project_Key, NULL, 'Unassigned', NULL,
       COUNT(*), COUNT(*) FILTER (WHERE NOT s.Is_Final), 0
FROM PROJECTS p
JOIN ISSUES i ON i.Project_ID = p.Project_ID AND i.Assignee_ID IS NULL
JOIN STATUS s ON s.Status_ID = i.Status_ID
GROUP BY p.Project_ID, p.Project_Key;

-- v_sprint_issue_status  [Reporting (helper)]  FR-25, E9
-- Status of every issue of a sprint at the moment the sprint is judged: a CLOSED sprint is judged at the end of its last day, rebuilt from AUDIT_HISTORY (an issue without history is still To Do); an OPEN sprint is judged now. This is why a reopened issue does not rewrite the figures of a closed sprint (E9). Reused by the two sprint views and Q19.
CREATE OR REPLACE VIEW v_sprint_issue_status AS
SELECT s.Sprint_ID, s.Project_ID, si.Issue_ID,
       CASE WHEN s.Sprint_State = 'OPEN' THEN i.Status_ID
            ELSE COALESCE((SELECT a.New_Field_Value::int
                           FROM AUDIT_HISTORY a
                           WHERE a.Issue_ID = si.Issue_ID AND a.Field_Name = 'Status_ID'
                             AND a.Changed_At < (s.End_Date + 1)::timestamp
                           ORDER BY a.Changed_At DESC, a.Audit_ID DESC LIMIT 1), 1)
       END AS Status_ID_At_Judgement
FROM SPRINTS s
JOIN SPRINT_ISSUES si ON si.Sprint_ID = s.Sprint_ID
JOIN ISSUES i         ON i.Issue_ID = si.Issue_ID;

-- v_sprint_summary  [Reporting]  FR-25, FR-27, E7, E9, E12
-- Planned, completed and unfinished issues, completion rate and minutes logged inside the sprint dates, one row per sprint. An empty sprint shows zeros and a NULL rate (not applicable, E7); time logged outside the sprint dates is not counted (E12).
CREATE OR REPLACE VIEW v_sprint_summary AS
SELECT s.Sprint_ID, s.Project_ID, p.Project_Key, s.Sprint_Name, s.Start_Date, s.End_Date, s.Sprint_State,
       COUNT(vs.Issue_ID)                                             AS Planned,
       COUNT(vs.Issue_ID) FILTER (WHERE st.Is_Final)                  AS Completed,
       COUNT(vs.Issue_ID) FILTER (WHERE NOT st.Is_Final)              AS Unfinished,
       ROUND(100.0 * COUNT(vs.Issue_ID) FILTER (WHERE st.Is_Final)
             / NULLIF(COUNT(vs.Issue_ID), 0), 1)                      AS Completion_Rate_Pct,
       COALESCE(m.Minutes, 0)                                         AS Minutes_Logged
FROM SPRINTS s
JOIN PROJECTS p ON p.Project_ID = s.Project_ID
LEFT JOIN v_sprint_issue_status vs ON vs.Sprint_ID = s.Sprint_ID
LEFT JOIN STATUS st ON st.Status_ID = vs.Status_ID_At_Judgement
LEFT JOIN (SELECT si.Sprint_ID, SUM(w.MinutesSpent) AS Minutes
           FROM SPRINT_ISSUES si
           JOIN SPRINTS s2 ON s2.Sprint_ID = si.Sprint_ID
           JOIN WORK_LOGS w ON w.Issue_ID = si.Issue_ID
                           AND w.Work_Date BETWEEN s2.Start_Date AND s2.End_Date
           GROUP BY si.Sprint_ID) m ON m.Sprint_ID = s.Sprint_ID
GROUP BY s.Sprint_ID, s.Project_ID, p.Project_Key, s.Sprint_Name, s.Start_Date, s.End_Date, s.Sprint_State, m.Minutes;

-- v_sprint_member_minutes  [Reporting]  FR-25, E12
-- Minutes each member logged inside the dates of each sprint, on issues of that sprint.
CREATE OR REPLACE VIEW v_sprint_member_minutes AS
SELECT s.Sprint_ID, s.Project_ID, s.Sprint_Name, u.User_ID, u.User_Name,
       SUM(w.MinutesSpent) AS Minutes
FROM SPRINTS s
JOIN SPRINT_ISSUES si ON si.Sprint_ID = s.Sprint_ID
JOIN WORK_LOGS w      ON w.Issue_ID = si.Issue_ID
                     AND w.Work_Date BETWEEN s.Start_Date AND s.End_Date
JOIN USERS u          ON u.User_ID = w.User_ID
GROUP BY s.Sprint_ID, s.Project_ID, s.Sprint_Name, u.User_ID, u.User_Name;

-- v_issue_history  [Security (read-only for supervisors)]  FR-12, FR-28, S16
-- The audit trail with names instead of IDs, readable without any right on ISSUES or AUDIT_HISTORY. A supervisor can read the history of an issue but cannot change it (scenario S17; the grants are Phase 8).
CREATE OR REPLACE VIEW v_issue_history AS
SELECT a.Audit_ID, a.Issue_ID, o.Issue_Key, o.Title, a.Changed_At,
       u.User_Name AS Changed_By, a.Field_Name, a.Old_Field_Value, a.New_Field_Value
FROM AUDIT_HISTORY a
JOIN v_issue_overview o ON o.Issue_ID = a.Issue_ID
JOIN USERS u            ON u.User_ID = a.Updater_ID;

-- v_blocked_issues  [Reporting]  FR-24, S7
-- Every issue that is blocked, with each unfinished issue directly blocking it (a final status of the prerequisite releases the dependent issue).
CREATE OR REPLACE VIEW v_blocked_issues AS
SELECT d.Issue_ID AS Blocked_Issue_ID, d.Issue_Key AS Blocked_Key, d.Title AS Blocked_Title,
       d.Status AS Blocked_Status,
       b.Issue_ID AS Blocker_Issue_ID, b.Issue_Key AS Blocker_Key, b.Title AS Blocker_Title,
       b.Status AS Blocker_Status, b.Assignee AS Blocker_Assignee
FROM ISSUE_LINKS l
JOIN v_issue_overview d ON d.Issue_ID = l.Issue_ID
JOIN v_issue_overview b ON b.Issue_ID = l.PreReq_Issue_ID
WHERE NOT b.Is_Final;

