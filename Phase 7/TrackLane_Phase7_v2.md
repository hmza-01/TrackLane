# TrackLane: Queries, Views and Indexes (Phase 7)

**Members:** Rana Muhammad Hamza (BCSF25M015), Muhammad Dawood Saleh Khan (BCSF25M038)\
**Repository:** https://github.com/hmza-01/TrackLane  **DBMS:** PostgreSQL 16  **Phase lead:** Muhammad Dawood Saleh Khan  **Version:** v2 (see Section 7)\
**Built on:** Phase 6 (TrackLane_Phase6_DDL_v3.sql, SampleData_v2, Verify_v2); the scripts are unchanged from v1

Phase 7 turns the database into answers. It contains 23 queries, 8 views and 3 indexes. Every query and view was run on the Phase 6 v2 data and the results shown below are the real output. The index evidence was measured on a scaled copy with 100,000 issues because the demo data is too small for the planner to need an index.

## 1. Deliverables and course checklist

| File | Contents |
|---|---|
| TrackLane_Phase7_Views_v1.sql | The 8 views (run first) |
| TrackLane_Phase7_Queries_v1.sql | The 23 queries Q01 to Q23, each with its question |
| TrackLane_Phase7_Indexes_v1.sql | The 3 indexes |
| TrackLane_Phase7_ScaleTest_v1.sql | Generates the 100,000-row copy used for the index evidence |
| TrackLane_Phase7_IndexEvidence_v1.sql | Reproduces the EXPLAIN before and after |
| This document | Question in English, SQL and sample result for each item, EXPLAIN output, traceability |

| Phase 7 requirement | Required | Delivered | Where |
|---|---|---|---|
| Queries in total | 20 | **23** | Section 3 |
| Multi-table JOINs, at least one outer | 5 | **6** (outer joins: Q01, Q03, Q04, Q06) | Q01 to Q06 |
| GROUP BY with HAVING | 3 | **3** (and Q01, Q02, Q08 group too) | Q07 to Q09 |
| Subqueries, at least one correlated | 3 | **3** (Q10 and Q11 correlated) | Q10 to Q12 |
| Window functions or CTEs, recursive if hierarchy | 2 | **4** (2 recursive CTEs, 2 window functions) | Q13 to Q16 |
| Set operations | 2 | **3** (UNION, EXCEPT, INTERSECT) | Q20 to Q22 |
| Views, one security and one reporting | 3 | **8** (2 security, 6 reporting) | Section 2 |
| Indexes with EXPLAIN before and after | 2 | **3** | Section 4 |

Run order on a clean database: Phase 6 DDL v3, SampleData v2, Verify v2, then `TrackLane_Phase7_Views_v1.sql`, `TrackLane_Phase7_Queries_v1.sql`, `TrackLane_Phase7_Indexes_v1.sql`.

## 2. Views

Views serve three purposes here: they hide credentials (NFR-07), they give supervisors a read-only window (FR-29, scenario S17; the grants themselves are Phase 8), and they hold the reporting logic that the later application will call. A view runs with the rights of its owner (`tl_owner` after the Phase 8 security script), so a role that may read a view needs, and gets, no right on the tables behind it; this is what lets the supervisor read the issue history without being able to read or change ISSUES or AUDIT_HISTORY (Phase 8, Section 5).

### v_user_directory  (Security (access restriction))

People and their organization without any credential: no e-mail, no password hash. Supervisors and the application read users through this view, never through USER_ACCOUNTS.  Requirements: FR-29, NFR-07.

```sql
CREATE OR REPLACE VIEW v_user_directory AS
SELECT u.User_ID, u.User_Name, o.Organization_Name,
       (a.Account_ID IS NOT NULL) AS Has_Login_Account
FROM USERS u
JOIN ORGANIZATIONS o ON o.Organization_ID = u.Organization_ID
LEFT JOIN USER_ACCOUNTS a ON a.User_ID = u.User_ID;
```

Sample: `SELECT * FROM v_user_directory WHERE Has_Login_Account = FALSE OR User_ID <= 3 ORDER BY User_ID`

| user_id | user_name | organization_name | has_login_account |
|---|---|---|---|
| 1 | Dr. Saima Farooq | PUCIT Software Engineering Lab - Fall 2026 | t |
| 2 | Usman Tariq | PUCIT Software Engineering Lab - Fall 2026 | f |
| 3 | Ayesha Siddiqui | PUCIT Software Engineering Lab - Fall 2026 | t |
| 22 | Rabia Anwar | PUCIT Database Systems - Section B | f |
| 47 | Adeel Chaudhry | Codebridge Studio | f |

### v_issue_overview  (Reporting)

One readable row per issue: display key (WEB-7), type, priority, status, reporter and assignee names. Unassigned issues show 'Unassigned' (edge case E5). The issue number is the position of the issue inside its project, as in Phase 5 Proof A.  Requirements: FR-06, FR-08, FR-22.

```sql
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
```

Sample: `SELECT Issue_Key, Title, Issue_Type, Priority, Status, Reporter, Assignee FROM v_issue_overview WHERE Project_ID = 1 ORDER BY Issue_ID LIMIT 6`

| issue_key | title | issue_type | priority | status | reporter | assignee |
|---|---|---|---|---|---|---|
| WEB-1 | Write unit tests for item detail page | Task | Low | To Do | Omer Farooq Butt | Omer Farooq Butt |
| WEB-2 | Redesign admin moderation queue | Story | High | Done | Hamza Iqbal | Hira Naveed |
| WEB-3 | Add logging to category search | Improvement | Medium | Done | Hira Naveed | Hamza Iqbal |
| WEB-4 | Implement email notifications | Story | Medium | Done | Ayesha Siddiqui | Hamza Iqbal |
| WEB-5 | Redesign email notifications | Story | Low | Done | Hamza Iqbal | Hamza Iqbal |
| WEB-6 | Document API for item detail page | Task | High | To Do | Hira Naveed | Unassigned |

### v_work_division  (Reporting)

Work division per project: for every member the issues assigned, how many are still open and the minutes logged, plus one 'Unassigned' row per project. A member without issues or logs still appears (zero effort, E6).  Requirements: FR-22, E5, E6.

```sql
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
```

Sample: `SELECT * FROM v_work_division WHERE Project_ID = 1 ORDER BY User_ID NULLS LAST`

| project_id | project_key | user_id | user_name | role_name | assigned_issues | open_issues | logged_minutes |
|---|---|---|---|---|---|---|---|
| 1 | WEB | 1 | Dr. Saima Farooq | Supervisor | 0 | 0 | 0 |
| 1 | WEB | 3 | Ayesha Siddiqui | Manager | 0 | 0 | 30 |
| 1 | WEB | 4 | Bilal Ahmed | Developer | 4 | 2 | 960 |
| 1 | WEB | 5 | Hira Naveed | Developer | 2 | 1 | 525 |
| 1 | WEB | 6 | Hamza Iqbal | Developer | 10 | 1 | 2010 |
| 1 | WEB | 7 | Zainab Raza | QA Tester | 0 | 0 | 1380 |
| 1 | WEB | 8 | Omer Farooq Butt | Developer | 8 | 4 | 1830 |
| 1 | WEB |  | Unassigned |  | 1 | 1 | 0 |

