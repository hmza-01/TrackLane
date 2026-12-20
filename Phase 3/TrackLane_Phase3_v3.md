# TrackLane: Entities, Attributes and Relationships (Phase 3)

**Members:** Rana Muhammad Hamza (BCSF25M015), Muhammad Dawood Saleh Khan (BCSF25M038)\
**Repository:** https://github.com/hmza-01/TrackLane  **DBMS:** PostgreSQL  **Version:** v3 (Phase 8: STATUS.Is_Initial, USER_ACCOUNTS.Db_Role, BR-20, BR-21; see Section 6)

The data model has **18 entities** (Section 1) and **28 relationships** (Section 3). Four many-to-many relationships have no entity of their own and become tables in Phase 5 (Section 2), giving 22 tables in total. Data types are PostgreSQL types. Foreign key (FK) attributes are listed so that this model matches the schema exactly; in the ERD they are represented by relationships.

## 1. Entities and Attributes

### 1.1 ORGANIZATIONS

A team, company or course section that owns users and projects.

| Attribute | Data type | Key | Nullable | Unique | Notes |
|---|---|---|---|---|---|
| Organization_ID | SERIAL | PK | No | Yes | Auto-generated |
| Organization_Name | VARCHAR(100) | – | No | No | – |

### 1.2 USERS

A person who works in an organization.

| Attribute | Data type | Key | Nullable | Unique | Notes |
|---|---|---|---|---|---|
| User_ID | SERIAL | PK | No | Yes | Auto-generated |
| Organization_ID | INT | FK | No | No | → ORGANIZATIONS |
| User_Name | VARCHAR(100) | – | No | No | – |

### 1.3 USER_ACCOUNTS

Login credentials of a user. One-to-one with USERS; kept separate so credentials can be protected.

| Attribute | Data type | Key | Nullable | Unique | Notes |
|---|---|---|---|---|---|
| Account_ID | SERIAL | PK | No | Yes | Auto-generated |
| User_ID | INT | FK | No | Yes | → USERS |
| Email | VARCHAR(255) | – | No | Yes | – |
| Password_Hash | VARCHAR(255) | – | No | No | – |
| Created_At | TIMESTAMP | – | No | No | Default now() |
| Db_Role | VARCHAR(63) | – | Yes | Yes | Name of the person's PostgreSQL login, if the person logs in to the database directly; NULL = no direct login (added in Phase 8, BR-21) |

### 1.4 ROLES

A role a user can hold in a project (for example Manager, Developer, QA Tester, Supervisor).

| Attribute | Data type | Key | Nullable | Unique | Notes |
|---|---|---|---|---|---|
| Role_ID | SERIAL | PK | No | Yes | Auto-generated |
| Role_Name | VARCHAR(50) | – | No | Yes | – |

### 1.5 PROJECTS

A project of one organization, led by one user. Project_Key is the short code people use (for example WEB).

| Attribute | Data type | Key | Nullable | Unique | Notes |
|---|---|---|---|---|---|
| Project_ID | SERIAL | PK | No | Yes | Auto-generated |
| Organization_ID | INT | FK | No | Unique together: (Organization_ID, Project_Key) | → ORGANIZATIONS |
| ProjectLead_ID | INT | FK | No | No | → USERS |
| Project_Key | VARCHAR(10) | – | No | Unique together: (Organization_ID, Project_Key) | – |
| Project_Name | VARCHAR(100) | – | No | No | – |

### 1.6 PROJECT_MEMBERS

Associative entity: the membership of one user in one project, with exactly one role. Reporters and assignees of issues are project members.

| Attribute | Data type | Key | Nullable | Unique | Notes |
|---|---|---|---|---|---|
| Project_ID | INT | PK, FK | No | Unique together: (Project_ID, User_ID) (PK) | → PROJECTS |
| User_ID | INT | PK, FK | No | Unique together: (Project_ID, User_ID) (PK) | → USERS |
| Role_ID | INT | FK | No | No | → ROLES |

### 1.7 ISSUE_TYPE

Kind of issue (for example Bug, Task, Story).

