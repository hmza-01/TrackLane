# TrackLane: Physical Database, DDL and Sample Data (Phase 6)

**Members:** Rana Muhammad Hamza (BCSF25M015), Muhammad Dawood Saleh Khan (BCSF25M038)\
**Repository:** https://github.com/hmza-01/TrackLane  **DBMS:** PostgreSQL 13 or later (tested on 16)  **Phase lead:** Muhammad Dawood Saleh Khan (role rotation, Phase 1)  **Version:** v3 (see Section 8)

## 1. Deliverables

| File | Contents |
|---|---|
| TrackLane_Phase6_DDL_v3.sql | CREATE TABLE for all 22 relations of Phase 5 with every PK, FK (with referential action), UNIQUE, NOT NULL, CHECK, DEFAULT and the EXCLUDE constraint |
| TrackLane_Phase6_SampleData_v2.sql | Realistic sample data: 3,350 rows; 990 in the largest table (AUDIT_HISTORY) |
| TrackLane_Phase6_Verify_v2.sql | Row counts, constraint counts and consistency checks C1 to C13 (18 result rows, all must return 0) |
| TrackLane_Phase6_RunLogs_v3.txt | Complete output of the three scripts on a newly created database |
| TrackLane_Phase6_VerifyResult_v2.csv | The check rows of the verify script exported as CSV |
| TrackLane_Phase6_DataDictionary_v3.pdf / .md | Data dictionary: every table and column with type, meaning and constraints (including the two columns added in Phase 8) |
| TrackLane_Phase6_DataDictionary_v3.csv | The same data dictionary exported from the database, including the meaning of each column |
| ScreenShots/ | Figures 1 to 3: the three scripts running on a clean database |
| This document | How to run, DDL highlights, sample data, evidence, data dictionary, traceability |

All SQL is plain PostgreSQL. No ORM or generated schema is used.

## 2. How to Run on a Clean Database

**psql (command line)**

```
createdb tracklane
psql -d tracklane -v ON_ERROR_STOP=1 -f TrackLane_Phase6_DDL_v3.sql
psql -d tracklane -v ON_ERROR_STOP=1 -f TrackLane_Phase6_SampleData_v2.sql
psql -d tracklane -f TrackLane_Phase6_Verify_v2.sql
```

**pgAdmin.** Create an empty database, open the Query Tool on it, open each file in the order above and press Execute (F5). The scripts contain no psql backslash commands, so they run unchanged in pgAdmin.

**Notes**

- Each script runs inside one transaction (BEGIN … COMMIT): if anything fails, nothing is left behind.
- The DDL script first drops the 22 TrackLane tables, so it can be run again on the same database. On a new database the drops do nothing (their notices are hidden with `SET client_min_messages = warning`).
- The DDL creates the extension **btree_gist** (needed by the sprint overlap constraint). It is a trusted extension: the database owner may create it without superuser rights on PostgreSQL 13 or later.
- Run the scripts as the database owner or a superuser. After the Phase 8 security script, a restricted role sees only the tables it has rights on in `information_schema`; this is why DDL v3 counts the tables from the catalog (`pg_tables`) and names any missing one.
- Phase 8: load the sample data *before* creating the audit and sprint triggers. The sample file inserts history rows directly and its closed sprints already contain their issues, which the BR-14 trigger would (correctly) refuse.

## 3. DDL Highlights

### 3.1 Constraints created

| Kind | Count | Examples |
|---|---|---|
| PRIMARY KEY | 22 | pk_board_columns (Board_ID, Column_Name): weak entity |
| FOREIGN KEY | 32 | fk_issues_assignee_member (Project_ID, Assignee_ID) → PROJECT_MEMBERS |
| UNIQUE | 13 | uq_projects_org_key, uq_sprints_project_name, uq_user_accounts_email |
| CHECK | 28 | ck_work_logs_minutes_positive, ck_sprints_dates, ck_audit_history_changed |
| EXCLUDE | 1 | ex_sprints_no_overlap (no two sprints of a project share a day) |
| NOT NULL | every column except Assignee_ID, Description (ISSUES), Swimlane_Type, Note, Old/New_Field_Value | |
| DEFAULT | 9 | now() for all timestamps, CURRENT_DATE for Work_Date, FALSE for Is_Final, 'OPEN' for Sprint_State |

Every constraint has a name (pk_, fk_, uq_, ck_, ex_ + table + meaning), so error messages tell the user which rule was broken. Only the indexes created automatically by the PRIMARY KEY, UNIQUE and EXCLUDE constraints exist; the performance indexes are added in Phase 7 so that EXPLAIN before and after can be shown.

### 3.2 Business rules enforced by this DDL