### v_sprint_issue_status  (Reporting (helper))

Status of every issue of a sprint at the moment the sprint is judged: a CLOSED sprint is judged at the end of its last day, rebuilt from AUDIT_HISTORY (an issue without history is still To Do); an OPEN sprint is judged now. This is why a reopened issue does not rewrite the figures of a closed sprint (E9). Reused by the two sprint views and Q19.  Requirements: FR-25, E9.

```sql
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
```

Sample: `SELECT * FROM v_sprint_issue_status WHERE Sprint_ID = 4 ORDER BY Issue_ID LIMIT 5`

| sprint_id | project_id | issue_id | status_id_at_judgement |
|---|---|---|---|
| 4 | 1 | 74 | 6 |
| 4 | 1 | 107 | 5 |
| 4 | 1 | 112 | 6 |
| 4 | 1 | 120 | 6 |
| 4 | 1 | 126 | 6 |

### v_sprint_summary  (Reporting)

Planned, completed and unfinished issues, completion rate and minutes logged inside the sprint dates, one row per sprint. An empty sprint shows zeros and a NULL rate (not applicable, E7); time logged outside the sprint dates is not counted (E12).  Requirements: FR-25, FR-27, E7, E9, E12.

```sql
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
```

Sample: `SELECT Sprint_Name, Sprint_State, Planned, Completed, Unfinished, Completion_Rate_Pct, Minutes_Logged FROM v_sprint_summary WHERE Project_ID = 1 ORDER BY Sprint_ID`

| sprint_name | sprint_state | planned | completed | unfinished | completion_rate_pct | minutes_logged |
|---|---|---|---|---|---|---|
| Sprint 1 | CLOSED | 4 | 4 | 0 | 100.0 | 1020 |
| Sprint 2 | CLOSED | 5 | 3 | 2 | 60.0 | 1095 |
| Sprint 3 | CLOSED | 5 | 2 | 3 | 40.0 | 1905 |
| Sprint 4 | CLOSED | 9 | 7 | 2 | 77.8 | 2100 |
| Sprint 5 | OPEN | 6 | 2 | 4 | 33.3 | 585 |

### v_sprint_member_minutes  (Reporting)

Minutes each member logged inside the dates of each sprint, on issues of that sprint.  Requirements: FR-25, E12.

```sql
CREATE OR REPLACE VIEW v_sprint_member_minutes AS
SELECT s.Sprint_ID, s.Project_ID, s.Sprint_Name, u.User_ID, u.User_Name,
       SUM(w.MinutesSpent) AS Minutes
FROM SPRINTS s
JOIN SPRINT_ISSUES si ON si.Sprint_ID = s.Sprint_ID
JOIN WORK_LOGS w      ON w.Issue_ID = si.Issue_ID
                     AND w.Work_Date BETWEEN s.Start_Date AND s.End_Date
JOIN USERS u          ON u.User_ID = w.User_ID
GROUP BY s.Sprint_ID, s.Project_ID, s.Sprint_Name, u.User_ID, u.User_Name;
```

Sample: `SELECT Sprint_Name, User_Name, Minutes FROM v_sprint_member_minutes WHERE Sprint_ID = 4 ORDER BY Minutes DESC`

| sprint_name | user_name | minutes |
|---|---|---|
| Sprint 4 | Hamza Iqbal | 780 |
| Sprint 4 | Zainab Raza | 615 |
| Sprint 4 | Omer Farooq Butt | 570 |
| Sprint 4 | Bilal Ahmed | 120 |
| Sprint 4 | Hira Naveed | 15 |

### v_issue_history  (Security (read-only for supervisors))

The audit trail with names instead of IDs, readable without any right on ISSUES or AUDIT_HISTORY. A supervisor can read the history of an issue but cannot change it (scenario S17; the grants are Phase 8).  Requirements: FR-12, FR-28, S16.

```sql
CREATE OR REPLACE VIEW v_issue_history AS
SELECT a.Audit_ID, a.Issue_ID, o.Issue_Key, o.Title, a.Changed_At,
       u.User_Name AS Changed_By, a.Field_Name, a.Old_Field_Value, a.New_Field_Value
FROM AUDIT_HISTORY a
JOIN v_issue_overview o ON o.Issue_ID = a.Issue_ID
JOIN USERS u            ON u.User_ID = a.Updater_ID;
```

Sample: `SELECT Changed_At, Changed_By, Field_Name, Old_Field_Value, New_Field_Value FROM v_issue_history WHERE Issue_ID = 36 ORDER BY Changed_At, Audit_ID`

| changed_at | changed_by | field_name | old_field_value | new_field_value |
|---|---|---|---|---|
| 2026-10-10 17:30:00 | Hira Naveed | Title | Item detail page - needs details | Document API for item detail page |

### v_blocked_issues  (Reporting)

Every issue that is blocked, with each unfinished issue directly blocking it (a final status of the prerequisite releases the dependent issue).  Requirements: FR-24, S7.

```sql
CREATE OR REPLACE VIEW v_blocked_issues AS
SELECT d.Issue_ID AS Blocked_Issue_ID, d.Issue_Key AS Blocked_Key, d.Title AS Blocked_Title,
       d.Status AS Blocked_Status,
       b.Issue_ID AS Blocker_Issue_ID, b.Issue_Key AS Blocker_Key, b.Title AS Blocker_Title,
       b.Status AS Blocker_Status, b.Assignee AS Blocker_Assignee
FROM ISSUE_LINKS l
JOIN v_issue_overview d ON d.Issue_ID = l.Issue_ID
JOIN v_issue_overview b ON b.Issue_ID = l.PreReq_Issue_ID
WHERE NOT b.Is_Final;
```

Sample: `SELECT Blocked_Key, Blocked_Status, Blocker_Key, Blocker_Status, Blocker_Assignee FROM v_blocked_issues ORDER BY Blocked_Issue_ID LIMIT 6`

| blocked_key | blocked_status | blocker_key | blocker_status | blocker_assignee |
|---|---|---|---|---|
| WEB-14 | Testing | WEB-1 | Testing | Muhammad Owais |
| THES-17 | In Progress | THES-10 | In Progress | Fahad Mustafa |
| MOB-18 | In Progress | MOB-3 | In Review | Bilal Ahmed |
| ATT-20 | In Review | ATT-19 | In Review | Anam Qureshi |
| MOB-21 | In Progress | MOB-2 | To Do | Ali Hassan |
| THES-21 | Testing | THES-12 | Testing | Aiman Zafar |

