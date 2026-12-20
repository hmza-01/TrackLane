# TrackLane: Data Dictionary (Phase 6)

**Members:** Rana Muhammad Hamza (BCSF25M015), Muhammad Dawood Saleh Khan (BCSF25M038)\
**Repository:** https://github.com/hmza-01/TrackLane  **DBMS:** PostgreSQL  **Source:** TrackLane_Phase6_DDL_v3.sql and TrackLane_Phase8_SchemaPatch_v1.sql  **Version:** v3

This data dictionary describes all 22 tables and 87 columns of the TrackLane database: the 85 columns created by the Phase 6 DDL and the two columns that Phase 8 adds (STATUS.Is_Initial and USER_ACCOUNTS.Db_Role, marked *Phase 8*). Types are PostgreSQL types; SERIAL is an auto-increment integer. The constraints were read from the database after running the DDL script, so they match it exactly. Constraint names are listed in the DDL script.

## 1. ORGANIZATIONS

A team, company or course section that owns users and projects.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Organization_ID | SERIAL | Unique number that identifies the organization. | PK; NOT NULL; auto-increment |
| Organization_Name | VARCHAR(100) | Name of the organization as shown to users, e.g. "Codebridge Studio". | NOT NULL; CHECK not blank |

## 2. USERS

A person who works in one organization. Users are never deleted while history refers to them.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| User_ID | SERIAL | Unique number that identifies the user. | PK; NOT NULL; auto-increment |
| Organization_ID | INT | The organization the user belongs to. | FK → ORGANIZATIONS(Organization_ID) ON DELETE RESTRICT; NOT NULL |
| User_Name | VARCHAR(100) | Full name of the person. Not unique: two people can share a name. | NOT NULL; CHECK not blank |

## 3. USER_ACCOUNTS

Login credentials of a user, kept apart from USERS so they can be protected (1:1 with USERS, optional for the user).

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Account_ID | SERIAL | Unique number that identifies the login account. | PK; NOT NULL; auto-increment |
| User_ID | INT | The user who owns this account; one account per user at most. | FK → USERS(User_ID) ON DELETE CASCADE; NOT NULL; UNIQUE |
| Email | VARCHAR(255) | E-mail address used to log in, stored in lower case. | NOT NULL; CHECK lower case; CHECK valid e-mail format; UNIQUE |
| Password_Hash | VARCHAR(255) | One-way hash of the password (for example bcrypt). The password itself is never stored. | NOT NULL; CHECK length ≥ 50 |
| Created_At | TIMESTAMP | Date and time the account was created. | NOT NULL; DEFAULT now() |
| Db_Role | VARCHAR(63) | Name of the person's PostgreSQL login, if he logs in to the database directly; NULL = no direct login. Such a login always acts as this user (BR-21). *Phase 8.* | NULL allowed; UNIQUE; CHECK lower-case role name |

## 4. ROLES

A role a user can hold in a project: Manager, Developer, QA Tester or Supervisor.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Role_ID | SERIAL | Unique number that identifies the role. | PK; NOT NULL; auto-increment |
| Role_Name | VARCHAR(50) | Name of the role, e.g. "Developer". | NOT NULL; CHECK not blank; UNIQUE |

## 5. PROJECTS

A project of one organization, led by one user and identified to people by its short key.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Project_ID | SERIAL | Unique number that identifies the project. | PK; NOT NULL; auto-increment |
| Organization_ID | INT | The organization that owns the project. | FK → ORGANIZATIONS(Organization_ID) ON DELETE RESTRICT; NOT NULL; UNIQUE (Organization_ID, Project_Key) |
| ProjectLead_ID | INT | The user who leads the project. | FK → USERS(User_ID) ON DELETE RESTRICT; NOT NULL |
| Project_Key | VARCHAR(10) | Short code people use for the project, e.g. "WEB". Unique only within the organization. | NOT NULL; CHECK 2–10 upper-case letters/digits, starting with a letter; UNIQUE (Organization_ID, Project_Key) |
| Project_Name | VARCHAR(100) | Full name of the project. | NOT NULL; CHECK not blank |

## 6. PROJECT_MEMBERS

Associative entity: the membership of one user in one project, with exactly one role.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Project_ID | INT | The project the user is a member of. | PK part (Project_ID, User_ID); FK → PROJECTS(Project_ID) ON DELETE CASCADE; NOT NULL |
| User_ID | INT | The user who is a member of the project. | PK part (Project_ID, User_ID); FK → USERS(User_ID) ON DELETE RESTRICT; NOT NULL |
| Role_ID | INT | The one role the user holds in this project. | FK → ROLES(Role_ID) ON DELETE RESTRICT; NOT NULL |

## 7. ISSUE_TYPE