| Attribute | Data type | Key | Nullable | Unique | Notes |
|---|---|---|---|---|---|
| IssueType_ID | SERIAL | PK | No | Yes | Auto-generated |
| IssueType_Name | VARCHAR(50) | – | No | Yes | – |

### 1.8 PRIORITY

Urgency level of an issue (for example Low, Medium, High).

| Attribute | Data type | Key | Nullable | Unique | Notes |
|---|---|---|---|---|---|
| Priority_ID | SERIAL | PK | No | Yes | Auto-generated |
| Priority_Name | VARCHAR(50) | – | No | Yes | – |

### 1.9 STATUS

Workflow state of an issue (for example To Do, In Progress, Done). Is_Final marks the end states; Is_Initial marks the one status every new issue starts in.

| Attribute | Data type | Key | Nullable | Unique | Notes |
|---|---|---|---|---|---|
| Status_ID | SERIAL | PK | No | Yes | Auto-generated |
| Status_Name | VARCHAR(50) | – | No | Yes | – |
| Is_Final | BOOLEAN | – | No | No | Default FALSE |
| Is_Initial | BOOLEAN | – | No | At most one row TRUE | Default FALSE; never TRUE together with Is_Final (added in Phase 8) |

### 1.10 LABELS

A tag that can be attached to many issues.

| Attribute | Data type | Key | Nullable | Unique | Notes |
|---|---|---|---|---|---|
| Label_ID | SERIAL | PK | No | Yes | Auto-generated |
| Label_Name | VARCHAR(50) | – | No | Yes | – |

### 1.11 BOARDS

A board of a project that shows its issues in columns.

| Attribute | Data type | Key | Nullable | Unique | Notes |
|---|---|---|---|---|---|
| Board_ID | SERIAL | PK | No | Yes | Auto-generated |
| Project_ID | INT | FK | No | Unique together: (Project_ID, Board_Name) | → PROJECTS |
| Board_Name | VARCHAR(100) | – | No | Unique together: (Project_ID, Board_Name) | – |
| Swimlane_Type | VARCHAR(30) | – | Yes | No | – |

### 1.12 BOARD_COLUMNS

Weak entity owned by BOARDS: a named column of one board, linked to a status and shown at a position. Column_Name is the partial key.

| Attribute | Data type | Key | Nullable | Unique | Notes |
|---|---|---|---|---|---|
| Board_ID | INT | PK, FK | No | Unique together: (Board_ID, Column_Name) (PK); Unique together: (Board_ID, Position) | → BOARDS |
| Column_Name | VARCHAR(50) | PK (partial key) | No | Unique together: (Board_ID, Column_Name) (PK) | – |
| Status_ID | INT | FK | No | No | → STATUS |
| Position | INT | – | No | Unique together: (Board_ID, Position) | CHECK > 0 |

### 1.13 ISSUES

A unit of work (bug, task, story) in one project.

| Attribute | Data type | Key | Nullable | Unique | Notes |
|---|---|---|---|---|---|
| Issue_ID | SERIAL | PK | No | Yes; Unique together: (Issue_ID, Project_ID) | Auto-generated |
| Project_ID | INT | FK | No | Unique together: (Issue_ID, Project_ID) | → PROJECTS |
| Reporter_ID | INT | FK | No | No | FK (Project_ID, Reporter_ID) → PROJECT_MEMBERS |
| Assignee_ID | INT | FK | Yes | No | FK (Project_ID, Assignee_ID) → PROJECT_MEMBERS |
| IssueType_ID | INT | FK | No | No | → ISSUE_TYPE |
| Priority_ID | INT | FK | No | No | → PRIORITY |
| Status_ID | INT | FK | No | No | → STATUS |
| Title | VARCHAR(200) | – | No | No | – |
| Description | TEXT | – | Yes | No | – |
| Created_At | TIMESTAMP | – | No | No | Default now() |

### 1.14 SPRINTS

A time-boxed period of one project, OPEN or CLOSED.