## 3. Queries

Each query has the question in plain English, the SQL and the first rows of its real result. The result row count is stated; queries with a LIMIT show the first rows only. Project 1 is WEB of the SE Lab organization; the key WEB also exists in a second organization (BR-06), so queries that group by key also show Project_ID or the organization.

### A. Multi-table JOINs

#### Q01  Work division of one project, including idle members

**Question:** For project 1 (WEB, SE Lab): how many issues does each member have assigned, how many are still open, and who has none?  
**Requirements:** FR-22, E6 (outer join)

```sql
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
```

**Result** (7 rows):

| project_key | user_name | role_name | assigned_issues | open_issues |
|---|---|---|---|---|
| WEB | Hamza Iqbal | Developer | 10 | 1 |
| WEB | Omer Farooq Butt | Developer | 8 | 4 |
| WEB | Bilal Ahmed | Developer | 4 | 2 |
| WEB | Hira Naveed | Developer | 2 | 1 |
| WEB | Ayesha Siddiqui | Manager | 0 | 0 |
| WEB | Dr. Saima Farooq | Supervisor | 0 | 0 |
| WEB | Zainab Raza | QA Tester | 0 | 0 |

*LEFT JOIN keeps members with no assigned issue: the Manager, the Supervisor and one QA Tester show 0.*

#### Q02  Minutes logged per member and project

**Question:** How many minutes has each person logged in each project, highest first?  
**Requirements:** FR-22

```sql
SELECT p.Project_Key, o.Organization_Name, u.User_Name, SUM(w.MinutesSpent) AS minutes_logged
FROM WORK_LOGS w
JOIN ISSUES i        ON i.Issue_ID = w.Issue_ID
JOIN PROJECTS p      ON p.Project_ID = i.Project_ID
JOIN ORGANIZATIONS o ON o.Organization_ID = p.Organization_ID
JOIN USERS u         ON u.User_ID = w.User_ID
GROUP BY p.Project_ID, p.Project_Key, o.Organization_Name, u.User_ID, u.User_Name
ORDER BY minutes_logged DESC, u.User_Name
LIMIT 10;
```

**Result** (10 rows, the query has LIMIT 10):

| project_key | organization_name | user_name | minutes_logged |
|---|---|---|---|
| LAB | PUCIT Software Engineering Lab - Fall 2026 | Hassan Raza | 3375 |
| ATT | PUCIT Database Systems - Section B | Anam Qureshi | 2805 |
| ATT | PUCIT Database Systems - Section B | Laiba Imran | 2640 |
| THES | PUCIT Database Systems - Section B | Fahad Mustafa | 2610 |
| THES | PUCIT Database Systems - Section B | Aiman Zafar | 2595 |
| API | Codebridge Studio | Junaid Akhtar | 2565 |
| API | Codebridge Studio | Rimsha Waqar | 2520 |
| LAB | PUCIT Software Engineering Lab - Fall 2026 | Mahnoor Ali | 2190 |
| WEB | PUCIT Software Engineering Lab - Fall 2026 | Hamza Iqbal | 2010 |
| WEB | PUCIT Database Systems - Section B | Muhammad Owais | 1920 |

*Two projects share the key WEB; the organization column tells them apart (BR-06).*

#### Q03  Readable issue list with unassigned issues

**Question:** List the issues of project 1 with type, priority, status, reporter and assignee; show 'Unassigned' where nobody is assigned.  
**Requirements:** FR-06, FR-08, E5 (outer join)

```sql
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
```

**Result** (8 rows, the query has LIMIT 8):

| issue_key | title | issuetype_name | priority_name | status_name | reporter | assignee |
|---|---|---|---|---|---|---|
| WEB-1 | Write unit tests for item detail page | Task | Low | To Do | Omer Farooq Butt | Omer Farooq Butt |
| WEB-2 | Redesign admin moderation queue | Story | High | Done | Hamza Iqbal | Hira Naveed |
| WEB-3 | Add logging to category search | Improvement | Medium | Done | Hira Naveed | Hamza Iqbal |
| WEB-4 | Implement email notifications | Story | Medium | Done | Ayesha Siddiqui | Hamza Iqbal |
| WEB-5 | Redesign email notifications | Story | Low | Done | Hamza Iqbal | Hamza Iqbal |
| WEB-6 | Document API for item detail page | Task | High | To Do | Hira Naveed | Unassigned |
| WEB-7 | Implement item report form | Story | Medium | Done | Hira Naveed | Omer Farooq Butt |
| WEB-8 | Claim request workflow times out with large data | Bug | Medium | Done | Zainab Raza | Hamza Iqbal |

*Seven tables; this is the query behind the view v_issue_overview.*

#### Q04  Blocked issues and their direct blockers

**Question:** Which issues are blocked, and which unfinished issue blocks each of them, who is working on it and in what status?  
**Requirements:** FR-24, S7

```sql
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
```

**Result** (8 rows, the query has LIMIT 8):

| project_key | blocked_issue | blocked_status | blocking_issue | blocker_status | blocker_assignee |
|---|---|---|---|---|---|
| WEB | Cache results of item detail page | In Review | Refactor item detail page module | To Do | Bilal Ahmed |
| MOB | Create database migration for menu screen | In Progress | Connect daily specials banner to the backend | In Review | Bilal Ahmed |
| MOB | Create database migration for roll-number login | In Progress | Prepare demo data for cart | To Do | Ali Hassan |
| WEB | Duplicate records created by login page | Testing | Set up CI checks for feedback form | Testing | Muhammad Owais |
| WEB | Clearer error messages in feedback form | In Review | Rating summary crashes on empty input | To Do | Muhammad Owais |
| ATT | Set up CI checks for data cleaning job | In Review | Build first version of data cleaning job | In Review | Anam Qureshi |
| THES | Build first version of supervisor assignment | In Progress | Set up CI checks for progress report | In Progress | Fahad Mustafa |
| THES | Redesign deadline reminders | Testing | Polish the UI of milestone tracker | Testing | Aiman Zafar |

*ISSUES is joined twice (dependent and prerequisite). A prerequisite in a final status releases the dependent issue.*

#### Q05  Board layout

**Question:** Show the columns of the boards of project 1 in order, with the workflow status each column displays and whether it is an end state.  
**Requirements:** FR-18, S9

```sql
SELECT p.Project_Key, b.Board_Name, COALESCE(b.Swimlane_Type, 'none') AS swimlanes,
       c.Position, c.Column_Name, s.Status_Name, s.Is_Final
FROM BOARD_COLUMNS c
JOIN BOARDS b   ON b.Board_ID = c.Board_ID
JOIN PROJECTS p ON p.Project_ID = b.Project_ID
JOIN STATUS s   ON s.Status_ID = c.Status_ID
WHERE p.Project_ID = 1
ORDER BY b.Board_ID, c.Position;
```