| Rule | Enforced by (constraint name) | Tested by |
|---|---|---|
| BR-02 (self) | ck_issue_links_not_self | R4 |
| BR-03 | fk_issues_reporter_member, fk_issues_assignee_member (composite FKs sharing Project_ID) | R2, R3 |
| BR-06 | uq_projects_org_key | R8, S10 |
| BR-07 | ck_work_logs_minutes_positive | R7 |
| BR-08 | pk_board_columns, uq_board_columns_position, ck_board_columns_position_positive | R9, R17 |
| BR-09 | pk_project_members + Role_ID NOT NULL | R10 |
| BR-10 | ck_sprints_dates | R11 |
| BR-11 | ex_sprints_no_overlap (EXCLUDE USING gist, daterange '[]') | R12 |
| BR-12 | uq_sprints_project_name | R13 |
| BR-13 | fk_sprint_issues_sprint, fk_sprint_issues_issue (composite FKs sharing Project_ID) | R14 |
| BR-16 | uq_user_accounts_user, uq_user_accounts_email, ck_user_accounts_email_lower | R16 |
| BR-05 (issue-delete part only) | fk_audit_history_issue ON DELETE RESTRICT: deleting an *issue* cannot remove its history | none: a direct UPDATE or DELETE on an AUDIT_HISTORY row is still accepted (R6 stays open until Phase 8, see 3.2a) |
| BR-01, BR-02 (cycles), BR-04, BR-05, BR-14, BR-15 | Need procedural code: implemented in Phase 8 (triggers T1 to T6) | Phase 8 tests P8-03 to P8-23 |

Every rule above, except the BR-05 row, was tried with an invalid statement on the loaded database and was rejected with the named constraint (for example, inserting a sprint that overlaps another sprint of the same project fails with `conflicting key value violates exclusion constraint "ex_sprints_no_overlap"`). These statements become formal test cases in Phase 9.

### 3.2a Known gaps of Phase 6 (closed in Phase 8)

With the Phase 6 scripts alone these statements are **accepted**. They are the reason the triggers of Phase 8 exist; Phase 8 closes each of them.

| Statement | Result in Phase 6 | Closed in Phase 8 by |
|---|---|---|
| `UPDATE` or `DELETE` on a row of AUDIT_HISTORY (R6) | accepted | BR-05 triggers T3; tests P8-12 to P8-14 |
| `UPDATE ISSUES SET Status_ID = Done` on a To Do issue (R1) | accepted | BR-01 trigger T1; test P8-03 |
| `INSERT` an issue directly with status Done | accepted (no initial status is defined) | STATUS.Is_Initial and trigger T1; test P8-04 |
| Move an issue to a final status while a prerequisite is not final | accepted | BR-19 triggers T1 and T4; tests P8-07, P8-19 |

Moving an issue to another project is already refused by the composite foreign keys (the reporter must be a member of the new project and SPRINT_ISSUES blocks it).

### 3.3 Data quality checks added in Phase 6

These come from the data quality rules of the SRS (Section 5.3) and are recorded in the Phase 5 change log.

| Constraint | Rule |
|---|---|
| ck_*_name_not_blank, ck_issues_title_not_blank, ck_comments_text_not_blank, ck_attachments_path_not_blank | Required text cannot be empty or only spaces (NOT NULL alone accepts '') |
| ck_user_accounts_email_lower, ck_user_accounts_email_format | E-mails stored in lower case with a valid shape, so UNIQUE(Email) is case-insensitive |
| ck_user_accounts_hash_length | Password_Hash has at least 50 characters, so a plain-text password cannot be stored (NFR-07) |
| ck_projects_key_format | Project_Key is 2 to 10 upper-case letters or digits, starting with a letter (WEB, API2) |
| ck_boards_swimlane_type | Swimlane_Type is ASSIGNEE, PRIORITY, ISSUE_TYPE, LABEL or NULL (no swimlanes) |
| ck_work_logs_minutes_max_day | One work log is at most 1,440 minutes (24 hours) |
| ck_audit_history_field | Field_Name is one of the tracked fields: Title, Description, IssueType_ID, Priority_ID, Status_ID, Assignee_ID, Sprint_ID |
| ck_audit_history_changed | Old and new values differ (edge case E2: an update that changes nothing writes no entry) |
| uq_boards_project_name | Board names are unique within a project |

## 4. Sample Data

### 4.1 Volume

| Table | Rows | | Table | Rows |
|---|---|---|---|---|
| **AUDIT_HISTORY** (largest) | **990** | | USERS | 48 |
| WORK_LOGS | 899 | | USER_ACCOUNTS | 45 |
| COMMENTS | 308 | | ISSUE_LINKS | 40 |
| ISSUE_LABELS | 305 | | SPRINTS | 36 |
| SPRINT_ISSUES | 225 | | BOARDS / LABELS | 12 / 12 |
| ISSUES | 200 | | STATUS_TRANSITIONS | 10 |
| ATTACHMENTS | 75 | | PROJECTS | 8 |
| PROJECT_MEMBERS | 58 | | STATUS / PRIORITY / ISSUE_TYPE / ROLES | 6 / 4 / 4 / 4 |
| BOARD_COLUMNS | 58 | | ORGANIZATIONS | 3 |

