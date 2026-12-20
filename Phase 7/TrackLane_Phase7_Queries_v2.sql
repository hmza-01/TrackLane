
-- TrackLane - Phase 7: Beginner-first queries
-- File: TrackLane_Phase7_Queries_v2.sql
-- DBMS: PostgreSQL 13 or later

-- Requirement coverage:
--   21 queries total
--   5 multi-table JOIN queries 
--   3 GROUP BY / HAVING queries 
--   3 subquery queries 
--   2 window function / CTE queries 
--   2 set-operation queries 
--
==============================

-- Q01: What projects are in the database?
-- One output row represents one project.
SELECT Project_ID, Project_Key, Project_Name
FROM PROJECTS
ORDER BY Project_Name;
-- Example result: 5 | ATT | Attendance Analytics Dashboard

-- Q02: What are the first ten issues?
-- LIMIT keeps the output short and easy to inspect.
SELECT Issue_ID, Title
FROM ISSUES
ORDER BY Issue_ID
LIMIT 10;
-- Example result: 1 | Absence heatmap times out with large data

-- Q03: What workflow statuses can an issue have?
SELECT Status_ID, Status_Name, Is_Final
FROM STATUS
ORDER BY Status_ID;
-- Example result: 1 | To Do | false

-- Q04: What are the sprints for project 1?
-- Project_ID 1 is the WEB project in the sample data.
SELECT Sprint_ID, Sprint_Name, Start_Date, End_Date, Sprint_State
FROM SPRINTS
WHERE Project_ID = 1
ORDER BY Start_Date;
-- Example result: 1 | Sprint 1 | 2026-10-05 | 2026-10-18 | CLOSED

-- Q05: Which issues have not been assigned to anyone?
-- IS NULL checks for a missing value.
SELECT Issue_ID, Project_ID, Title
FROM ISSUES
WHERE Assignee_ID IS NULL
ORDER BY Issue_ID
LIMIT 10;
-- Example result: 36 | 1 | Document API for item detail page

-- Q06: Which work logs are at least two hours long?
-- 120 minutes is two hours. This is a simple filter on one table.
SELECT WorkLog_ID, Issue_ID, User_ID, MinutesSpent, Work_Date
FROM WORK_LOGS
WHERE MinutesSpent >= 120
ORDER BY MinutesSpent DESC
LIMIT 10;
-- Example result: 174 | 16 | 12 | 240 | 2026-10-25


-- Q07: What is the current status of each issue?
-- ISSUES stores the status ID; STATUS stores the readable status name.
SELECT issue.Issue_ID, issue.Title, workflow_status.Status_Name
FROM ISSUES AS issue
JOIN STATUS AS workflow_status
    ON workflow_status.Status_ID = issue.Status_ID
ORDER BY issue.Issue_ID
LIMIT 10;
-- Example result: 1 | Absence heatmap times out with large data | Done

-- Q08: Which organization owns each project?
-- Organization_ID connects PROJECTS to ORGANIZATIONS.
SELECT project.Project_Key, project.Project_Name, organization.Organization_Name
FROM PROJECTS AS project
JOIN ORGANIZATIONS AS organization
    ON organization.Organization_ID = project.Organization_ID
ORDER BY organization.Organization_Name, project.Project_Name;
-- Example result: CRM | Client Onboarding CRM | Codebridge Studio

-- Q09: Who reported and who is assigned to each issue?
-- The USERS table is joined twice: once for the reporter and once for the
-- assignee. LEFT JOIN keeps issues that have no assignee.
SELECT issue.Issue_ID,
       issue.Title,
       reporter.User_Name AS Reporter,
       COALESCE(assignee.User_Name, 'Unassigned') AS Assignee
FROM ISSUES AS issue
JOIN USERS AS reporter
    ON reporter.User_ID = issue.Reporter_ID
LEFT JOIN USERS AS assignee
    ON assignee.User_ID = issue.Assignee_ID
ORDER BY issue.Issue_ID
LIMIT 10;
-- Example result: 1 | Absence heatmap times out with large data | Umair Saleem | Anam Qureshi

-- Q10: Who wrote each comment, and which issue is it about?
-- COMMENTS connects to both the person who wrote it and its issue.
SELECT comment.Comment_ID,
       author.User_Name AS Comment_Author,
       issue.Title AS Issue_Title,
       comment.Created_At
FROM COMMENTS AS comment
JOIN USERS AS author
    ON author.User_ID = comment.Author_ID
JOIN ISSUES AS issue
    ON issue.Issue_ID = comment.Issue_ID
ORDER BY comment.Comment_ID
LIMIT 10;
-- Example result: 1 | Umair Saleem | Absence heatmap times out with large data | 2026-10-01 12:52:00

-- Q11: Which status is shown in each board column?
-- A board column stores IDs; the joins show the board and status names.
SELECT board.Board_Name,
       board_column.Column_Name,
       workflow_status.Status_Name,
       board_column.Position
FROM BOARD_COLUMNS AS board_column
JOIN BOARDS AS board
    ON board.Board_ID = board_column.Board_ID
JOIN STATUS AS workflow_status
    ON workflow_status.Status_ID = board_column.Status_ID
WHERE board.Project_ID = 1
ORDER BY board.Board_Name, board_column.Position;
-- Example result: WEB QA Board | Ready for QA | In Review | 1

-- ============================================================
-- LEVEL 3: GROUPS AND TOTALS
-- GROUP BY makes one result row for each group.
-- HAVING filters the groups after their totals are calculated.
-- ============================================================