**Result** (9 rows):

| project_key | board_name | swimlanes | position | column_name | status_name | is_final |
|---|---|---|---|---|---|---|
| WEB | WEB Sprint Board | ASSIGNEE | 1 | To Do | To Do | f |
| WEB | WEB Sprint Board | ASSIGNEE | 2 | In Progress | In Progress | f |
| WEB | WEB Sprint Board | ASSIGNEE | 3 | On Hold | On Hold | f |
| WEB | WEB Sprint Board | ASSIGNEE | 4 | Code Review | In Review | f |
| WEB | WEB Sprint Board | ASSIGNEE | 5 | Testing | Testing | f |
| WEB | WEB Sprint Board | ASSIGNEE | 6 | Done | Done | t |
| WEB | WEB QA Board | PRIORITY | 1 | Ready for QA | In Review | f |
| WEB | WEB QA Board | PRIORITY | 2 | In Testing | Testing | f |
| WEB | WEB QA Board | PRIORITY | 3 | Verified | Done | t |

*BOARD_COLUMNS is the weak entity; its key is (Board_ID, Column_Name).*

#### Q06  Users without a login account

**Question:** Which people exist in the system but have no login account yet?  
**Requirements:** FR-02, BR-16 (1:1 with optional side)

```sql
SELECT u.User_ID, u.User_Name, o.Organization_Name
FROM USERS u
JOIN ORGANIZATIONS o ON o.Organization_ID = u.Organization_ID
LEFT JOIN USER_ACCOUNTS a ON a.User_ID = u.User_ID
WHERE a.Account_ID IS NULL
ORDER BY u.User_ID;
```

**Result** (3 rows):

| user_id | user_name | organization_name |
|---|---|---|
| 2 | Usman Tariq | PUCIT Software Engineering Lab - Fall 2026 |
| 22 | Rabia Anwar | PUCIT Database Systems - Section B |
| 47 | Adeel Chaudhry | Codebridge Studio |

*Anti-join pattern: LEFT JOIN plus IS NULL on the right side. The 1:1 relationship HAS_ACCOUNT is optional on the USERS side.*

### B. GROUP BY and HAVING

#### Q07  Overloaded members

**Question:** Which members carry five or more unfinished issues in one project?  
**Requirements:** FR-22

```sql
SELECT p.Project_ID, p.Project_Key, u.User_Name, COUNT(*) AS unfinished_issues
FROM ISSUES i
JOIN STATUS s   ON s.Status_ID = i.Status_ID
JOIN USERS u    ON u.User_ID = i.Assignee_ID
JOIN PROJECTS p ON p.Project_ID = i.Project_ID
WHERE NOT s.Is_Final
GROUP BY p.Project_ID, p.Project_Key, u.User_ID, u.User_Name
HAVING COUNT(*) >= 5
ORDER BY unfinished_issues DESC, u.User_Name;
```

**Result** (3 rows):

| project_id | project_key | user_name | unfinished_issues |
|---|---|---|---|
| 6 | THES | Aiman Zafar | 6 |
| 4 | WEB | Laiba Imran | 6 |
| 4 | WEB | Muhammad Owais | 6 |

*Project_ID is shown because the key WEB exists in two organizations (BR-06). Raise or lower the threshold to taste.*

#### Q08  Popular labels

**Question:** Which labels are used on at least 25 issues, and how many of those issues are already Done?  
**Requirements:** FR-17

```sql
SELECT l.Label_Name, COUNT(*) AS issues_tagged,
       COUNT(*) FILTER (WHERE s.Is_Final) AS done_issues
FROM LABELS l
JOIN ISSUE_LABELS il ON il.Label_ID = l.Label_ID
JOIN ISSUES i        ON i.Issue_ID = il.Issue_ID
JOIN STATUS s        ON s.Status_ID = i.Status_ID
GROUP BY l.Label_ID, l.Label_Name
HAVING COUNT(*) >= 25
ORDER BY issues_tagged DESC;
```

**Result** (5 rows):

| label_name | issues_tagged | done_issues |
|---|---|---|
| backend | 62 | 33 |
| database | 52 | 35 |
| testing | 51 | 31 |
| frontend | 37 | 19 |
| ui-ux | 37 | 20 |

#### Q09  Contribution report

**Question:** Who created issues, changed assignments, changed statuses or planned sprints? Show people with at least 40 recorded changes.  
**Requirements:** FR-23, BR-04

```sql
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
```

**Result** (8 rows):

| user_name | issues_reported | assignment_changes | status_changes | sprint_changes | total_changes |
|---|---|---|---|---|---|
| Nida Yasir | 9 | 8 | 5 | 30 | 48 |
| Amna Babar | 4 | 9 | 4 | 31 | 46 |
| Waleed Ashraf | 4 | 10 | 2 | 30 | 46 |
| Ahmed Nadeem | 6 | 9 | 3 | 29 | 45 |
| Noor Fatima | 5 | 9 | 2 | 30 | 44 |
| Iqra Aslam | 5 | 8 | 1 | 28 | 43 |
| Ayesha Siddiqui | 5 | 3 | 5 | 29 | 42 |
| Laiba Imran | 9 | 0 | 40 | 0 | 40 |

*The correlated scalar subquery counts issues reported; the rest comes from the audit trail.*

### C. Subqueries

#### Q10  Issues that cost more than average (correlated)

**Question:** Which issues took more logged minutes than the average issue of their own project?  
**Requirements:** FR-22 (correlated subquery)

```sql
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
```

**Result** (8 rows, the query has LIMIT 8):

| project_key | title | minutes |
|---|---|---|
| THES | Add sorting and filters to feedback threads | 1020 |
| ATT | Duplicate records created by role-based access | 990 |
| THES | Redesign meeting log | 945 |
| WEB | Cache results of item report form | 870 |
| API | Duplicate records created by idempotency keys | 870 |
| CRM | Client search layout breaks on small screens | 855 |
| LAB | Add logging to booking calendar | 825 |
| ATT | Absence heatmap times out with large data | 825 |

*The inner query is re-evaluated for the project of each outer issue.*

#### Q11  Backlog (NOT EXISTS)

**Question:** Which issues are in no sprint at the moment?  
**Requirements:** FR-20, FR-21 (correlated NOT EXISTS)

```sql
SELECT p.Project_Key, i.Issue_ID, i.Title, s.Status_Name
FROM ISSUES i
JOIN PROJECTS p ON p.Project_ID = i.Project_ID
JOIN STATUS s   ON s.Status_ID = i.Status_ID
WHERE NOT EXISTS (SELECT 1 FROM SPRINT_ISSUES si WHERE si.Issue_ID = i.Issue_ID)
ORDER BY i.Issue_ID
LIMIT 8;
```