| Attribute | Data type | Key | Nullable | Unique | Notes |
|---|---|---|---|---|---|
| Sprint_ID | SERIAL | PK | No | Yes; Unique together: (Sprint_ID, Project_ID) | Auto-generated |
| Project_ID | INT | FK | No | Unique together: (Project_ID, Sprint_Name); Unique together: (Sprint_ID, Project_ID) | → PROJECTS |
| Sprint_Name | VARCHAR(100) | – | No | Unique together: (Project_ID, Sprint_Name) | – |
| Start_Date | DATE | – | No | No | – |
| End_Date | DATE | – | No | No | CHECK End_Date >= Start_Date |
| Sprint_State | VARCHAR(6) | – | No | No | CHECK IN ('OPEN','CLOSED'); Default 'OPEN' |

### 1.15 AUDIT_HISTORY

One recorded change to one tracked field of an issue: who, when, old value and new value. Append-only.

| Attribute | Data type | Key | Nullable | Unique | Notes |
|---|---|---|---|---|---|
| Audit_ID | SERIAL | PK | No | Yes | Auto-generated |
| Issue_ID | INT | FK | No | No | → ISSUES |
| Updater_ID | INT | FK | No | No | → USERS |
| Field_Name | VARCHAR(50) | – | No | No | – |
| Old_Field_Value | TEXT | – | Yes | No | – |
| New_Field_Value | TEXT | – | Yes | No | – |
| Changed_At | TIMESTAMP | – | No | No | Default now() |

### 1.16 COMMENTS

A text comment written by a user on an issue.

| Attribute | Data type | Key | Nullable | Unique | Notes |
|---|---|---|---|---|---|
| Comment_ID | SERIAL | PK | No | Yes | Auto-generated |
| Issue_ID | INT | FK | No | No | → ISSUES |
| Author_ID | INT | FK | No | No | → USERS |
| Description | TEXT | – | No | No | – |
| Created_At | TIMESTAMP | – | No | No | Default now() |

### 1.17 ATTACHMENTS

A file attached to an issue, stored as a file path.

| Attribute | Data type | Key | Nullable | Unique | Notes |
|---|---|---|---|---|---|
| Attachment_ID | SERIAL | PK | No | Yes | Auto-generated |
| Issue_ID | INT | FK | No | No | → ISSUES |
| Path | VARCHAR(500) | – | No | No | – |
| Uploaded_At | TIMESTAMP | – | No | No | Default now() |

### 1.18 WORK_LOGS

Minutes a user spent on an issue on a given date, with an optional note.

| Attribute | Data type | Key | Nullable | Unique | Notes |
|---|---|---|---|---|---|
| WorkLog_ID | SERIAL | PK | No | Yes | Auto-generated |
| Issue_ID | INT | FK | No | No | → ISSUES |
| User_ID | INT | FK | No | No | → USERS |
| MinutesSpent | INT | – | No | No | CHECK > 0 |
| Work_Date | DATE | – | No | No | Default CURRENT_DATE |
| Note | TEXT | – | Yes | No | – |

## 2. Many-to-Many Relationships That Become Tables

### 2.1 STATUS_TRANSITIONS

Recursive many-to-many relationship ALLOWS_TRANSITION on STATUS: each row is one permitted move from one status to another.

| Attribute | Data type | Key | Nullable | Unique | Notes |
|---|---|---|---|---|---|
| From_Status_ID | INT | PK, FK | No | Unique together: (From_Status_ID, To_Status_ID) (PK) | → STATUS |
| To_Status_ID | INT | PK, FK | No | Unique together: (From_Status_ID, To_Status_ID) (PK) | CHECK From_Status_ID <> To_Status_ID; → STATUS |

### 2.2 ISSUE_LINKS

Recursive many-to-many relationship DEPENDS_ON on ISSUES: Issue_ID depends on (is blocked by) PreReq_Issue_ID.

| Attribute | Data type | Key | Nullable | Unique | Notes |
|---|---|---|---|---|---|
| Issue_ID | INT | PK, FK | No | Unique together: (Issue_ID, PreReq_Issue_ID) (PK) | → ISSUES |
| PreReq_Issue_ID | INT | PK, FK | No | Unique together: (Issue_ID, PreReq_Issue_ID) (PK) | CHECK Issue_ID <> PreReq_Issue_ID; → ISSUES |

### 2.3 ISSUE_LABELS

Many-to-many relationship TAGGED_WITH between ISSUES and LABELS.