The main tables (ISSUES, USERS, PROJECT_MEMBERS, SPRINTS, SPRINT_ISSUES, COMMENTS, WORK_LOGS) all have more than 30 rows, and the largest table has 990 rows (course minimum 500). AUDIT_HISTORY is the largest table, as predicted in SRS Section 5.2.

### 4.2 What the data describes

One semester (Fall 2026, 28 September to 4 December) of three organizations: two university course sections (PUCIT Software Engineering Lab and PUCIT Database Systems Section B) and a small software company (Codebridge Studio). All people, e-mail addresses (domains ending in .example) and password hashes are fictional.

- **8 projects**, 25 issues each, with realistic titles (for example "Equipment catalogue does not load on slow network", "Create database migration for order status tracking"). Two organizations both have a project with key **WEB**, which shows BR-06 (key unique only within an organization, scenario S10).
- **Members and roles:** each project has one Manager (its lead), 3 to 5 Developers, 1 or 2 QA Testers and a Supervisor (instructor or director). 10 users work in two projects of their organization, with a role per project.
- **Workflow:** To Do, In Progress, On Hold, In Review, Testing, Done (final), with 10 permitted transitions. To Do → Done is not permitted (scenario R1).
- **Sprints:** two-week sprints; four projects have 5 sprints and four have 4. All but the last sprint of each project are CLOSED; the last one is OPEN and contains 4 December 2026.
- **History is simulated, not random.** Each issue moves through permitted transitions only, inside its sprint dates, with rework loops (In Review → In Progress), some reassignments, priority changes and title corrections. Every addition to or removal from a sprint has its history entry. Work logs are created while an issue is in progress, review or testing, by its assignee, a reviewer or a QA tester; a few short "initial investigation before planning" logs were made while the issue was still To Do. Comments, work logs and history entries are written by Managers, Developers and QA Testers only: Supervisors are read-only (check C12).

Edge cases from SRS Appendix A that the data contains:

| Edge case | Present in the data |
|---|---|
| E5 unassigned issues | 13 issues |
| E6 issues without work logs | 38 issues |
| E9 completed issue reopened | 4 issues (Done → In Progress, then added to and worked on in the next sprint) |
| E10 carried-over issues | 42 issues appear in two or more sprints |
| E12 time logged outside sprint dates | 7 work logs |
| Removal from an open sprint | 2 issues (history shows the removal) |
| Blocked issues | 10 issues depend on an issue that is not Done; no Done issue has an unfinished prerequisite (check C13) |
| Users without login account | 3 users (1:1 relationship with optional participation) |
| Backlog issues never planned | 26 issues |

### 4.3 How the data was produced

The data set is a list of plain INSERT statements with explicit key values, so every foreign key can be read and checked by hand. The rows were generated with a small script (recorded in the AI usage log) that simulates the workflow described above with a fixed random seed, then reviewed against the rules. At the end of the file `setval()` moves each SERIAL sequence past the largest key, so later inserts without a key value work normally.

### 4.4 Consistency of the data

TrackLane_Phase6_Verify_v2.sql checks rules that the Phase 8 triggers enforce for new data, plus organization rules proposed in Phase 5. All 18 result rows (checks C1 to C13) return **0 violations**:

| Check | Meaning |
|---|---|
| C1 | Every recorded status change is a permitted transition (BR-01) |
| C2, C3 | The last recorded status and assignee equal the current values in ISSUES (BR-04); an issue with no status history must still be To Do |
| C4 | No dependency cycles, checked with a recursive query (BR-02) |
| C5 | No history entry is older than its issue |
| C6 | Issues were added to sprints within the sprint dates (the closed-sprint rule BR-14 itself needs the Phase 8 trigger) |
| C7, C7b | Every sprint membership has its "added" history entry, and every recorded removal is reflected in SPRINT_ISSUES (BR-15) |
| C8 | Work logs, comments and history entries were made by project members (membership only; roles are checked by C12) |
| C9, C10 | Members and leads belong to the project's organization; each lead is a Manager member (proposed BR-17, BR-18) |
| C11 | Each project has exactly one open sprint |
| C12 | No read-only Supervisor wrote a comment, work log or history entry (SRS stakeholder table, scenario S17) |
| C13 | No Done issue has a prerequisite that is not in a final status (proposed BR-19) |

## 5. Proof That the Scripts Run on a Clean Database

The three scripts were run in order on a newly created PostgreSQL 16 database; the full output is in TrackLane_Phase6_RunLogs_v3.txt. It contains no ERROR line. Summary of the output:

```
$ psql -d tracklane -v ON_ERROR_STOP=1 -f TrackLane_Phase6_DDL_v3.sql
SET / BEGIN / DROP TABLE (x22) / CREATE EXTENSION / CREATE TABLE (x22) / COMMIT
 tracklane_tables = 22, missing_tables = none

$ psql -d tracklane -v ON_ERROR_STOP=1 -f TrackLane_Phase6_SampleData_v2.sql
BEGIN / TRUNCATE TABLE / INSERT 0 3 / INSERT 0 48 / ... / setval (x16) / COMMIT

$ psql -d tracklane -f TrackLane_Phase6_Verify_v2.sql
 22 tables, largest AUDIT_HISTORY = 990 rows
 constraints: c 28 | f 32 | p 22 | u 13 | x 1
 C1 ... C13: violations = 0 (18 rows)
```

**Figures.** Figures 1 to 3 show the terminal output of that run (DDL v3, SampleData v2, Verify v2). Replace them with screenshots of your own terminal if your instructor wants a screenshot of your machine; the output must be the same.

<figure><img src="ScreenShots/TrackLane_Phase6_DDL_v3.png" style="width:40%"><figcaption>Figure 1. DDL run: 22 DROP TABLE, CREATE EXTENSION, 22 CREATE TABLE, COMMIT, tracklane_tables = 22 and no missing table.</figcaption></figure>

<figure><img src="ScreenShots/TrackLane_Phase6_DBPopulate1_v3.png" style="width:40%"> <img src="ScreenShots/TrackLane_Phase6_DBPopulate2_v3.png" style="width:40%"><figcaption>Figure 2. Sample data run: TRUNCATE and the INSERT statements (left), the setval calls and the final COMMIT (right).</figcaption></figure>

<figure><img src="ScreenShots/TrackLane_Phase6_SQLVerify_v3.png" style="width:50%"><figcaption>Figure 3. Verification: row counts of all 22 tables (largest AUDIT_HISTORY = 990), constraint counts, and checks C1 to C13 (18 rows) all with 0 violations.</figcaption></figure>

## 6. Data Dictionary

The data dictionary is also provided as separate files: TrackLane_Phase6_DataDictionary_v3.pdf / .md, and TrackLane_Phase6_DataDictionary_v3.csv (exported from the database, with a column_meaning column). It includes the two columns that Phase 8 adds (STATUS.Is_Initial, USER_ACCOUNTS.Db_Role), marked as such. Types are PostgreSQL types; SERIAL is an auto-increment integer. The constraints were read from the database after running the DDL script, so they match it exactly.

### 6.1 ORGANIZATIONS

A team, company or course section that owns users and projects.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Organization_ID | SERIAL | Unique number that identifies the organization. | PK; NOT NULL; auto-increment |
| Organization_Name | VARCHAR(100) | Name of the organization as shown to users, e.g. "Codebridge Studio". | NOT NULL; CHECK not blank |

### 6.2 USERS

A person who works in one organization. Users are never deleted while history refers to them.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| User_ID | SERIAL | Unique number that identifies the user. | PK; NOT NULL; auto-increment |
| Organization_ID | INT | The organization the user belongs to. | FK → ORGANIZATIONS(Organization_ID) ON DELETE RESTRICT; NOT NULL |
| User_Name | VARCHAR(100) | Full name of the person. Not unique: two people can share a name. | NOT NULL; CHECK not blank |

### 6.3 USER_ACCOUNTS

Login credentials of a user, kept apart from USERS so they can be protected (1:1 with USERS, optional for the user).

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Account_ID | SERIAL | Unique number that identifies the login account. | PK; NOT NULL; auto-increment |
| User_ID | INT | The user who owns this account; one account per user at most. | FK → USERS(User_ID) ON DELETE CASCADE; NOT NULL; UNIQUE |
| Email | VARCHAR(255) | E-mail address used to log in, stored in lower case. | NOT NULL; CHECK lower case; CHECK valid e-mail format; UNIQUE |
| Password_Hash | VARCHAR(255) | One-way hash of the password (for example bcrypt). The password itself is never stored. | NOT NULL; CHECK length ≥ 50 |
| Created_At | TIMESTAMP | Date and time the account was created. | NOT NULL; DEFAULT now() |
| Db_Role | VARCHAR(63) | Name of the person's PostgreSQL login, if he logs in to the database directly; NULL = no direct login. Such a login always acts as this user (BR-21). *Added in Phase 8.* | NULL allowed; UNIQUE; CHECK lower-case role name |

### 6.4 ROLES