**Result** (8 rows, the query has LIMIT 8):

| project_key | issue_id | title | status_name |
|---|---|---|---|
| WEB | 2 | Write unit tests for item detail page | To Do |
| MOB | 22 | Prepare demo data for cart | To Do |
| WEB | 26 | Polish the UI of course list | To Do |
| LAB | 33 | Duplicate records created by lab admin panel | To Do |
| ATT | 34 | Refactor course filter module | To Do |
| WEB | 36 | Document API for item detail page | To Do |
| WEB | 40 | Implement semester selector | To Do |
| MOB | 50 | Improve loading time of push notifications | To Do |

*26 of these issues were never planned; 2 more were planned and then removed from an open sprint (history shows the removal).*

#### Q12  People working in more than one project (IN)

**Question:** Who is a member of more than one project, and in which roles?  
**Requirements:** FR-05, BR-09

```sql
SELECT u.User_Name,
       STRING_AGG(p.Project_Key || ' (' || r.Role_Name || ')', ', ' ORDER BY p.Project_ID) AS memberships
FROM USERS u
JOIN PROJECT_MEMBERS m ON m.User_ID = u.User_ID
JOIN PROJECTS p        ON p.Project_ID = m.Project_ID
JOIN ROLES r           ON r.Role_ID = m.Role_ID
WHERE u.User_ID IN (SELECT User_ID FROM PROJECT_MEMBERS GROUP BY User_ID HAVING COUNT(*) > 1)
GROUP BY u.User_ID, u.User_Name
ORDER BY u.User_Name;
```

**Result** (10 rows):

| user_name | memberships |
|---|---|
| Anam Qureshi | ATT (Developer), THES (Developer) |
| Bilal Ahmed | WEB (Developer), MOB (Developer) |
| Dr. Saima Farooq | WEB (Supervisor), MOB (Supervisor) |
| Faisal Qureshi | API (Supervisor), CRM (Supervisor) |
| Kashif Mehmood | API (QA Tester), CRM (QA Tester) |
| Laiba Imran | WEB (Developer), ATT (Developer) |
| Prof. Khalid Mehmood | ATT (Supervisor), THES (Supervisor) |
| Sadia Kamran | API (Developer), CRM (Developer) |
| Shahzaib Ali | WEB (QA Tester), THES (QA Tester) |
| Zainab Raza | WEB (QA Tester), LAB (QA Tester) |

*A user has exactly one role per project but can have a different role in another project.*

### D. Window functions and CTEs

#### Q13  Top contributors per project (RANK)

**Question:** Who are the three members with the most logged minutes in each project?  
**Requirements:** FR-22 (window function)

```sql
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
```

**Result** (6 rows):

| project_key | project_name | rnk | user_name | minutes |
|---|---|---|---|---|
| WEB | Campus Lost and Found Portal | 1 | Hamza Iqbal | 2010 |
| WEB | Campus Lost and Found Portal | 2 | Omer Farooq Butt | 1830 |
| WEB | Campus Lost and Found Portal | 3 | Zainab Raza | 1380 |
| API | Payments Gateway API | 1 | Junaid Akhtar | 2565 |
| API | Payments Gateway API | 2 | Rimsha Waqar | 2520 |
| API | Payments Gateway API | 3 | Imran Shafiq | 1515 |

*Restricted to projects 1 and 7 to keep the sample short; remove the last condition for all projects.*

#### Q14  Time spent in each status (LEAD)

**Question:** On average, how many days does an issue stay in each workflow status before it moves on?  
**Requirements:** FR-11, FR-28 (window function)

```sql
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
```

**Result** (5 rows):

| status_name | completed_stays | avg_days |
|---|---|---|
| In Progress | 188 | 2.6 |
| On Hold | 9 | 1.1 |
| In Review | 166 | 2.7 |
| Testing | 131 | 2.4 |
| Done | 4 | 3.1 |

*LEAD gives the time of the next status change of the same issue; the current status of an issue has no 'left' time and is excluded. To Do is absent because creating an issue is not a recorded change, so its first stay has no start row; the 4 Done stays are issues that were reopened.*

#### Q15  Dependency chains (recursive CTE)

**Question:** Show every direct and indirect prerequisite of each issue with its depth, and whether the prerequisite is still unfinished.  
**Requirements:** FR-13, FR-14, FR-24 (recursive CTE, self-referencing relationship)

```sql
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
```

**Result** (10 rows, the query has LIMIT 10):

| depth | issue | prerequisite | prerequisite_status | state | path |
|---|---|---|---|---|---|
| 2 | WEB-6 | WEB-3 | Done | finished | 36 -> 7 -> 12 |
| 2 | THES-21 | THES-4 | Done | finished | 169 -> 99 -> 43 |
| 1 | WEB-14 | WEB-1 | Testing | UNFINISHED | 115 -> 15 |
| 1 | THES-17 | THES-10 | In Progress | UNFINISHED | 132 -> 87 |
| 1 | MOB-18 | MOB-3 | In Review | UNFINISHED | 143 -> 31 |
| 1 | ATT-20 | ATT-19 | In Review | UNFINISHED | 153 -> 149 |
| 1 | MOB-21 | MOB-2 | To Do | UNFINISHED | 164 -> 22 |
| 1 | THES-21 | THES-12 | Testing | UNFINISHED | 169 -> 99 |
| 1 | THES-23 | THES-22 | In Progress | UNFINISHED | 180 -> 174 |
| 1 | CRM-24 | CRM-17 | To Do | UNFINISHED | 189 -> 139 |

*Depth 2 appears where a prerequisite itself depends on another issue (36 -> 7 -> 12 and 169 -> 99 -> 43). The data satisfies check C13, so a finished prerequisite never has unfinished work behind it. The path column lists Issue_IDs.*

#### Q16  Reachable statuses (recursive CTE on STATUS_TRANSITIONS)

**Question:** Starting from To Do, which statuses can an issue reach and in how many moves at least?  
**Requirements:** FR-09, BR-01 (recursive CTE, ALLOWS_TRANSITION)

```sql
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
```

**Result** (5 rows):

| status_name | fewest_moves |
|---|---|
| In Progress | 1 |
| On Hold | 2 |
| In Review | 2 |
| Testing | 3 |
| Done | 4 |

*Done is 4 moves away and On Hold 2: To Do -> Done directly is not a permitted transition (scenario R1).*

### E. Sprint reports

#### Q17  Compare the sprints of a project

**Question:** For project 1, compare all sprints side by side: planned, completed, unfinished, completion rate and minutes logged inside the sprint.  
**Requirements:** FR-25, FR-27, S12, S14