Lookup table of issue kinds: Bug, Task, Story, Improvement.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| IssueType_ID | SERIAL | Unique number that identifies the issue type. | PK; NOT NULL; auto-increment |
| IssueType_Name | VARCHAR(50) | Name of the issue type, e.g. "Bug". | NOT NULL; CHECK not blank; UNIQUE |

## 8. PRIORITY

Lookup table of urgency levels: Low, Medium, High, Critical.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Priority_ID | SERIAL | Unique number that identifies the priority. | PK; NOT NULL; auto-increment |
| Priority_Name | VARCHAR(50) | Name of the priority, e.g. "High". | NOT NULL; UNIQUE; CHECK not blank |

## 9. STATUS

Workflow state of an issue, shared by all projects.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Status_ID | SERIAL | Unique number that identifies the status. | PK; NOT NULL; auto-increment |
| Status_Name | VARCHAR(50) | Name of the status, e.g. "In Review". | NOT NULL; CHECK not blank; UNIQUE |
| Is_Final | BOOLEAN | TRUE if the status ends the workflow (e.g. Done); issues in a final status count as completed in sprint reports. | NOT NULL; DEFAULT FALSE |
| Is_Initial | BOOLEAN | TRUE for the one status every new issue starts in (To Do). *Phase 8.* | NOT NULL; DEFAULT FALSE; at most one TRUE row (uq_status_one_initial); CHECK not also final |

## 10. STATUS_TRANSITIONS

Recursive M:N relationship ALLOWS_TRANSITION: one permitted move from one status to another.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| From_Status_ID | INT | The status an issue is currently in. | PK part (From_Status_ID, To_Status_ID); FK → STATUS(Status_ID) ON DELETE CASCADE; NOT NULL |
| To_Status_ID | INT | A status the issue is allowed to move to next. | PK part (From_Status_ID, To_Status_ID); FK → STATUS(Status_ID) ON DELETE CASCADE; NOT NULL; CHECK From_Status_ID ≠ To_Status_ID |

## 11. LABELS

A tag that can be attached to many issues.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Label_ID | SERIAL | Unique number that identifies the label. | PK; NOT NULL; auto-increment |
| Label_Name | VARCHAR(50) | Text of the tag, e.g. "security". | NOT NULL; CHECK not blank; UNIQUE |

## 12. BOARDS

A board of a project that shows its issues in columns.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Board_ID | SERIAL | Unique number that identifies the board. | PK; NOT NULL; auto-increment |
| Project_ID | INT | The project whose issues the board shows. | FK → PROJECTS(Project_ID) ON DELETE CASCADE; NOT NULL; UNIQUE (Project_ID, Board_Name) |
| Board_Name | VARCHAR(100) | Name of the board, unique within its project. | NOT NULL; CHECK not blank; UNIQUE (Project_ID, Board_Name) |
| Swimlane_Type | VARCHAR(30) | How the board groups issues into rows (by assignee, priority, issue type or label); NULL means no swimlanes. | NULL allowed; CHECK IN ('ASSIGNEE','PRIORITY','ISSUE_TYPE','LABEL') |

## 13. BOARD_COLUMNS

Weak entity owned by BOARDS: one column of a board, showing one status at one position.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Board_ID | INT | The board the column belongs to (owner of the weak entity). | PK part (Board_ID, Column_Name); FK → BOARDS(Board_ID) ON DELETE CASCADE; NOT NULL; UNIQUE (Board_ID, Position) |
| Column_Name | VARCHAR(50) | Title of the column; together with Board_ID it identifies the column (partial key). | PK part (Board_ID, Column_Name); NOT NULL; CHECK not blank |
| Status_ID | INT | The status whose issues are shown in this column. | FK → STATUS(Status_ID) ON DELETE RESTRICT; NOT NULL |
| Position | INT | Left-to-right order of the column on the board, starting at 1. | NOT NULL; UNIQUE (Board_ID, Position); CHECK > 0 |

## 14. ISSUES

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

## 15. SPRINTS

A time-boxed period of one project; OPEN while running, CLOSED when finished.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Sprint_ID | SERIAL | Unique number that identifies the sprint. | PK; NOT NULL; auto-increment; UNIQUE (Sprint_ID, Project_ID) |
| Project_ID | INT | The project the sprint belongs to. | FK → PROJECTS(Project_ID) ON DELETE CASCADE; NOT NULL; UNIQUE (Sprint_ID, Project_ID); UNIQUE (Project_ID, Sprint_Name) |
| Sprint_Name | VARCHAR(100) | Name of the sprint, e.g. "Sprint 3", unique within its project. | NOT NULL; CHECK not blank; UNIQUE (Project_ID, Sprint_Name) |
| Start_Date | DATE | First day of the sprint. | NOT NULL; EXCLUDE: dates may not overlap another sprint of the same project |
| End_Date | DATE | Last day of the sprint (included in the sprint). | NOT NULL; CHECK End_Date ≥ Start_Date; EXCLUDE: dates may not overlap another sprint of the same project |
| Sprint_State | VARCHAR(6) | OPEN while the sprint is running; CLOSED when finished, after which its issues cannot change. | NOT NULL; DEFAULT 'OPEN'; CHECK IN ('OPEN','CLOSED') |