-- Q12: How many issues does each project have?
-- HAVING keeps projects with at least 20 issues.
SELECT project.Project_ID,
       project.Project_Key,
       COUNT(issue.Issue_ID) AS Issue_Count
FROM PROJECTS AS project
JOIN ISSUES AS issue
    ON issue.Project_ID = project.Project_ID
GROUP BY project.Project_ID, project.Project_Key
HAVING COUNT(issue.Issue_ID) >= 20
ORDER BY project.Project_Key;
-- Example result: 7 | API | 25

-- Q13: How many minutes has each person logged?
-- SUM adds a person's work-log minutes. HAVING hides totals below one hour.
SELECT person.User_ID,
       person.User_Name,
       SUM(work_log.MinutesSpent) AS Total_Minutes
FROM WORK_LOGS AS work_log
JOIN USERS AS person
    ON person.User_ID = work_log.User_ID
GROUP BY person.User_ID, person.User_Name
HAVING SUM(work_log.MinutesSpent) >= 60
ORDER BY Total_Minutes DESC
LIMIT 10;
-- Example result: 30 | Anam Qureshi | 4605

-- Q14: How many issues are in each status?
-- This is the same grouping idea, now grouping issues by their status.
SELECT workflow_status.Status_Name,
       COUNT(issue.Issue_ID) AS Issue_Count
FROM STATUS AS workflow_status
JOIN ISSUES AS issue
    ON issue.Status_ID = workflow_status.Status_ID
GROUP BY workflow_status.Status_ID, workflow_status.Status_Name
HAVING COUNT(issue.Issue_ID) >= 20
ORDER BY Issue_Count DESC;
-- Example result: Done | 116


-- Q15: Which projects have at least one issue?
-- The inner query returns project IDs that appear in ISSUES.
-- IN keeps projects whose ID is in that list.
SELECT Project_ID, Project_Key, Project_Name
FROM PROJECTS
WHERE Project_ID IN (
    SELECT Project_ID
    FROM ISSUES
)
ORDER BY Project_ID;
-- Example result: 1 | WEB | Campus Lost and Found Portal

-- Q16: Which issues have at least one comment?
-- EXISTS checks whether a matching comment can be found for each issue.
-- The inner query uses the current outer issue's ID, so it is correlated.
SELECT issue.Issue_ID, issue.Title
FROM ISSUES AS issue
WHERE EXISTS (
    SELECT 1
    FROM COMMENTS AS comment
    WHERE comment.Issue_ID = issue.Issue_ID
)
ORDER BY issue.Issue_ID
LIMIT 10;
-- Example result: 1 | Absence heatmap times out with large data

-- Q17: How many comments does each issue have?
-- The inner COUNT runs for the issue on the current outer row.
-- Issues with no comments get a count of zero.
SELECT issue.Issue_ID,
       issue.Title,
       (
           SELECT COUNT(*)
           FROM COMMENTS AS comment
           WHERE comment.Issue_ID = issue.Issue_ID
       ) AS Comment_Count
FROM ISSUES AS issue
ORDER BY issue.Issue_ID
LIMIT 10;
-- Example result: 1 | Absence heatmap times out with large data | 3


-- Q18: What number is each issue within its project?
-- ROW_NUMBER counts issues in order. PARTITION BY restarts the count for
-- each project, so every project begins at 1.
SELECT Project_ID,
       Issue_ID,
       Title,
       ROW_NUMBER() OVER (
           PARTITION BY Project_ID
           ORDER BY Issue_ID
       ) AS Issue_Number_In_Project
FROM ISSUES
ORDER BY Project_ID, Issue_ID
LIMIT 20;
-- Example result: 1 | 2 | Write unit tests for item detail page | 1

-- Q19: Who logged the most time?
-- The CTE (the named result after WITH) totals minutes per person first.
-- RANK then orders those totals; equal totals receive the same rank.
WITH Minutes_Per_Person AS (
    SELECT User_ID, SUM(MinutesSpent) AS Total_Minutes
    FROM WORK_LOGS
    GROUP BY User_ID
)
SELECT person.User_Name,
       Minutes_Per_Person.Total_Minutes,
       RANK() OVER (ORDER BY Minutes_Per_Person.Total_Minutes DESC) AS Minutes_Rank
FROM Minutes_Per_Person
JOIN USERS AS person
    ON person.User_ID = Minutes_Per_Person.User_ID
ORDER BY Minutes_Rank, person.User_Name
LIMIT 10;
-- Example result: Anam Qureshi | 4605 | 1

-- Q20: Who either wrote a comment or logged work?
-- UNION combines the two user-ID lists and removes duplicates.
SELECT person.User_ID, person.User_Name
FROM USERS AS person
WHERE person.User_ID IN (
    SELECT Author_ID
    FROM COMMENTS

    UNION

    SELECT User_ID
    FROM WORK_LOGS
)
ORDER BY person.User_ID
LIMIT 10;
-- Example result: 3 | Ayesha Siddiqui

-- Q21: Who both reported an issue and wrote a comment?
-- INTERSECT keeps only user IDs that appear in both SELECT results.
SELECT person.User_ID, person.User_Name
FROM USERS AS person
JOIN (
    SELECT Reporter_ID AS User_ID
    FROM ISSUES

    INTERSECT

    SELECT Author_ID AS User_ID
    FROM COMMENTS
) AS reporters_who_commented
    ON reporters_who_commented.User_ID = person.User_ID
ORDER BY person.User_ID
LIMIT 10;
-- Example result: 3 | Ayesha Siddiqui