```sql
SELECT Sprint_Name, Sprint_State, Planned, Completed, Unfinished,
       Completion_Rate_Pct, Minutes_Logged
FROM v_sprint_summary
WHERE Project_ID = 1
ORDER BY Sprint_ID;
```

**Result** (5 rows):

| sprint_name | sprint_state | planned | completed | unfinished | completion_rate_pct | minutes_logged |
|---|---|---|---|---|---|---|
| Sprint 1 | CLOSED | 4 | 4 | 0 | 100.0 | 1020 |
| Sprint 2 | CLOSED | 5 | 3 | 2 | 60.0 | 1095 |
| Sprint 3 | CLOSED | 5 | 2 | 3 | 40.0 | 1905 |
| Sprint 4 | CLOSED | 9 | 7 | 2 | 77.8 | 2100 |
| Sprint 5 | OPEN | 6 | 2 | 4 | 33.3 | 585 |

*Closed sprints are judged at the end of their last day; the open sprint is judged now.*

#### Q18  Minutes per member inside one sprint

**Question:** In Sprint 4 of project 1, how many minutes did each member log inside the sprint dates?  
**Requirements:** FR-25, E12

```sql
SELECT Sprint_Name, User_Name, Minutes
FROM v_sprint_member_minutes
WHERE Sprint_ID = 4
ORDER BY Minutes DESC, User_Name;
```

**Result** (5 rows):

| sprint_name | user_name | minutes |
|---|---|---|
| Sprint 4 | Hamza Iqbal | 780 |
| Sprint 4 | Zainab Raza | 615 |
| Sprint 4 | Omer Farooq Butt | 570 |
| Sprint 4 | Bilal Ahmed | 120 |
| Sprint 4 | Hira Naveed | 15 |

#### Q19  Unfinished issues and the sprint they moved to

**Question:** Which issues were still unfinished when each closed sprint of project 1 ended, and into which later sprint was each carried over?  
**Requirements:** FR-21, FR-26, S13, E10 (window LEAD + CTE)

```sql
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
```

**Result** (7 rows):

| sprint_name | issue_key | title | status_at_sprint_end | carried_to |
|---|---|---|---|---|
| Sprint 2 | WEB-7 | Implement item report form | In Progress | Sprint 3 |
| Sprint 2 | WEB-14 | Item detail page ignores the selected date range | Testing | Sprint 3 |
| Sprint 3 | WEB-11 | Clearer error messages in item detail page | Testing | Sprint 4 |
| Sprint 3 | WEB-14 | Item detail page ignores the selected date range | Testing | Sprint 4 |
| Sprint 3 | WEB-17 | Refactor item report form module | Testing | Sprint 4 |
| Sprint 4 | WEB-14 | Item detail page ignores the selected date range | Testing | Sprint 5 |
| Sprint 4 | WEB-21 | Accessibility pass on login page | In Review | Sprint 5 |

### F. Set operations

#### Q20  Everyone who took part (UNION)

**Question:** Who wrote a comment or logged work, in any project? (each person once)  
**Requirements:** FR-15, FR-16 (UNION)

```sql
SELECT u.User_ID, u.User_Name
FROM USERS u
WHERE u.User_ID IN (SELECT Author_ID FROM COMMENTS
                    UNION
                    SELECT User_ID FROM WORK_LOGS)
ORDER BY u.User_ID
LIMIT 8;
```

**Result** (8 rows, the query has LIMIT 8):

| user_id | user_name |
|---|---|
| 3 | Ayesha Siddiqui |
| 4 | Bilal Ahmed |
| 5 | Hira Naveed |
| 6 | Hamza Iqbal |
| 7 | Zainab Raza |
| 8 | Omer Farooq Butt |
| 9 | Maryam Javed |
| 10 | Ali Hassan |

*UNION removes the duplicates between the two sets; UNION ALL would list people twice.*

#### Q21  Members who never logged work (EXCEPT)

**Question:** Which project members other than supervisors have never logged work on an issue of that project?  
**Requirements:** FR-22, E6 (EXCEPT)

```sql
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
```

**Result** (5 rows):

| project_key | user_name | role_name |
|---|---|---|
| MOB | Maryam Javed | Manager |
| LAB | Iqra Aslam | Manager |
| WEB | Ahmed Nadeem | Manager |
| ATT | Noor Fatima | Manager |
| THES | Waleed Ashraf | Manager |

#### Q22  Reporters who also comment (INTERSECT)

**Question:** Which people both reported at least one issue and wrote at least one comment?  
**Requirements:** FR-06, FR-16 (INTERSECT)

```sql
SELECT u.User_ID, u.User_Name
FROM USERS u
WHERE u.User_ID IN (SELECT Reporter_ID FROM ISSUES
                    INTERSECT
                    SELECT Author_ID FROM COMMENTS)
ORDER BY u.User_ID
LIMIT 8;
```

**Result** (8 rows, the query has LIMIT 8):

| user_id | user_name |
|---|---|
| 3 | Ayesha Siddiqui |
| 4 | Bilal Ahmed |
| 5 | Hira Naveed |
| 6 | Hamza Iqbal |
| 7 | Zainab Raza |
| 8 | Omer Farooq Butt |
| 9 | Maryam Javed |
| 10 | Ali Hassan |

### G. Audit trail

#### Q23  Full history of one issue in time order

**Question:** Show everything that ever changed on issue 107 (the item detail page bug), who changed it and when.  
**Requirements:** FR-11, FR-28, S16, BR-04

```sql
SELECT Changed_At, Changed_By, Field_Name, Old_Field_Value, New_Field_Value
FROM v_issue_history
WHERE Issue_ID = 107
ORDER BY Changed_At, Audit_ID;
```

**Result** (8 rows):

| changed_at | changed_by | field_name | old_field_value | new_field_value |
|---|---|---|---|---|
| 2026-10-31 18:57:00 | Ayesha Siddiqui | Sprint_ID |  | 2 |
| 2026-10-31 22:38:00 | Hira Naveed | Status_ID | 1 | 2 |
| 2026-11-01 07:03:00 | Hira Naveed | Status_ID | 2 | 4 |
| 2026-11-01 09:13:00 | Bilal Ahmed | Status_ID | 4 | 5 |
| 2026-11-02 09:27:00 | Ayesha Siddiqui | Sprint_ID |  | 3 |
| 2026-11-05 15:02:00 | Ayesha Siddiqui | Priority_ID | 3 | 4 |
| 2026-11-16 09:34:00 | Ayesha Siddiqui | Sprint_ID |  | 4 |
| 2026-11-30 09:14:00 | Ayesha Siddiqui | Sprint_ID |  | 5 |

*Field values are stored as text (IDs for foreign keys), as defined in Phase 5. The issue is carried through four sprints.*

## 4. Indexes with EXPLAIN evidence

### 4.1 Method

