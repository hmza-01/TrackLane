# TrackLane: Phase 7 Queries and Views

- **Members:** Rana Muhammad Hamza and Muhammad Dawood Saleh Khan
- **Repository:** https://github.com/hmza-01/TrackLane
- **Database:** PostgreSQL 13 or later
- **Version:** V2
- **Based on:** Phase 6 schema and sample data

## 1. What this phase does

Phase 7 uses SQL to answer questions about projects, issues, work, comments, and sprints. This V2 is intentionally organized for learning: queries start with simple one-table `SELECT` statements and gradually introduce joins, totals, subqueries, window functions, and set operations. The views are kept very simple.

The sample data is fictional. Issue IDs, project IDs, and other numbers in the examples refer to the Phase 6 sample data.

## 2. Run the scripts

Run these commands from the repository root in PowerShell, with PostgreSQL running and an empty database named `tracklane`:

```powershell
psql -d tracklane -v ON_ERROR_STOP=1 -f ".\Phase 6\TrackLane_Phase6_DDL_v2.sql"
psql -d tracklane -v ON_ERROR_STOP=1 -f ".\Phase 6\TrackLane_Phase6_SampleData_v2.sql"
psql -d tracklane -v ON_ERROR_STOP=1 -f ".\Phase 7\TrackLane_Phase7_Views_v2.sql"
psql -d tracklane -v ON_ERROR_STOP=1 -f ".\Phase 7\TrackLane_Phase7_Queries_v2.sql"
```

The views and queries can also be run separately after Phase 6. The query script reads the tables directly and does not depend on the views.

## 3. Query requirements covered

The semester-project brief asks for at least 20 queries, with examples from several SQL categories. This script contains 21:

| Brief requirement | Queries | What they demonstrate |
|---|---|---|
| At least 20 queries | Q01-Q21 | 21 queries, each with a question and sample result |
| Five multi-table joins, including an outer join | Q07-Q11 | Joining issues, statuses, projects, users, comments, and boards; Q09 uses `LEFT JOIN` |
| Three `GROUP BY` and `HAVING` queries | Q12-Q14 | Counting issues and adding work-log minutes |
| Three subquery queries, including a correlated one | Q15-Q17 | `IN`, `EXISTS`, and a per-issue comment count |
| Two window function / CTE queries | Q18-Q19 | `ROW_NUMBER`, a CTE, and `RANK` |
| Two set-operation queries | Q20-Q21 | `UNION` and `INTERSECT` |

### Reading a query

- `FROM` says which table the query starts from.
- `JOIN` adds matching rows from another table.
- `WHERE` filters rows.
- `GROUP BY` combines rows so `COUNT` or `SUM` can calculate a total.
- `HAVING` filters those groups.
- `ORDER BY` sorts the answer; `LIMIT` keeps the result short.

The queries are grouped by difficulty in [TrackLane_Phase7_Queries_v2.sql](./TrackLane_Phase7_Queries_v2.sql). Each question, full SQL statement, and example result is in that file.

### Query guide

| Query | Question |
|---|---|
| Q01 | What projects are in the database? |
| Q02 | What are the first ten issues? |
| Q03 | What workflow statuses can an issue have? |
| Q04 | What are the sprints for project 1? |
| Q05 | Which issues have not been assigned? |
| Q06 | Which work logs are at least two hours long? |
| Q07 | What is the current status of each issue? |
| Q08 | Which organization owns each project? |
| Q09 | Who reported and who is assigned to each issue? |
| Q10 | Who wrote each comment, and which issue is it about? |
| Q11 | Which status is shown in each board column? |
| Q12 | How many issues does each project have? |
| Q13 | How many minutes has each person logged? |
| Q14 | How many issues are in each status? |
| Q15 | Which projects have at least one issue? |
| Q16 | Which issues have at least one comment? |
| Q17 | How many comments does each issue have? |
| Q18 | What number is each issue within its project? |
| Q19 | Who logged the most time? |
| Q20 | Who either wrote a comment or logged work? |
| Q21 | Who both reported an issue and wrote a comment? |

## 4. Three simple views

A **view** is a saved `SELECT` statement. It behaves like a table when queried, but it does not store a second copy of the rows. Each V2 view reads from one table only: there are no joins, totals, subqueries, or window functions.

| View | Source table | Purpose |
|---|---|---|
| `v_user_directory` | `USERS` | Basic user information; does not show login e-mails or password hashes |
| `v_project_list` | `PROJECTS` | Basic project information |
| `v_issue_list` | `ISSUES` | Basic issue information |

### `v_user_directory`

```sql
CREATE VIEW v_user_directory AS
SELECT User_ID,
       Organization_ID,
       User_Name
FROM USERS;
```

Example:

```sql
SELECT User_ID, User_Name
FROM v_user_directory
ORDER BY User_ID
LIMIT 3;
```

Example result: `1 | Dr. Saima Farooq`

This view leaves out the separate `USER_ACCOUNTS` table, so its result does not contain e-mail addresses or password hashes. The view definition alone does not set permissions: database roles and grants must prevent a restricted user from reading the underlying tables directly.

### `v_project_list`

```sql
CREATE VIEW v_project_list AS
SELECT Project_ID,
       Organization_ID,
       Project_Key,
       Project_Name
FROM PROJECTS;
```

Example:

```sql
SELECT Project_Key, Project_Name
FROM v_project_list
ORDER BY Project_ID
LIMIT 3;
```

Example result: `WEB | Campus Lost and Found Portal`

### `v_issue_list`

```sql
CREATE VIEW v_issue_list AS
SELECT Issue_ID,
       Project_ID,
       Title,
       Reporter_ID,
       Assignee_ID,
       IssueType_ID,
       Priority_ID,
       Status_ID,
       Created_At
FROM ISSUES;
```

Example:

```sql
SELECT Issue_ID, Title, Status_ID
FROM v_issue_list
ORDER BY Issue_ID
LIMIT 3;
```

Example result: `1 | Absence heatmap times out with large data | 6`

The issue view shows the stored IDs directly. Joining to lookup tables to display names is deliberately left to the join examples in the query script.

## 5. Scope note

This shortened V2 focuses on the queries and simple views. It does **not** include index creation or scale-test evidence. The semester-project brief lists indexes with `EXPLAIN` evidence as a Phase 7 requirement; confirm with the instructor whether that part can be omitted for this submission.

## 6. AI-use reminder

Use the scripts and examples as study material: both group members should be able to explain and modify the SQL. Record this AI assistance in the project's AI usage log according to the semester-project brief.