A role a user can hold in a project: Manager, Developer, QA Tester or Supervisor.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Role_ID | SERIAL | Unique number that identifies the role. | PK; NOT NULL; auto-increment |
| Role_Name | VARCHAR(50) | Name of the role, e.g. "Developer". | NOT NULL; CHECK not blank; UNIQUE |

### 6.5 PROJECTS

A project of one organization, led by one user and identified to people by its short key.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Project_ID | SERIAL | Unique number that identifies the project. | PK; NOT NULL; auto-increment |
| Organization_ID | INT | The organization that owns the project. | FK → ORGANIZATIONS(Organization_ID) ON DELETE RESTRICT; NOT NULL; UNIQUE (Organization_ID, Project_Key) |
| ProjectLead_ID | INT | The user who leads the project. | FK → USERS(User_ID) ON DELETE RESTRICT; NOT NULL |
| Project_Key | VARCHAR(10) | Short code people use for the project, e.g. "WEB". Unique only within the organization. | NOT NULL; CHECK 2–10 upper-case letters/digits, starting with a letter; UNIQUE (Organization_ID, Project_Key) |
| Project_Name | VARCHAR(100) | Full name of the project. | NOT NULL; CHECK not blank |

### 6.6 PROJECT_MEMBERS

Associative entity: the membership of one user in one project, with exactly one role.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Project_ID | INT | The project the user is a member of. | PK part (Project_ID, User_ID); FK → PROJECTS(Project_ID) ON DELETE CASCADE; NOT NULL |
| User_ID | INT | The user who is a member of the project. | PK part (Project_ID, User_ID); FK → USERS(User_ID) ON DELETE RESTRICT; NOT NULL |
| Role_ID | INT | The one role the user holds in this project. | FK → ROLES(Role_ID) ON DELETE RESTRICT; NOT NULL |

### 6.7 ISSUE_TYPE

Lookup table of issue kinds: Bug, Task, Story, Improvement.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| IssueType_ID | SERIAL | Unique number that identifies the issue type. | PK; NOT NULL; auto-increment |
| IssueType_Name | VARCHAR(50) | Name of the issue type, e.g. "Bug". | NOT NULL; CHECK not blank; UNIQUE |

### 6.8 PRIORITY

Lookup table of urgency levels: Low, Medium, High, Critical.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Priority_ID | SERIAL | Unique number that identifies the priority. | PK; NOT NULL; auto-increment |
| Priority_Name | VARCHAR(50) | Name of the priority, e.g. "High". | NOT NULL; UNIQUE; CHECK not blank |

### 6.9 STATUS

Workflow state of an issue, shared by all projects.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Status_ID | SERIAL | Unique number that identifies the status. | PK; NOT NULL; auto-increment |
| Status_Name | VARCHAR(50) | Name of the status, e.g. "In Review". | NOT NULL; CHECK not blank; UNIQUE |
| Is_Final | BOOLEAN | TRUE if the status ends the workflow (e.g. Done); issues in a final status count as completed in sprint reports. | NOT NULL; DEFAULT FALSE |
| Is_Initial | BOOLEAN | TRUE for the one status every new issue starts in (To Do). *Added in Phase 8.* | NOT NULL; DEFAULT FALSE; at most one TRUE row (uq_status_one_initial); CHECK not also final |

### 6.10 STATUS_TRANSITIONS

Recursive M:N relationship ALLOWS_TRANSITION: one permitted move from one status to another.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| From_Status_ID | INT | The status an issue is currently in. | PK part (From_Status_ID, To_Status_ID); FK → STATUS(Status_ID) ON DELETE CASCADE; NOT NULL |
| To_Status_ID | INT | A status the issue is allowed to move to next. | PK part (From_Status_ID, To_Status_ID); FK → STATUS(Status_ID) ON DELETE CASCADE; NOT NULL; CHECK From_Status_ID ≠ To_Status_ID |

### 6.11 LABELS

A tag that can be attached to many issues.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Label_ID | SERIAL | Unique number that identifies the label. | PK; NOT NULL; auto-increment |
| Label_Name | VARCHAR(50) | Text of the tag, e.g. "security". | NOT NULL; CHECK not blank; UNIQUE |

### 6.12 BOARDS

A board of a project that shows its issues in columns.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Board_ID | SERIAL | Unique number that identifies the board. | PK; NOT NULL; auto-increment |
| Project_ID | INT | The project whose issues the board shows. | FK → PROJECTS(Project_ID) ON DELETE CASCADE; NOT NULL; UNIQUE (Project_ID, Board_Name) |
| Board_Name | VARCHAR(100) | Name of the board, unique within its project. | NOT NULL; CHECK not blank; UNIQUE (Project_ID, Board_Name) |
| Swimlane_Type | VARCHAR(30) | How the board groups issues into rows (by assignee, priority, issue type or label); NULL means no swimlanes. | NULL allowed; CHECK IN ('ASSIGNEE','PRIORITY','ISSUE_TYPE','LABEL') |