## 16. SPRINT_ISSUES

M:N relationship IN_SPRINT: which issues were planned in which sprint. A carried-over issue appears in several sprints.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Sprint_ID | INT | The sprint the issue was planned in. | PK part (Sprint_ID, Issue_ID); FK (Sprint_ID, Project_ID) → SPRINTS(Sprint_ID, Project_ID) ON DELETE RESTRICT; NOT NULL |
| Issue_ID | INT | The issue planned in the sprint. | PK part (Sprint_ID, Issue_ID); FK (Issue_ID, Project_ID) → ISSUES(Issue_ID, Project_ID) ON DELETE RESTRICT; NOT NULL |
| Project_ID | INT | Project of both the sprint and the issue; repeated here so the database can check they are the same project. | NOT NULL; part of FK (Sprint_ID, Project_ID) → SPRINTS; part of FK (Issue_ID, Project_ID) → ISSUES |
| Added_At | TIMESTAMP | Date and time the issue was added to the sprint. | NOT NULL; DEFAULT now() |

## 17. ISSUE_LINKS

Recursive M:N relationship DEPENDS_ON: one issue is blocked until another issue reaches a final status.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Issue_ID | INT | The dependent issue, which is blocked. | PK part (Issue_ID, PreReq_Issue_ID); FK → ISSUES(Issue_ID) ON DELETE CASCADE; NOT NULL |
| PreReq_Issue_ID | INT | The prerequisite issue that must reach a final status first. | PK part (Issue_ID, PreReq_Issue_ID); FK → ISSUES(Issue_ID) ON DELETE CASCADE; NOT NULL; CHECK Issue_ID ≠ PreReq_Issue_ID |

## 18. ISSUE_LABELS

M:N relationship TAGGED_WITH: labels attached to issues.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Issue_ID | INT | The issue that carries the label. | PK part (Issue_ID, Label_ID); FK → ISSUES(Issue_ID) ON DELETE CASCADE; NOT NULL |
| Label_ID | INT | The label attached to the issue. | PK part (Issue_ID, Label_ID); FK → LABELS(Label_ID) ON DELETE CASCADE; NOT NULL |

## 19. COMMENTS

A text comment written by a user on an issue.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Comment_ID | SERIAL | Unique number that identifies the comment. | PK; NOT NULL; auto-increment |
| Issue_ID | INT | The issue the comment is about. | FK → ISSUES(Issue_ID) ON DELETE CASCADE; NOT NULL |
| Author_ID | INT | The user who wrote the comment. | FK → USERS(User_ID) ON DELETE RESTRICT; NOT NULL |
| Description | TEXT | Text of the comment. | NOT NULL; CHECK not blank |
| Created_At | TIMESTAMP | Date and time the comment was written. | NOT NULL; DEFAULT now() |

## 20. ATTACHMENTS

A file attached to an issue; the file itself is stored outside the database.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| Attachment_ID | SERIAL | Unique number that identifies the attachment. | PK; NOT NULL; auto-increment |
| Issue_ID | INT | The issue the file is attached to. | FK → ISSUES(Issue_ID) ON DELETE CASCADE; NOT NULL |
| Path | VARCHAR(500) | Location of the file on the file server. | NOT NULL; CHECK not blank |
| Uploaded_At | TIMESTAMP | Date and time the file was uploaded. | NOT NULL; DEFAULT now() |

## 21. WORK_LOGS

Time a user spent on an issue on one day. Kept permanently for effort and sprint reports.

| Column | Type | Meaning | Constraints |
|---|---|---|---|
| WorkLog_ID | SERIAL | Unique number that identifies the work log. | PK; NOT NULL; auto-increment |
| Issue_ID | INT | The issue that was worked on. | FK → ISSUES(Issue_ID) ON DELETE RESTRICT; NOT NULL |
| User_ID | INT | The user who did the work. | FK → USERS(User_ID) ON DELETE RESTRICT; NOT NULL |
| MinutesSpent | INT | Number of minutes worked, between 1 and 1,440 (one day). | NOT NULL; CHECK > 0; CHECK ≤ 1440 |
| Work_Date | DATE | Day the work was done; used to count effort inside sprint dates. | NOT NULL; DEFAULT CURRENT_DATE |
| Note | TEXT | Short description of what was done; optional. | NULL allowed |

## 22. AUDIT_HISTORY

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

## Changes in v3

| Change | Reason |
|---|---|
| STATUS.Is_Initial and USER_ACCOUNTS.Db_Role added, marked *Phase 8* | Columns added by TrackLane_Phase8_SchemaPatch_v1.sql |
| Source line names DDL v3 | DDL v3 changes only its final check query |