PostgreSQL creates an index for every PRIMARY KEY, UNIQUE and EXCLUDE constraint but **none for foreign key columns**, so ISSUES.Project_ID, WORK_LOGS.Issue_ID and similar columns are unindexed after Phase 6. With the 200 issues of the demo data this does not matter: the whole table is a few pages and the planner correctly prefers a sequential scan (checked: on the demo database the first and third query below still use a sequential scan after the index exists). The non-functional requirements talk about 100,000 issues (NFR-01) and a sprint with 1,000 issues and 100,000 work logs (NFR-02), so the evidence was measured on a **copy** of the database scaled to those sizes with `TrackLane_Phase7_ScaleTest_v1.sql`:

| Table | Rows in the scaled copy |
|---|---|
| ISSUES | 100,200 |
| WORK_LOGS | 100,899 |
| AUDIT_HISTORY | 200,990 |
| SPRINT_ISSUES in Sprint 5 of project 1 | 1,006 |

Plans were produced with `EXPLAIN (ANALYZE, BUFFERS)` on PostgreSQL 16, parallel workers and JIT switched off, each query run twice and the second run kept (warm cache), exactly as TrackLane_Phase7_IndexEvidence_v1.sql does. All pages were served from memory (`shared hit`), so absolute times are small; the plan shape and the number of buffers read are the reliable evidence, and the times will differ on another machine.

### 4.2 Summary

| Index | Requirement | Plan before | Plan after | Time before → after | Buffers before → after | Speed-up |
|---|---|---|---|---|---|---|
| idx_issues_project_status | NFR-01 | Seq Scan on issues | Bitmap Index Scan on idx_issues_project_status | 4.31 ms → 1.48 ms | 1141 → 1067 | 2.9x |
| idx_work_logs_issue_date | NFR-02 | Seq Scan on work_logs | Index Only Scan on idx_work_logs_issue_date | 5.88 ms → 0.54 ms | 656 → 43 | 10.8x |
| idx_audit_history_issue_changed | FR-28, NFR-10 | Seq Scan on audit_history | Index Scan on idx_audit_history_issue_changed | 6.57 ms → 0.04 ms | 1679 → 6 | 177.6x |

The gain depends on selectivity: the first index returns 2% of the table and gains about threefold, the second replaces a scan of all 100,899 work logs by index-only reads (43 buffers for the whole query instead of 656), and the third replaces a scan and sort of 200,990 history rows by a 6-buffer index scan.

### 4.3 idx_issues_project_status  (NFR-01)

Listing the issues of one project in one status is the most common board query. PostgreSQL creates no index on foreign key columns, so ISSUES.Project_ID and Status_ID have none.

```sql
CREATE INDEX idx_issues_project_status ON ISSUES (Project_ID, Status_ID);
```

Query: `SELECT Issue_ID, Title, Created_At FROM ISSUES WHERE Project_ID = 1 AND Status_ID = 2;`

**Before** (no index):

```
Seq Scan on issues  (cost=0.00..2644.00 rows=2042 width=31) (actual time=0.013..4.228 rows=2088 loops=1)
  Filter: ((project_id = 1) AND (status_id = 2))
  Rows Removed by Filter: 98112
  Buffers: shared hit=1141
Planning:
  Buffers: shared hit=92
Planning Time: 0.237 ms
Execution Time: 4.309 ms
```

**After:**

```
Bitmap Heap Scan on issues  (cost=30.16..1220.72 rows=2133 width=31) (actual time=0.207..1.355 rows=2088 loops=1)
  Recheck Cond: ((project_id = 1) AND (status_id = 2))
  Heap Blocks: exact=1063
  Buffers: shared hit=1067
  ->  Bitmap Index Scan on idx_issues_project_status  (cost=0.00..29.62 rows=2133 width=0) (actual time=0.115..0.115 rows=2088 loops=1)
        Index Cond: ((project_id = 1) AND (status_id = 2))
        Buffers: shared hit=4
Planning:
  Buffers: shared hit=107
Planning Time: 0.204 ms
Execution Time: 1.475 ms
```

### 4.4 idx_work_logs_issue_date  (NFR-02)

The sprint summary adds up the work logs of the sprint's issues inside the sprint dates. WORK_LOGS.Issue_ID has no index, so every sprint report scans the whole table. The INCLUDE columns let the report be answered from the index alone.

```sql
CREATE INDEX idx_work_logs_issue_date ON WORK_LOGS (Issue_ID, Work_Date) INCLUDE (User_ID, MinutesSpent);
```

Query: `SELECT w.User_ID, SUM(w.MinutesSpent) AS minutes FROM SPRINT_ISSUES si JOIN WORK_LOGS w ON w.Issue_ID = si.Issue_ID AND w.Work_Date BETWEEN DATE '2026-11-30' AND DATE '2026-12-13' WHERE si.Sprint_ID = 5 GROUP BY w.User_ID;`

**Before** (no index):

```
GroupAggregate  (cost=2256.89..2259.04 rows=39 width=12) (actual time=5.830..5.848 rows=5 loops=1)
  Group Key: w.user_id
  Buffers: shared hit=656
  ->  Sort  (cost=2256.89..2257.48 rows=235 width=8) (actual time=5.822..5.831 rows=210 loops=1)
        Sort Key: w.user_id
        Sort Method: quicksort  Memory: 31kB
        Buffers: shared hit=656
        ->  Hash Join  (cost=35.89..2247.64 rows=235 width=8) (actual time=0.196..5.793 rows=210 loops=1)
              Hash Cond: (w.issue_id = si.issue_id)
              Buffers: shared hit=653
              ->  Seq Scan on work_logs w  (cost=0.00..2158.48 rows=20291 width=12) (actual time=0.039..4.477 rows=20107 loops=1)
                    Filter: ((work_date >= '2026-11-30'::date) AND (work_date <= '2026-12-13'::date))
                    Rows Removed by Filter: 80792
                    Buffers: shared hit=645
              ->  Hash  (cost=23.31..23.31 rows=1006 width=4) (actual time=0.150..0.151 rows=1006 loops=1)
                    Buckets: 1024  Batches: 1  Memory Usage: 44kB
                    Buffers: shared hit=8
                    ->  Seq Scan on sprint_issues si  (cost=0.00..23.31 rows=1006 width=4) (actual time=0.005..0.078 rows=1006 loops=1)
                          Filter: (sprint_id = 5)
                          Rows Removed by Filter: 219
                          Buffers: shared hit=8
Planning:
  Buffers: shared hit=130
Planning Time: 0.330 ms
Execution Time: 5.881 ms
```

**After:**