| Attribute | Data type | Key | Nullable | Unique | Notes |
|---|---|---|---|---|---|
| Issue_ID | INT | PK, FK | No | Unique together: (Issue_ID, Label_ID) (PK) | → ISSUES |
| Label_ID | INT | PK, FK | No | Unique together: (Issue_ID, Label_ID) (PK) | → LABELS |

### 2.4 SPRINT_ISSUES

Many-to-many relationship IN_SPRINT between SPRINTS and ISSUES, with the attribute Added_At. Project_ID ties both sides to the same project.

| Attribute | Data type | Key | Nullable | Unique | Notes |
|---|---|---|---|---|---|
| Sprint_ID | INT | PK, FK | No | Unique together: (Sprint_ID, Issue_ID) (PK) | – |
| Issue_ID | INT | PK, FK | No | Unique together: (Sprint_ID, Issue_ID) (PK) | – |
| Project_ID | INT | FK | No | No | FK (Sprint_ID, Project_ID) → SPRINTS; FK (Issue_ID, Project_ID) → ISSUES |
| Added_At | TIMESTAMP | – | No | No | Default now() |

## 3. Relationships

Participation: **total** means every instance of that entity must take part; **partial** means it may not.

| # | Relationship | Plain English | Cardinality | Participation |
|---|---|---|---|---|
| 1 | HAS_USERS (ORGANIZATIONS – USERS) | One organization has many users; a user belongs to exactly one organization. | 1:N | USERS total, ORGANIZATIONS partial |
| 2 | HAS_PROJECTS (ORGANIZATIONS – PROJECTS) | One organization has many projects; a project belongs to exactly one organization. | 1:N | PROJECTS total, ORGANIZATIONS partial |
| 3 | HAS_ACCOUNT (USERS – USER_ACCOUNTS) | A user has at most one login account; an account belongs to exactly one user. | 1:1 | USER_ACCOUNTS total, USERS partial |
| 4 | LEADS (USERS – PROJECTS) | One user can lead many projects; a project is led by exactly one user. | 1:N | PROJECTS total, USERS partial |
| 5 | MEMBER_OF (USERS – PROJECT_MEMBERS) | One user can have many memberships; a membership belongs to exactly one user. | 1:N | PROJECT_MEMBERS total, USERS partial |
| 6 | HAS_MEMBERS (PROJECTS – PROJECT_MEMBERS) | One project has many memberships; a membership belongs to exactly one project. | 1:N | PROJECT_MEMBERS total, PROJECTS partial |
| 7 | HAS_ROLE (ROLES – PROJECT_MEMBERS) | One role is held in many memberships; a membership has exactly one role. | 1:N | PROJECT_MEMBERS total, ROLES partial |
| 8 | CONTAINS (PROJECTS – ISSUES) | One project contains many issues; an issue belongs to exactly one project. | 1:N | ISSUES total, PROJECTS partial |
| 9 | REPORTED_BY (PROJECT_MEMBERS – ISSUES) | One project member reports many issues; an issue has exactly one reporter, who is a member of its project. | 1:N | ISSUES total, PROJECT_MEMBERS partial |
| 10 | ASSIGNED_TO (PROJECT_MEMBERS – ISSUES) | One project member can be assigned many issues; an issue has at most one assignee, who is a member of its project. | 1:N | both partial |
| 11 | HAS_TYPE (ISSUE_TYPE – ISSUES) | One issue type applies to many issues; an issue has exactly one type. | 1:N | ISSUES total, ISSUE_TYPE partial |
| 12 | HAS_PRIORITY (PRIORITY – ISSUES) | One priority applies to many issues; an issue has exactly one priority. | 1:N | ISSUES total, PRIORITY partial |
| 13 | HAS_STATUS (STATUS – ISSUES) | One status applies to many issues; an issue has exactly one current status. | 1:N | ISSUES total, STATUS partial |
| 14 | ALLOWS_TRANSITION (STATUS – STATUS), recursive | A status can be the "from" status of many permitted moves and the "to" status of many permitted moves. | M:N | both partial |
| 15 | HAS_BOARD (PROJECTS – BOARDS) | One project has many boards; a board belongs to exactly one project. | 1:N | BOARDS total, PROJECTS partial |
| 16 | HAS_COLUMNS (BOARDS – BOARD_COLUMNS), identifying | One board has many columns; a column belongs to exactly one board and is identified by the board plus its name. | 1:N | BOARD_COLUMNS total, BOARDS partial |
| 17 | USES_STATUS (STATUS – BOARD_COLUMNS) | One status is shown by many board columns; a column shows exactly one status. | 1:N | BOARD_COLUMNS total, STATUS partial |
| 18 | HAS_SPRINTS (PROJECTS – SPRINTS) | One project has many sprints; a sprint belongs to exactly one project. | 1:N | SPRINTS total, PROJECTS partial |
| 19 | IN_SPRINT (SPRINTS – ISSUES) | A sprint contains many issues; an issue can be in many sprints (when carried over). Attribute: Added_At. | M:N | both partial |
| 20 | DEPENDS_ON (ISSUES – ISSUES), recursive | An issue can depend on many issues and can block many issues. | M:N | both partial |
| 21 | TAGGED_WITH (ISSUES – LABELS) | An issue can have many labels; a label can be on many issues. | M:N | both partial |
| 22 | HAS_COMMENTS (ISSUES – COMMENTS) | One issue has many comments; a comment belongs to exactly one issue. | 1:N | COMMENTS total, ISSUES partial |
| 23 | WRITTEN_BY (USERS – COMMENTS) | One user writes many comments; a comment has exactly one author. | 1:N | COMMENTS total, USERS partial |
| 24 | HAS_ATTACHMENTS (ISSUES – ATTACHMENTS) | One issue has many attachments; an attachment belongs to exactly one issue. | 1:N | ATTACHMENTS total, ISSUES partial |
| 25 | HAS_WORK_LOGS (ISSUES – WORK_LOGS) | One issue has many work logs; a work log is for exactly one issue. | 1:N | WORK_LOGS total, ISSUES partial |
| 26 | RECORDED_BY (USERS – WORK_LOGS) | One user records many work logs; a work log is recorded by exactly one user. | 1:N | WORK_LOGS total, USERS partial |
| 27 | HAS_AUDIT_HISTORY (ISSUES – AUDIT_HISTORY) | One issue has many audit entries; an audit entry is about exactly one issue. | 1:N | AUDIT_HISTORY total, ISSUES partial |
| 28 | UPDATED_BY (USERS – AUDIT_HISTORY) | One user makes many recorded changes; an audit entry was made by exactly one user. | 1:N | AUDIT_HISTORY total, USERS partial |

