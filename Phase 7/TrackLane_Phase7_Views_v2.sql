


-- View order:
--   1. v_user_directory: user information without login credentials
--   2. v_project_list: project information
--   3. v_issue_list: issue information


SET client_min_messages = warning;

-- Remove the earlier views from the bottom of their dependency chain upward.
DROP VIEW IF EXISTS v_blocked_issues;
DROP VIEW IF EXISTS v_issue_history;
DROP VIEW IF EXISTS v_sprint_summary;
DROP VIEW IF EXISTS v_sprint_issue_status;
DROP VIEW IF EXISTS v_sprint_member_minutes;
DROP VIEW IF EXISTS v_work_division;
DROP VIEW IF EXISTS v_issue_overview;
DROP VIEW IF EXISTS v_issue_list;
DROP VIEW IF EXISTS v_project_list;
DROP VIEW IF EXISTS v_user_directory;


-- This view reads only from USERS.
-- USER_ACCOUNTS is a separate table, so its e-mails and password hashes
-- are not included in this view.
CREATE VIEW v_user_directory AS
SELECT User_ID,
       Organization_ID,
       User_Name
FROM USERS;



-- This view reads project details from one table.
CREATE VIEW v_project_list AS
SELECT Project_ID,
       Organization_ID,
       Project_Key,
       Project_Name
FROM PROJECTS;




-- This view reads issue details from one table.
-- Values such as Status_ID and Assignee_ID are IDs, just like in ISSUES.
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