```
HashAggregate  (cost=300.82..301.21 rows=39 width=12) (actual time=0.498..0.499 rows=5 loops=1)
  Group Key: w.user_id
  Batches: 1  Memory Usage: 24kB
  Buffers: shared hit=43
  ->  Merge Join  (cost=0.70..299.60 rows=244 width=8) (actual time=0.039..0.473 rows=210 loops=1)
        Merge Cond: (si.issue_id = w.issue_id)
        Buffers: shared hit=43
        ->  Index Only Scan using pk_sprint_issues on sprint_issues si  (cost=0.28..41.88 rows=1006 width=4) (actual time=0.023..0.081 rows=1006 loops=1)
              Index Cond: (sprint_id = 5)
              Heap Fetches: 0
              Buffers: shared hit=5
        ->  Index Only Scan using idx_work_logs_issue_date on work_logs w  (cost=0.42..2772.21 rows=19880 width=12) (actual time=0.005..0.229 rows=1712 loops=1)
              Index Cond: ((work_date >= '2026-11-30'::date) AND (work_date <= '2026-12-13'::date))
              Heap Fetches: 0
              Buffers: shared hit=38
Planning:
  Buffers: shared hit=165
Planning Time: 0.356 ms
Execution Time: 0.544 ms
```

### 4.5 idx_audit_history_issue_changed  (FR-28, NFR-10)

The history of one issue in time order is read constantly and AUDIT_HISTORY is the fastest growing table (NFR-10: one million rows). The index finds the rows of one issue already sorted.

```sql
CREATE INDEX idx_audit_history_issue_changed ON AUDIT_HISTORY (Issue_ID, Changed_At);
```

Query: `SELECT Changed_At, Field_Name, Old_Field_Value, New_Field_Value FROM AUDIT_HISTORY WHERE Issue_ID = 150 ORDER BY Changed_At;`

**Before** (no index):

```
Sort  (cost=4188.39..4188.39 rows=2 width=23) (actual time=6.547..6.548 rows=6 loops=1)
  Sort Key: changed_at
  Sort Method: quicksort  Memory: 25kB
  Buffers: shared hit=1679
  ->  Seq Scan on audit_history  (cost=0.00..4188.38 rows=2 width=23) (actual time=0.038..6.528 rows=6 loops=1)
        Filter: (issue_id = 150)
        Rows Removed by Filter: 200984
        Buffers: shared hit=1676
Planning:
  Buffers: shared hit=89
Planning Time: 0.190 ms
Execution Time: 6.570 ms
```

**After:**

```
Index Scan using idx_audit_history_issue_changed on audit_history  (cost=0.42..11.89 rows=2 width=23) (actual time=0.009..0.013 rows=6 loops=1)
  Index Cond: (issue_id = 150)
  Buffers: shared hit=6
Planning:
  Buffers: shared hit=110
Planning Time: 0.230 ms
Execution Time: 0.037 ms
```

### 4.6 What was deliberately not indexed

* Foreign key columns that are only used to join tiny tables (STATUS, PRIORITY, ISSUE_TYPE, ROLES): they have under ten rows.
* COMMENTS.Issue_ID and ATTACHMENTS.Issue_ID: the volume estimate of the SRS (12,000 and 2,000 rows per semester) is far below the point where it matters; they are the next candidates if the issue page becomes slow.
* Every extra index slows INSERT and UPDATE on its table, and AUDIT_HISTORY receives a row for every tracked change, which is why only the index that the history report needs was added there.

## 5. Traceability update

Query, view and index columns of the SRS traceability matrix (Phase 2, Section 10) for the requirements that Phase 7 satisfies.

| Requirement | Queries | Views | Indexes |
|---|---|---|---|
| FR-02 (accounts) | Q06 | v_user_directory | |
| FR-05 (roles per project) | Q12 | | |
| FR-06, FR-08 (issues, assignment) | Q03 | v_issue_overview | |
| FR-09 (workflow) | Q16 | | |
| FR-11, FR-28 (history) | Q14, Q23 | v_issue_history | idx_audit_history_issue_changed |
| FR-13, FR-14, FR-24 (dependencies, blocked issues) | Q04, Q15 | v_blocked_issues | |
| FR-17 (labels) | Q08 | | |
| FR-18 (boards) | Q05 | | |
| FR-20, FR-21, FR-26 (sprint membership, carry-over) | Q11, Q19 | v_sprint_issue_status | |
| FR-22 (work division, effort) | Q01, Q02, Q07, Q10, Q13, Q21 | v_work_division | |
| FR-23 (contributions) | Q09 | | |
| FR-25, FR-27 (sprint summary, comparison) | Q17, Q18 | v_sprint_summary, v_sprint_member_minutes | idx_work_logs_issue_date |
| FR-29, NFR-06, NFR-07 (restricted access, no credentials) | | v_user_directory, v_issue_history | |
| NFR-01 (project and status filter under 1 s) | | | idx_issues_project_status |
| NFR-02 (sprint summary under 2 s) | Q17 | v_sprint_summary | idx_work_logs_issue_date |
| NFR-10 (1,000,000 audit rows) | | | idx_audit_history_issue_changed |
| Scenarios S7, S8, S12, S14, S16 | Q04 / Q01, Q02 / Q17 / Q17 / Q23 | | |

## 6. Design notes found while writing Phase 7

1. **Sprint completion is judged at a moment, not "now".** A closed sprint is judged at the end of its last day, rebuilt from AUDIT_HISTORY (helper view v_sprint_issue_status); an open sprint is judged now. Without this, an issue reopened after a sprint closed (edge case E9, 4 issues in the data) would rewrite the figures of that closed sprint.
2. **Creating an issue is not a history row**, so the time an issue spent in To Do cannot be measured from AUDIT_HISTORY (Q14 has no To Do row). This is consistent with FR-11 (history records changes) but is a limitation for cycle-time analysis; adding a creation row or using ISSUES.Created_At as the start of To Do would remove it. It is listed as future work.
3. **The same project key exists twice** (WEB in two organizations, BR-06). Every report that shows a key also carries Project_ID or the organization.
4. **Issue keys are computed.** The display key WEB-7 is the position of the issue inside its project (Phase 5 Section 6.3), produced by a window function in v_issue_overview, not stored.
5. **Phase 8 follow-ups (done):** the role `tl_supervisor` has SELECT on 7 views only (all except the helper v_sprint_issue_status) and nothing else; scenario S17 is tested by the Phase 8 permission matrix (tests S17-01 to S17-11, all PASS).

## 7. Change log (Phase 7)

| Change | Reason |
|---|---|
| Three indexes added | Foreign key columns are unindexed in PostgreSQL; evidence in Section 4 |
| Helper view v_sprint_issue_status | One definition of "status of an issue when a sprint is judged", shared by the sprint views and Q19 |
| Scaled copy used for the index evidence | The demo data is too small for any index to be chosen |
| v2: note on view owner rights; Phase 8 follow-up marked done; index method says "twice" like the script; built on DDL v3 | Phase 8; the v1 text said three runs while the script runs each plan twice |