Summary: one 1:1 relationship (3), four M:N relationships (14, 19, 20, 21), two of them self-referencing (14, 20), and twenty-three 1:N relationships, including one identifying relationship with a weak entity (16).

## 4. Weak Entities and Special Attributes

| Kind | Where | Explanation |
|---|---|---|
| Weak entity | BOARD_COLUMNS | Has no identity without its board. Owner: BOARDS, identifying relationship HAS_COLUMNS, partial key Column_Name. Primary key (Board_ID, Column_Name). |
| Associative entity | PROJECT_MEMBERS | Turns the user–project membership into an entity, because memberships take part in other relationships (HAS_ROLE, REPORTED_BY, ASSIGNED_TO). Primary key (Project_ID, User_ID). |
| Composite attribute | SPRINTS.Sprint_Period | Made of Start_Date and End_Date; stored as the two simple attributes. |
| Multivalued attribute | Labels of an issue | An issue can have several labels; modelled as entity LABELS with the M:N relationship TAGGED_WITH instead of a multivalued column. |
| Multivalued attribute | Attachments of an issue | An issue can have several files; modelled as entity ATTACHMENTS. |
| Multivalued attribute | Allowed next statuses of a status | Modelled as the recursive M:N relationship ALLOWS_TRANSITION. |
| Derived attribute | ISSUES.Total_Minutes_Logged | Sum of WORK_LOGS.MinutesSpent for the issue. Not stored; computed in queries and views. |
| Derived attribute | SPRINTS.Completion_Rate | Completed issues divided by planned issues of the sprint. Not stored; computed in queries and views. |

## 5. Business Rules and How the Database Enforces Them