### 6.13 BOARD_COLUMNS

Weak entity owned by BOARDS: one column of a board, showing one status at one position.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Board_ID | INT | The board the column belongs to (owner of the weak entity). | PK part (Board_ID, Column_Name); FK → BOARDS(Board_ID) ON DELETE CASCADE; NOT NULL; UNIQUE (Board_ID, Position) |
| Column_Name | VARCHAR(50) | Title of the column; together with Board_ID it identifies the column (partial key). | PK part (Board_ID, Column_Name); NOT NULL; CHECK not blank |
| Status_ID | INT | The status whose issues are shown in this column. | FK → STATUS(Status_ID) ON DELETE RESTRICT; NOT NULL |
| Position | INT | Left-to-right order of the column on the board, starting at 1. | NOT NULL; UNIQUE (Board_ID, Position); CHECK > 0 |

### 6.14 ISSUES

A unit of work (bug, task, story, improvement) in one project.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Issue_ID | SERIAL | Unique number that identifies the issue. | PK; NOT NULL; auto-increment; UNIQUE (Issue_ID, Project_ID) |
| Project_ID | INT | The project the issue belongs to. | FK → PROJECTS(Project_ID) ON DELETE RESTRICT; NOT NULL; UNIQUE (Issue_ID, Project_ID); part of FK (Project_ID, Reporter_ID) → PROJECT_MEMBERS; part of FK (Project_ID, Assignee_ID) → PROJECT_MEMBERS |
| Reporter_ID | INT | The project member who reported the issue. | FK (Project_ID, Reporter_ID) → PROJECT_MEMBERS(Project_ID, User_ID) ON DELETE RESTRICT; NOT NULL |
| Assignee_ID | INT | The project member responsible for the issue; NULL while the issue is unassigned. | FK (Project_ID, Assignee_ID) → PROJECT_MEMBERS(Project_ID, User_ID) ON DELETE RESTRICT; NULL allowed |
| IssueType_ID | INT | The kind of issue (bug, task, story, improvement). | FK → ISSUE_TYPE(IssueType_ID) ON DELETE RESTRICT; NOT NULL |
| Priority_ID | INT | How urgent the issue is. | FK → PRIORITY(Priority_ID) ON DELETE RESTRICT; NOT NULL |
| Status_ID | INT | The current workflow status of the issue. | FK → STATUS(Status_ID) ON DELETE RESTRICT; NOT NULL |
| Title | VARCHAR(200) | Short one-line summary of the issue. | NOT NULL; CHECK not blank |
| Description | TEXT | Full details of the issue; may be empty. | NULL allowed |
| Created_At | TIMESTAMP | Date and time the issue was reported. | NOT NULL; DEFAULT now() |

### 6.15 SPRINTS

A time-boxed period of one project; OPEN while running, CLOSED when finished.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Sprint_ID | SERIAL | Unique number that identifies the sprint. | PK; NOT NULL; auto-increment; UNIQUE (Sprint_ID, Project_ID) |
| Project_ID | INT | The project the sprint belongs to. | FK → PROJECTS(Project_ID) ON DELETE CASCADE; NOT NULL; UNIQUE (Sprint_ID, Project_ID); UNIQUE (Project_ID, Sprint_Name) |
| Sprint_Name | VARCHAR(100) | Name of the sprint, e.g. "Sprint 3", unique within its project. | NOT NULL; CHECK not blank; UNIQUE (Project_ID, Sprint_Name) |
| Start_Date | DATE | First day of the sprint. | NOT NULL; EXCLUDE: dates may not overlap another sprint of the same project |
| End_Date | DATE | Last day of the sprint (included in the sprint). | NOT NULL; CHECK End_Date ≥ Start_Date; EXCLUDE: dates may not overlap another sprint of the same project |
| Sprint_State | VARCHAR(6) | OPEN while the sprint is running; CLOSED when finished, after which its issues cannot change. | NOT NULL; DEFAULT 'OPEN'; CHECK IN ('OPEN','CLOSED') |

### 6.16 SPRINT_ISSUES

M:N relationship IN_SPRINT: which issues were planned in which sprint. A carried-over issue appears in several sprints.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Sprint_ID | INT | The sprint the issue was planned in. | PK part (Sprint_ID, Issue_ID); FK (Sprint_ID, Project_ID) → SPRINTS(Sprint_ID, Project_ID) ON DELETE RESTRICT; NOT NULL |
| Issue_ID | INT | The issue planned in the sprint. | PK part (Sprint_ID, Issue_ID); FK (Issue_ID, Project_ID) → ISSUES(Issue_ID, Project_ID) ON DELETE RESTRICT; NOT NULL |
| Project_ID | INT | Project of both the sprint and the issue; repeated here so the database can check they are the same project. | NOT NULL; part of FK (Sprint_ID, Project_ID) → SPRINTS; part of FK (Issue_ID, Project_ID) → ISSUES |
| Added_At | TIMESTAMP | Date and time the issue was added to the sprint. | NOT NULL; DEFAULT now() |