| ID | Rule | Enforcement |
|---|---|---|
| BR-01 | A status change is allowed only if the move exists in STATUS_TRANSITIONS. | Trigger (BEFORE UPDATE OF Status_ID on ISSUES) |
| BR-02 | An issue cannot depend on itself, and dependency cycles are rejected. | CHECK (Issue_ID <> PreReq_Issue_ID) + trigger with recursive query on ISSUE_LINKS |
| BR-03 | The reporter and the assignee of an issue must be members of the issue's project. | Composite FKs (Project_ID, Reporter_ID) and (Project_ID, Assignee_ID) → PROJECT_MEMBERS |
| BR-04 | Every change to a tracked issue field writes an audit history entry. | Trigger (AFTER UPDATE on ISSUES) |
| BR-05 | Audit history entries cannot be edited or deleted. | Triggers rejecting UPDATE, DELETE and TRUNCATE on AUDIT_HISTORY |
| BR-06 | A project key is unique within an organization. | UNIQUE (Organization_ID, Project_Key) |
| BR-07 | Work-log minutes must be greater than zero. | CHECK (MinutesSpent > 0) |
| BR-08 | Board column names and positions are unique within a board, and positions are positive. | PK (Board_ID, Column_Name), UNIQUE (Board_ID, Position), CHECK (Position > 0) |
| BR-09 | A user has exactly one role in a given project. | PK (Project_ID, User_ID) on PROJECT_MEMBERS, Role_ID NOT NULL |
| BR-10 | A sprint's end date cannot be before its start date. | CHECK (End_Date >= Start_Date) |
| BR-11 | Sprints of the same project cannot overlap in time. | EXCLUDE constraint on (Project_ID, date range) |
| BR-12 | Sprint names are unique within a project. | UNIQUE (Project_ID, Sprint_Name) |
| BR-13 | An issue can only be added to a sprint of its own project. | Composite FKs (Sprint_ID, Project_ID) → SPRINTS and (Issue_ID, Project_ID) → ISSUES |
| BR-14 | Issues cannot be added to or removed from a closed sprint. | Trigger (BEFORE INSERT, UPDATE, DELETE on SPRINT_ISSUES) |
| BR-15 | Adding or removing an issue to or from a sprint is recorded in the issue's history. | Trigger (AFTER INSERT, UPDATE, DELETE on SPRINT_ISSUES) |
| BR-16 | A user has at most one login account, and e-mail addresses are unique. | UNIQUE (User_ID) and UNIQUE (Email) on USER_ACCOUNTS |
| BR-17 | Members and the lead of a project belong to the project's organization. | Trigger (BEFORE INSERT, UPDATE on PROJECT_MEMBERS and PROJECTS) |
| BR-18 | The lead of a project is a member of that project with the Manager role. | Deferred constraint trigger on PROJECTS and PROJECT_MEMBERS |
| BR-19 | An issue cannot move to a final status while a prerequisite issue it depends on is not final, and a finished issue cannot get an unfinished prerequisite. | Trigger (BEFORE UPDATE OF Status_ID on ISSUES; BEFORE INSERT OR UPDATE on ISSUE_LINKS) |
| BR-20 | Only a non-Supervisor member of an issue's project may create or change it, or write work logs and comments on it. | Triggers (BEFORE INSERT OR UPDATE on WORK_LOGS and COMMENTS) and the checks of the Phase 8 routines |
| BR-21 | A person logged in with a login linked to a user acts only as that user. | UNIQUE USER_ACCOUNTS.Db_Role, function fn_current_actor and the WORK_LOGS / COMMENTS triggers |

## 6. Changes in v3 (Phase 8)

| Change | Reason |
|---|---|
| STATUS.Is_Initial (BOOLEAN, NOT NULL, default FALSE; at most one row TRUE; never also final) | The starting status of a new issue is data, like Is_Final (Phase 8 decision D1; closes Phase 5 review finding 8) |
| USER_ACCOUNTS.Db_Role (VARCHAR(63), nullable, UNIQUE) | Links a database login to a user so a person cannot act as somebody else (Phase 8 decision D7, BR-21) |
| BR-19 extended to new links; BR-20 and BR-21 added | Phase 8 triggers |

The table count stays 22; the number of columns in the database grows from 85 to 87.