### 6.17 ISSUE_LINKS

Recursive M:N relationship DEPENDS_ON: one issue is blocked until another issue reaches a final status.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Issue_ID | INT | The dependent issue, which is blocked. | PK part (Issue_ID, PreReq_Issue_ID); FK → ISSUES(Issue_ID) ON DELETE CASCADE; NOT NULL |
| PreReq_Issue_ID | INT | The prerequisite issue that must reach a final status first. | PK part (Issue_ID, PreReq_Issue_ID); FK → ISSUES(Issue_ID) ON DELETE CASCADE; NOT NULL; CHECK Issue_ID ≠ PreReq_Issue_ID |

### 6.18 ISSUE_LABELS

M:N relationship TAGGED_WITH: labels attached to issues.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Issue_ID | INT | The issue that carries the label. | PK part (Issue_ID, Label_ID); FK → ISSUES(Issue_ID) ON DELETE CASCADE; NOT NULL |
| Label_ID | INT | The label attached to the issue. | PK part (Issue_ID, Label_ID); FK → LABELS(Label_ID) ON DELETE CASCADE; NOT NULL |

### 6.19 COMMENTS

A text comment written by a user on an issue.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Comment_ID | SERIAL | Unique number that identifies the comment. | PK; NOT NULL; auto-increment |
| Issue_ID | INT | The issue the comment is about. | FK → ISSUES(Issue_ID) ON DELETE CASCADE; NOT NULL |
| Author_ID | INT | The user who wrote the comment. | FK → USERS(User_ID) ON DELETE RESTRICT; NOT NULL |
| Description | TEXT | Text of the comment. | NOT NULL; CHECK not blank |
| Created_At | TIMESTAMP | Date and time the comment was written. | NOT NULL; DEFAULT now() |

### 6.20 ATTACHMENTS

A file attached to an issue; the file itself is stored outside the database.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Attachment_ID | SERIAL | Unique number that identifies the attachment. | PK; NOT NULL; auto-increment |
| Issue_ID | INT | The issue the file is attached to. | FK → ISSUES(Issue_ID) ON DELETE CASCADE; NOT NULL |
| Path | VARCHAR(500) | Location of the file on the file server. | NOT NULL; CHECK not blank |
| Uploaded_At | TIMESTAMP | Date and time the file was uploaded. | NOT NULL; DEFAULT now() |

### 6.21 WORK_LOGS

Time a user spent on an issue on one day. Kept permanently for effort and sprint reports.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| WorkLog_ID | SERIAL | Unique number that identifies the work log. | PK; NOT NULL; auto-increment |
| Issue_ID | INT | The issue that was worked on. | FK → ISSUES(Issue_ID) ON DELETE RESTRICT; NOT NULL |
| User_ID | INT | The user who did the work. | FK → USERS(User_ID) ON DELETE RESTRICT; NOT NULL |
| MinutesSpent | INT | Number of minutes worked, between 1 and 1,440 (one day). | NOT NULL; CHECK > 0; CHECK ≤ 1440 |
| Work_Date | DATE | Day the work was done; used to count effort inside sprint dates. | NOT NULL; DEFAULT CURRENT_DATE |
| Note | TEXT | Short description of what was done; optional. | NULL allowed |

### 6.22 AUDIT_HISTORY

Append-only record of one change to one tracked field of an issue (who, when, old value, new value).

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Audit_ID | SERIAL | Unique number that identifies the history entry; also gives the order of entries. | PK; NOT NULL; auto-increment |
| Issue_ID | INT | The issue that was changed. | FK → ISSUES(Issue_ID) ON DELETE RESTRICT; NOT NULL |
| Updater_ID | INT | The user who made the change (the acting user). | FK → USERS(User_ID) ON DELETE RESTRICT; NOT NULL |
| Field_Name | VARCHAR(50) | Which tracked field changed: Title, Description, IssueType_ID, Priority_ID, Status_ID, Assignee_ID, or Sprint_ID for sprint membership. | NOT NULL; CHECK IN (Title, Description, IssueType_ID, Priority_ID, Status_ID, Assignee_ID, Sprint_ID) |
| Old_Field_Value | TEXT | Value before the change, as text (IDs as numbers); NULL means there was no value, e.g. unassigned or not in the sprint. | NULL allowed; CHECK old value differs from new value |
| New_Field_Value | TEXT | Value after the change, as text; NULL means the value was removed, e.g. issue unassigned or removed from the sprint. | NULL allowed; CHECK old value differs from new value |
| Changed_At | TIMESTAMP | Date and time the change was made. | NOT NULL; DEFAULT now() |

## 7. Traceability Update

The SRS traceability matrix gains the physical objects that satisfy each requirement (Phase 7 to 9 columns are added later).

| Requirement | Table(s) | Phase 6 constraint(s) |
|---|---|---|
| FR-01 | ORGANIZATIONS, USERS | fk_users_organization |
| FR-02 | USER_ACCOUNTS | uq_user_accounts_user, uq_user_accounts_email, ck_user_accounts_hash_length |
| FR-03 | PROJECTS | uq_projects_org_key, ck_projects_key_format |
| FR-04 | PROJECTS | fk_projects_lead (NOT NULL) |
| FR-05 | PROJECT_MEMBERS | pk_project_members, fk_project_members_role |
| FR-06, FR-07, FR-08 | ISSUES | fk_issues_reporter_member, fk_issues_assignee_member, fk_issues_type, fk_issues_priority, fk_issues_status |
| FR-09, FR-10 | STATUS, STATUS_TRANSITIONS | uq_status_name, pk_status_transitions, ck_status_transitions_not_self (+ Phase 8 trigger) |
| FR-11, FR-12 | AUDIT_HISTORY | ck_audit_history_field, ck_audit_history_changed, fk_audit_history_issue RESTRICT (+ Phase 8 triggers) |
| FR-13, FR-14 | ISSUE_LINKS | pk_issue_links, ck_issue_links_not_self (+ Phase 8 cycle trigger) |
| FR-15 | WORK_LOGS | ck_work_logs_minutes_positive, ck_work_logs_minutes_max_day |
| FR-16 | COMMENTS, ATTACHMENTS | fk_comments_issue, fk_attachments_issue |
| FR-17 | LABELS, ISSUE_LABELS | uq_labels_name, pk_issue_labels |
| FR-18 | BOARDS, BOARD_COLUMNS | pk_board_columns, uq_board_columns_position, ck_board_columns_position_positive, uq_boards_project_name |
| FR-19 | SPRINTS | ck_sprints_dates, ex_sprints_no_overlap, uq_sprints_project_name, ck_sprints_state |
| FR-20, FR-21 | SPRINT_ISSUES | fk_sprint_issues_sprint, fk_sprint_issues_issue (+ Phase 8 triggers) |
| FR-22 to FR-28 | reports | Data: sample data covers every report, including edge cases E5 to E12 (Section 4.2) |
| NFR-03 | all | 96 named constraints (Section 3.1) |
| NFR-07 | USER_ACCOUNTS | ck_user_accounts_hash_length; credentials in a separate table |
| NFR-10 | AUDIT_HISTORY | Largest table in the sample data (990 rows); SERIAL key supports over 2 billion rows |

## 8. Changes

The v1 draft of Phases 5 and 6 was prepared early by Rana Muhammad Hamza as a fallback. Muhammad Dawood Saleh Khan, the phase lead, reviewed it against the database, corrected the points below and re-ran all scripts.

| Change | Reason |
|---|---|
| Header: both members, Dawood as phase lead; same in the data dictionary and the DDL header | Match the Phase 1 plan (role rotation) |
| New Section 3.2a; BR-05 row reworded | v1 claimed every rule was tested and rejected, but direct UPDATE/DELETE on AUDIT_HISTORY, To Do → Done by UPDATE and inserting an issue as Done are accepted until Phase 8 |
| Sample data: comments 140, 188, 238 now written by project members | They were written by Supervisors, who are read-only in the SRS; new check C12 |
| Sample data: links (7,2), (58,33), (151,147) re-pointed to issues that were Done earlier (7→12, 58→4, 151→126) | Three Done issues depended on unfinished issues; new check C13 and proposed BR-19. Blocked issues go from 13 to 10 |
| Verify v2: C2 also covers issues without history, C6 relabelled, C7b added (removals), C12 and C13 added | Blind spots found while reviewing v1 |
| Example issue title in 4.2 replaced | "Category search crashes on empty input" is not in the data |
| Scripts, run log, screenshots and data dictionary renamed to _v2 | Re-run on a clean database by Dawood after the changes |
| v3: DDL v3: the final check counts the 22 tables from pg_tables and lists any missing table | information_schema.tables shows only tables the current role has rights on; after the Phase 8 security script a restricted role saw fewer than 22 |
| v3: Section 3.2a marked closed by Phase 8; data dictionary shows STATUS.Is_Initial and USER_ACCOUNTS.Db_Role (Phase 8) | Phase 8 |
| v3: run log v3; figures redone with DDL v3 and Verify v2 (the v1 figures showed the v1 scripts and 13 check rows); `Data_Dictionary.csv` and `RunLogs_v2csv` renamed to follow the naming rule | The v2 document referred to figure and log files that did not exist |
