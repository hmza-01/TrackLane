# TrackLane: Relational Schema and Normalization (Phase 5)

**Members:** Rana Muhammad Hamza (BCSF25M015), Muhammad Dawood Saleh Khan (BCSF25M038)\
**Repository:** https://github.com/hmza-01/TrackLane  **DBMS:** PostgreSQL  **Phase lead:** Muhammad Dawood Saleh Khan (role rotation)  **Version:** v3 (see Sections 9 and 10)\
**Files:** TrackLane_Phase5_v2.drawio (schema diagram source), TrackLane_Phase5_v2.png (export), this document

This phase maps the Phase 4 Chen ERD (18 entities, 28 relationships) to **22 relations**, gives every primary key, foreign key and referential action with its reason, lists the functional dependencies of every relation, proves normalization from three unnormalized spreadsheets, and documents the one intentional denormalization. Section 7 lists the errors and inconsistencies found while reviewing Phases 1 to 4 and how they were fixed. Table and column names are exactly those of Phase 3 and of the Phase 6 DDL.

## 1. Relational Schema Diagram

![](TrackLane_Phase5_v2.png)

Crow's Foot notation. Every line is one foreign key constraint (32 in total, the same 32 that the Phase 6 DDL creates).

<div style="page-break-after: always"></div>

## 2. ERD-to-Relational Mapping

The standard nine mapping steps (Elmasri and Navathe) were applied in order. Steps that do not apply are listed with the reason.

### Step 1. Strong (regular) entities

Each strong entity becomes a relation with its simple attributes. The key attribute becomes the primary key (a SERIAL surrogate key in every case, because no natural attribute is guaranteed stable and unique; natural candidate keys are kept as UNIQUE constraints).

| Entity | Relation | Primary key | Natural candidate key kept as UNIQUE |
|---|---|---|---|
| ORGANIZATIONS | ORGANIZATIONS | Organization_ID | – |
| USERS | USERS | User_ID | – (names are not unique) |
| USER_ACCOUNTS | USER_ACCOUNTS | Account_ID | Email; User_ID (from Step 3) |
| ROLES | ROLES | Role_ID | Role_Name |
| PROJECTS | PROJECTS | Project_ID | (Organization_ID, Project_Key) |
| ISSUE_TYPE | ISSUE_TYPE | IssueType_ID | IssueType_Name |
| PRIORITY | PRIORITY | Priority_ID | Priority_Name |
| STATUS | STATUS | Status_ID | Status_Name |
| LABELS | LABELS | Label_ID | Label_Name |
| BOARDS | BOARDS | Board_ID | (Project_ID, Board_Name) |
| ISSUES | ISSUES | Issue_ID | – |
| SPRINTS | SPRINTS | Sprint_ID | (Project_ID, Sprint_Name) |
| COMMENTS | COMMENTS | Comment_ID | – |
| ATTACHMENTS | ATTACHMENTS | Attachment_ID | – |
| WORK_LOGS | WORK_LOGS | WorkLog_ID | – |
| AUDIT_HISTORY | AUDIT_HISTORY | Audit_ID | – |

Special attributes from Phase 3, Section 4:

- **Composite attribute** SPRINTS.Sprint_Period is replaced by its components Start_Date and End_Date (a relation stores only simple attributes).
- **Derived attributes** ISSUES.Total_Minutes_Logged and SPRINTS.Completion_Rate are **not stored**; they are computed from WORK_LOGS, SPRINT_ISSUES and AUDIT_HISTORY in Phase 7 queries and views.

### Step 2. Weak entity

BOARD_COLUMNS (owner BOARDS, identifying relationship HAS_COLUMNS, partial key Column_Name) becomes a relation whose primary key is the owner's key plus the partial key:

BOARD_COLUMNS(**Board_ID**, **Column_Name**, Status_ID, Position), FK Board_ID → BOARDS **ON DELETE CASCADE**, because a column cannot exist without its board.

### Step 3. Binary 1:1 relationship

HAS_ACCOUNT (USERS 1 : 1 USER_ACCOUNTS) uses the **foreign key approach**: the primary key of USERS is placed in USER_ACCOUNTS, the side with total participation, and declared UNIQUE and NOT NULL.

| Alternative | Decision |
|---|---|
| Foreign key in USER_ACCOUNTS (total side) | **Chosen.** No NULLs, UNIQUE(User_ID) enforces "at most one account" (BR-16). |
| Foreign key in USERS | Rejected: users without an account would need a NULL Account_ID. |
| Merge into one USERS relation | Rejected: credentials would sit beside data shown in reports (NFR-07), and users without an account would have NULL e-mail and hash. |

### Step 4. Binary 1:N relationships

For each non-identifying 1:N relationship the primary key of the "1" side is added to the "N" side as a foreign key. The FK is NOT NULL when the N side has total participation.

| # | Relationship | FK added to (N side) | Column(s) | NULL allowed |
|---|---|---|---|---|
| 1 | HAS_USERS | USERS | Organization_ID | No (total) |
| 2 | HAS_PROJECTS | PROJECTS | Organization_ID | No (total) |
| 4 | LEADS | PROJECTS | ProjectLead_ID | No (total) |
| 5 | MEMBER_OF | PROJECT_MEMBERS | User_ID | No (part of PK) |
| 6 | HAS_MEMBERS | PROJECT_MEMBERS | Project_ID | No (part of PK) |
| 7 | HAS_ROLE | PROJECT_MEMBERS | Role_ID | No (total) |
| 8 | CONTAINS | ISSUES | Project_ID | No (total) |
| 9 | REPORTED_BY | ISSUES | (Project_ID, Reporter_ID) | No (total) |
| 10 | ASSIGNED_TO | ISSUES | (Project_ID, Assignee_ID) | Yes (partial: unassigned issue) |
| 11 | HAS_TYPE | ISSUES | IssueType_ID | No |
| 12 | HAS_PRIORITY | ISSUES | Priority_ID | No |
| 13 | HAS_STATUS | ISSUES | Status_ID | No |
| 15 | HAS_BOARD | BOARDS | Project_ID | No |
| 17 | USES_STATUS | BOARD_COLUMNS | Status_ID | No |
| 18 | HAS_SPRINTS | SPRINTS | Project_ID | No |
| 22 | HAS_COMMENTS | COMMENTS | Issue_ID | No |
| 23 | WRITTEN_BY | COMMENTS | Author_ID | No |
| 24 | HAS_ATTACHMENTS | ATTACHMENTS | Issue_ID | No |
| 25 | HAS_WORK_LOGS | WORK_LOGS | Issue_ID | No |
| 26 | RECORDED_BY | WORK_LOGS | User_ID | No |
| 27 | HAS_AUDIT_HISTORY | AUDIT_HISTORY | Issue_ID | No |
| 28 | UPDATED_BY | AUDIT_HISTORY | Updater_ID | No |

(Relationship 3 is the 1:1 of Step 3; relationship 16 is the identifying relationship of Step 2.)

**Associative entity.** PROJECT_MEMBERS is the M:N "user is a member of project" turned into an entity in Phase 3. Relationships 5 and 6 give it the two foreign keys that together form its primary key (Project_ID, User_ID); relationship 7 adds Role_ID.

**Overlapping composite foreign keys (rows 9 and 10).** The "1" side of REPORTED_BY and ASSIGNED_TO is PROJECT_MEMBERS, whose key is (Project_ID, User_ID). The foreign keys therefore have two columns, and they **share** the column Project_ID with the CONTAINS foreign key. Because one Project_ID column must satisfy all three, the reporter and the assignee are guaranteed to be members of the issue's own project (BR-03) with no trigger. With MATCH SIMPLE (the PostgreSQL default), a NULL Assignee_ID switches the assignee check off, which is exactly the meaning of an unassigned issue.

### Step 5. Binary M:N relationships

Each M:N relationship becomes a new relation holding the primary keys of both sides (together the primary key) and any relationship attributes. For the two recursive relationships, the ERD role names become the column names.

| Relationship | Relation | Primary key | Extra attributes |
|---|---|---|---|
| ALLOWS_TRANSITION (STATUS–STATUS, from/to) | STATUS_TRANSITIONS | (From_Status_ID, To_Status_ID) | – |
| DEPENDS_ON (ISSUES–ISSUES, dependent/prerequisite) | ISSUE_LINKS | (Issue_ID, PreReq_Issue_ID) | – |
| TAGGED_WITH (ISSUES–LABELS) | ISSUE_LABELS | (Issue_ID, Label_ID) | – |
| IN_SPRINT (SPRINTS–ISSUES) | SPRINT_ISSUES | (Sprint_ID, Issue_ID) | Added_At; Project_ID (see Section 6) |

### Step 6. Multivalued attributes

None remain. The three multivalued properties found in Phase 3 (labels of an issue, attachments of an issue, allowed next statuses of a status) were already modelled as the entity LABELS with TAGGED_WITH, the entity ATTACHMENTS, and the recursive relationship ALLOWS_TRANSITION, so they were mapped in Steps 1, 4 and 5.

### Step 7. N-ary relationships

None. All 28 relationships are binary. IN_SPRINT might look ternary (sprint, issue, project), but the project is determined by either the sprint or the issue, so it is not an independent participant.

### Steps 8 and 9. Specialization / generalization and union types

None, as justified in Phase 4, Section 3 (issue types, user roles and final statuses are modelled with lookup relations and an attribute instead of subtypes).

### Result

18 relations from entities (16 strong, 1 weak, 1 associative) + 4 relations from M:N relationships = **22 relations**, with **32 foreign keys**: 22 from the 1:N relationships of Step 4 (two of them composite), 1 from the 1:1 relationship, 1 from the identifying relationship of the weak entity, and 8 from the four M:N relations (two of them composite, in SPRINT_ISSUES). Course minimums are met: 22 tables (≥ 10), one 1:1, many 1:N, four M:N, two self-referencing relationships, one weak entity.

## 3. Complete Relational Schema

Notation: **bold** = primary key, *italic* = foreign key, UQ = other candidate key (UNIQUE).

| # | Relation | Keys |
|---|---|---|
| 1 | ORGANIZATIONS(**Organization_ID**, Organization_Name) | |
| 2 | USERS(**User_ID**, *Organization_ID*, User_Name) | |
| 3 | USER_ACCOUNTS(**Account_ID**, *User_ID*, Email, Password_Hash, Created_At, Db_Role) | UQ(User_ID), UQ(Email), UQ(Db_Role) (Db_Role nullable, Phase 8) |
| 4 | ROLES(**Role_ID**, Role_Name) | UQ(Role_Name) |
| 5 | PROJECTS(**Project_ID**, *Organization_ID*, *ProjectLead_ID*, Project_Key, Project_Name) | UQ(Organization_ID, Project_Key) |
| 6 | PROJECT_MEMBERS(***Project_ID***, ***User_ID***, *Role_ID*) | |
| 7 | ISSUE_TYPE(**IssueType_ID**, IssueType_Name) | UQ(IssueType_Name) |
| 8 | PRIORITY(**Priority_ID**, Priority_Name) | UQ(Priority_Name) |
| 9 | STATUS(**Status_ID**, Status_Name, Is_Final, Is_Initial) | UQ(Status_Name); at most one row with Is_Initial = TRUE (partial unique index, Phase 8) |
| 10 | STATUS_TRANSITIONS(***From_Status_ID***, ***To_Status_ID***) | |
| 11 | LABELS(**Label_ID**, Label_Name) | UQ(Label_Name) |
| 12 | BOARDS(**Board_ID**, *Project_ID*, Board_Name, Swimlane_Type) | UQ(Project_ID, Board_Name) |
| 13 | BOARD_COLUMNS(***Board_ID***, **Column_Name**, *Status_ID*, Position) | UQ(Board_ID, Position) |
| 14 | ISSUES(**Issue_ID**, *Project_ID*, *Reporter_ID*, *Assignee_ID*, *IssueType_ID*, *Priority_ID*, *Status_ID*, Title, Description, Created_At) | UQ(Issue_ID, Project_ID) (FK target) |
| 15 | SPRINTS(**Sprint_ID**, *Project_ID*, Sprint_Name, Start_Date, End_Date, Sprint_State) | UQ(Project_ID, Sprint_Name), UQ(Sprint_ID, Project_ID) (FK target) |
| 16 | SPRINT_ISSUES(***Sprint_ID***, ***Issue_ID***, *Project_ID*, Added_At) | |
| 17 | ISSUE_LINKS(***Issue_ID***, ***PreReq_Issue_ID***) | |
| 18 | ISSUE_LABELS(***Issue_ID***, ***Label_ID***) | |
| 19 | COMMENTS(**Comment_ID**, *Issue_ID*, *Author_ID*, Description, Created_At) | |
| 20 | ATTACHMENTS(**Attachment_ID**, *Issue_ID*, Path, Uploaded_At) | |
| 21 | WORK_LOGS(**WorkLog_ID**, *Issue_ID*, *User_ID*, MinutesSpent, Work_Date, Note) | |
| 22 | AUDIT_HISTORY(**Audit_ID**, *Issue_ID*, *Updater_ID*, Field_Name, Old_Field_Value, New_Field_Value, Changed_At) | |

UQ(Issue_ID, Project_ID) and UQ(Sprint_ID, Project_ID) are superkeys, not new candidate keys; PostgreSQL requires a UNIQUE constraint on the exact columns a composite foreign key references.

### 3.1 Foreign keys and referential actions

**Policy.** Three rules decide every action:

1. **CASCADE** only for rows that are *parts* of their parent, have no meaning alone, and carry no history: memberships, boards, board columns, transitions, links, labels on issues, comments and attachments.
2. **RESTRICT** for references to lookup data and for anything that is history or effort. Phase 2, Section 5.1 says users, work logs and audit history are kept permanently and closed projects stay readable, so deleting their parents must fail rather than silently remove history.
3. **SET NULL is not used.** The only nullable FK is the assignee. Setting it to NULL automatically when a member leaves would change an issue without an acting user, and on PostgreSQL versions before 15 SET NULL on the composite FK would also set Project_ID to NULL. Instead, issues must be unassigned explicitly (an audited update) before the member is removed.

**ON UPDATE.** All keys are SERIAL surrogates that never change, so every FK uses the default ON UPDATE NO ACTION. This also stops ISSUES.Project_ID or SPRINTS.Project_ID from being changed while SPRINT_ISSUES rows refer to them (important for Section 6).

| # | Constraint (Phase 6 name) | Foreign key → referenced key | ON DELETE | Why |
|---|---|---|---|---|
| 1 | fk_users_organization | USERS(Organization_ID) → ORGANIZATIONS | RESTRICT | Users are kept for life of the organization; an organization with users cannot vanish. |
| 2 | fk_user_accounts_user | USER_ACCOUNTS(User_ID) → USERS | CASCADE | The account is part of the user. A user can only be deleted when nothing else refers to them (all other user FKs are RESTRICT), and then the login goes too. |
| 3 | fk_projects_organization | PROJECTS(Organization_ID) → ORGANIZATIONS | RESTRICT | Projects stay readable after they end. |
| 4 | fk_projects_lead | PROJECTS(ProjectLead_ID) → USERS | RESTRICT | A project must always have a lead; change the lead first. |
| 5 | fk_project_members_project | PROJECT_MEMBERS(Project_ID) → PROJECTS | CASCADE | A membership is part of its project. In practice blocked by #9 and #10 once issues exist. |
| 6 | fk_project_members_user | PROJECT_MEMBERS(User_ID) → USERS | RESTRICT | Users who leave are kept; memberships are removed explicitly. |
| 7 | fk_project_members_role | PROJECT_MEMBERS(Role_ID) → ROLES | RESTRICT | Lookup data in use cannot be deleted. |
| 8 | fk_issues_project | ISSUES(Project_ID) → PROJECTS | RESTRICT | Issues and their history outlive project changes. |
| 9 | fk_issues_reporter_member | ISSUES(Project_ID, Reporter_ID) → PROJECT_MEMBERS | RESTRICT | BR-03. A reporter's membership cannot be removed while they are the reporter. |
| 10 | fk_issues_assignee_member | ISSUES(Project_ID, Assignee_ID) → PROJECT_MEMBERS | RESTRICT | BR-03. Unassign first, so the change is audited with an acting user (see policy rule 3). |
| 11 | fk_issues_type | ISSUES(IssueType_ID) → ISSUE_TYPE | RESTRICT | Lookup. |
| 12 | fk_issues_priority | ISSUES(Priority_ID) → PRIORITY | RESTRICT | Lookup. |
| 13 | fk_issues_status | ISSUES(Status_ID) → STATUS | RESTRICT | A status in use cannot be deleted. |
| 14 | fk_status_transitions_from | STATUS_TRANSITIONS(From_Status_ID) → STATUS | CASCADE | A transition is meaningless without its status; deleting an unused status removes its moves. |
| 15 | fk_status_transitions_to | STATUS_TRANSITIONS(To_Status_ID) → STATUS | CASCADE | Same as #14. |
| 16 | fk_boards_project | BOARDS(Project_ID) → PROJECTS | CASCADE | A board is only a view of the project. |
| 17 | fk_board_columns_board | BOARD_COLUMNS(Board_ID) → BOARDS | CASCADE | Weak entity: identity depends on the owner. |
| 18 | fk_board_columns_status | BOARD_COLUMNS(Status_ID) → STATUS | RESTRICT | A status shown on a board cannot be deleted. |
| 19 | fk_sprints_project | SPRINTS(Project_ID) → PROJECTS | CASCADE | Sprints are part of the project; blocked by #20 once a sprint has issues. |
| 20 | fk_sprint_issues_sprint | SPRINT_ISSUES(Sprint_ID, Project_ID) → SPRINTS(Sprint_ID, Project_ID) | RESTRICT | BR-13. Sprint figures must not change silently (BR-14 / BR-15). |
| 21 | fk_sprint_issues_issue | SPRINT_ISSUES(Issue_ID, Project_ID) → ISSUES(Issue_ID, Project_ID) | RESTRICT | BR-13. Same reason as #20. |
| 22 | fk_issue_links_issue | ISSUE_LINKS(Issue_ID) → ISSUES | CASCADE | A dependency has no meaning without both issues. |
| 23 | fk_issue_links_prereq | ISSUE_LINKS(PreReq_Issue_ID) → ISSUES | CASCADE | Same as #22. |
| 24 | fk_issue_labels_issue | ISSUE_LABELS(Issue_ID) → ISSUES | CASCADE | A tag belongs to the issue. |
| 25 | fk_issue_labels_label | ISSUE_LABELS(Label_ID) → LABELS | CASCADE | Deleting a label untags all issues. |
| 26 | fk_comments_issue | COMMENTS(Issue_ID) → ISSUES | CASCADE | A comment belongs to its issue. |
| 27 | fk_comments_author | COMMENTS(Author_ID) → USERS | RESTRICT | Authors are kept (users are never removed while referenced). |
| 28 | fk_attachments_issue | ATTACHMENTS(Issue_ID) → ISSUES | CASCADE | An attachment belongs to its issue. |
| 29 | fk_work_logs_issue | WORK_LOGS(Issue_ID) → ISSUES | RESTRICT | Work logs are kept permanently (Phase 2, 5.1). |
| 30 | fk_work_logs_user | WORK_LOGS(User_ID) → USERS | RESTRICT | Effort history must keep its author. |
| 31 | fk_audit_history_issue | AUDIT_HISTORY(Issue_ID) → ISSUES | RESTRICT | BR-05: history can never be deleted, not even by deleting the issue. |
| 32 | fk_audit_history_updater | AUDIT_HISTORY(Updater_ID) → USERS | RESTRICT | BR-05: who made a change must stay known. |

**Combined effect.** Because #29 and #31 are RESTRICT, an issue can only be deleted while it has no work logs and no history, that is, when it was created by mistake. Then its comments, attachments, labels and links are removed with it (CASCADE) and nothing of value is lost. A project, a user or an organization with real activity can never be deleted.

## 4. Functional Dependencies of Every Relation

For each relation: the candidate keys and the non-trivial functional dependencies (a minimal cover). In every relation, every determinant is a candidate key or a superkey, so every relation is in **BCNF** except SPRINT_ISSUES (Section 6). Dependencies that do **not** hold are listed where a reader might assume them.

| # | Relation | Candidate keys | Functional dependencies | NF |
|---|---|---|---|---|
| 1 | ORGANIZATIONS | {Organization_ID} | Organization_ID → Organization_Name | BCNF |
| 2 | USERS | {User_ID} | User_ID → Organization_ID, User_Name. (User_Name ↛ User_ID: two people may share a name.) | BCNF |
| 3 | USER_ACCOUNTS | {Account_ID}, {User_ID}, {Email} | Account_ID → User_ID, Email, Password_Hash, Created_At, Db_Role; User_ID → Account_ID; Email → Account_ID. Db_Role is unique but nullable, so it is not a candidate key; where it is not NULL it identifies the account. | BCNF |
| 4 | ROLES | {Role_ID}, {Role_Name} | Role_ID → Role_Name; Role_Name → Role_ID | BCNF |
| 5 | PROJECTS | {Project_ID}, {Organization_ID, Project_Key} | Project_ID → Organization_ID, ProjectLead_ID, Project_Key, Project_Name; Organization_ID, Project_Key → Project_ID. (Project_Key ↛ Project_ID: the same key is used in different organizations.) | BCNF |
| 6 | PROJECT_MEMBERS | {Project_ID, User_ID} | Project_ID, User_ID → Role_ID. (User_ID ↛ Role_ID: a user's role differs per project.) | BCNF |
| 7 | ISSUE_TYPE | {IssueType_ID}, {IssueType_Name} | IssueType_ID ↔ IssueType_Name | BCNF |
| 8 | PRIORITY | {Priority_ID}, {Priority_Name} | Priority_ID ↔ Priority_Name | BCNF |
| 9 | STATUS | {Status_ID}, {Status_Name} | Status_ID → Status_Name, Is_Final, Is_Initial; Status_Name → Status_ID. (Is_Initial ↛ Status_ID: many rows are FALSE; only the one TRUE row is unique.) | BCNF |
| 10 | STATUS_TRANSITIONS | {From_Status_ID, To_Status_ID} | none besides trivial (all-key relation) | BCNF |
| 11 | LABELS | {Label_ID}, {Label_Name} | Label_ID ↔ Label_Name | BCNF |
| 12 | BOARDS | {Board_ID}, {Project_ID, Board_Name} | Board_ID → Project_ID, Board_Name, Swimlane_Type; Project_ID, Board_Name → Board_ID | BCNF |
| 13 | BOARD_COLUMNS | {Board_ID, Column_Name}, {Board_ID, Position} | Board_ID, Column_Name → Status_ID, Position; Board_ID, Position → Column_Name | BCNF |
| 14 | ISSUES | {Issue_ID} | Issue_ID → Project_ID, Reporter_ID, Assignee_ID, IssueType_ID, Priority_ID, Status_ID, Title, Description, Created_At. (Reporter_ID ↛ Project_ID: a user reports in several projects; Title ↛ Issue_ID.) | BCNF |
| 15 | SPRINTS | {Sprint_ID}, {Project_ID, Sprint_Name} | Sprint_ID → Project_ID, Sprint_Name, Start_Date, End_Date, Sprint_State; Project_ID, Sprint_Name → Sprint_ID. Because sprints of a project cannot overlap (BR-11), {Project_ID, Start_Date} and {Project_ID, End_Date} are also candidate keys. | BCNF |
| 16 | SPRINT_ISSUES | {Sprint_ID, Issue_ID} | Sprint_ID, Issue_ID → Added_At; **Sprint_ID → Project_ID**; **Issue_ID → Project_ID** | 1NF (intentional, Section 6) |
| 17 | ISSUE_LINKS | {Issue_ID, PreReq_Issue_ID} | none besides trivial | BCNF |
| 18 | ISSUE_LABELS | {Issue_ID, Label_ID} | none besides trivial | BCNF |
| 19 | COMMENTS | {Comment_ID} | Comment_ID → Issue_ID, Author_ID, Description, Created_At | BCNF |
| 20 | ATTACHMENTS | {Attachment_ID} | Attachment_ID → Issue_ID, Path, Uploaded_At | BCNF |
| 21 | WORK_LOGS | {WorkLog_ID} | WorkLog_ID → Issue_ID, User_ID, MinutesSpent, Work_Date, Note. (Issue_ID, User_ID, Work_Date ↛ MinutesSpent: a member may log twice on one day.) | BCNF |
| 22 | AUDIT_HISTORY | {Audit_ID} | Audit_ID → Issue_ID, Updater_ID, Field_Name, Old_Field_Value, New_Field_Value, Changed_At. (Issue_ID, Field_Name, Changed_At is not a key: one statement can change a field and be followed by another in the same second.) | BCNF |

**Note on BOARD_COLUMNS.** It has two overlapping candidate keys, which is the situation in which 3NF and BCNF can differ. Here both determinants ({Board_ID, Column_Name} and {Board_ID, Position}) are candidate keys, so the relation is in BCNF. Status_ID does not determine a column: a team may show one status in two columns of different boards, or even of one board.

## 5. Normalization Proofs

The data model was checked by normalizing three spreadsheets that teams really keep today (Phase 2, Section 3). Each starts unnormalized (UNF) and is taken step by step to BCNF. The people, projects and sprints in the examples are those of the Phase 6 data set. The three Proof A rows are real issues of project WEB (Issue_ID 36, 41 and 107, which are issues 6, 7 and 14 of the project), produced by a query on the loaded database and shown as a team would keep them in a spreadsheet: one carried-over bug, one finished story and one unplanned, unassigned task.

### 5.1 Proof A: the team's issue tracking sheet

**UNF.** One row per issue, as kept in a shared spreadsheet. Labels, sprints and work logs are repeating groups inside one cell.

| Org | Key | Project_Name | Lead | No | Title | Type | Priority | Status | Final? | Reporter | Rep_Role | Assignee | Asg_Role | Labels | Sprints | Work log |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| SE Lab | WEB | Campus Lost and Found Portal | Ayesha Siddiqui | 6 | Document API for item detail page | Task | High | To Do | No | Hira Naveed | Developer |  |  | backend, documentation |  |  |
| SE Lab | WEB | Campus Lost and Found Portal | Ayesha Siddiqui | 7 | Implement item report form | Story | Medium | Done | Yes | Hira Naveed | Developer | Omer Farooq Butt | Developer | database, frontend | Sprint 2 (19-10..01-11, CLOSED); Sprint 3 (02-11..15-11, CLOSED) | Omer 60 min 02-11; Omer 240 min 02-11; Hira 15 min 03-11; Omer 30 min 04-11; Hamza 15 min 05-11; Zainab 30 min 09-11 |
| SE Lab | WEB | Campus Lost and Found Portal | Ayesha Siddiqui | 14 | Item detail page ignores the selected date range | Bug | Critical | Testing | No | Zainab Raza | QA Tester | Hira Naveed | Developer | testing | Sprint 2 (19-10..01-11, CLOSED); Sprint 3 (02-11..15-11, CLOSED); Sprint 4 (16-11..29-11, CLOSED); Sprint 5 (30-11..13-12, OPEN) | Hira 30 min 01-11; Hamza 30 min 01-11; Zainab 15 min 01-11; Zainab 60 min 02-11; Zainab 15 min 02-11; Zainab 90 min 26-11; Zainab 30 min 29-11 |

Anomalies: the project name and lead are repeated on every issue (update anomaly); a sprint cannot be recorded before an issue is put in it (insertion anomaly); deleting the only issue of a sprint loses the sprint's dates (deletion anomaly); "Final?" can disagree for two rows with the same status.

Assumption for the sheet: within one organization a person is identified by name (this assumption is removed in the last step).

**1NF.** Make every value atomic: each repeating group moves to its own relation, carrying the key of the issue, (Org, Key, No).

- ISSUE_1NF(**Org, Key, No**, Project_Name, Lead, Title, Type, Priority, Status, Is_Final, Reporter, Reporter_Role, Assignee, Assignee_Role)
- ISSUE_LABEL_1NF(**Org, Key, No, Label**)
- ISSUE_SPRINT_1NF(**Org, Key, No, Sprint_Name**, Start_Date, End_Date, Sprint_State)
- WORKLOG_1NF(**Org, Key, No, Log_No**, Worker, Work_Date, Minutes) (Log_No is needed because one person can log twice on one day)

Functional dependencies:

| FD | Dependency | Type in the 1NF relation |
|---|---|---|
| A1 | Org, Key, No → Title, Type, Priority, Status, Reporter, Assignee | full (on the key) |
| A2 | Org, Key → Project_Name, Lead | **partial** (on part of the key of ISSUE_1NF) |
| A3 | Status → Is_Final | **transitive** (Status is not a key) |
| A4 | Org, Key, Reporter → Reporter_Role and Org, Key, Assignee → Assignee_Role (a role is per member per project) | **transitive** |
| A5 | Org, Key, Sprint_Name → Start_Date, End_Date, Sprint_State | **partial** (on part of the key of ISSUE_SPRINT_1NF) |
| A6 | Org, Key, No, Log_No → Worker, Work_Date, Minutes | full |

**2NF.** Remove partial dependencies A2 and A5 by moving them to their own relations.

- PROJECT_2NF(**Org, Key**, Project_Name, Lead)
- SPRINT_2NF(**Org, Key, Sprint_Name**, Start_Date, End_Date, Sprint_State)
- SPRINT_ISSUE_2NF(**Org, Key, No, Sprint_Name**)
- ISSUE_2NF(**Org, Key, No**, Title, Type, Priority, Status, Is_Final, Reporter, Reporter_Role, Assignee, Assignee_Role)
- ISSUE_LABEL_1NF and WORKLOG_1NF are already in 2NF (no partial dependency).

**3NF.** Remove transitive dependencies A3 and A4 from ISSUE_2NF.

- STATUS_3NF(**Status**, Is_Final)
- MEMBER_3NF(**Org, Key, Member**, Role); in ISSUE the reporter and assignee now refer to (Org, Key, Member)
- ISSUE_3NF(**Org, Key, No**, Title, Type, Priority, Status, Reporter, Assignee)

Type and Priority have no dependent attributes, so 3NF does not require separate relations for them. Lookup relations ISSUE_TYPE and PRIORITY are still created for **domain integrity** (only listed values are accepted, and a name can be changed in one place); this is a design choice, not a normalization step.

**BCNF.** Every determinant in PROJECT_2NF, SPRINT_2NF, SPRINT_ISSUE_2NF, STATUS_3NF, MEMBER_3NF, ISSUE_3NF, ISSUE_LABEL_1NF and WORKLOG_1NF is a candidate key. In SPRINT_2NF, (Org, Key, Start_Date) also determines the sprint (no overlaps), but it is a candidate key too. All relations are in BCNF.

**Final step: identifiers.** Names are not reliable identifiers, so surrogate keys replace them: Organization_ID, Project_ID, User_ID, Issue_ID, Sprint_ID, Status_ID, Label_ID, WorkLog_ID. The per-project issue number ("WEB-2") is a derived display value (row number within the project) and is not stored. The result is exactly ORGANIZATIONS, PROJECTS, USERS, PROJECT_MEMBERS, ROLES, ISSUES, STATUS, ISSUE_TYPE, PRIORITY, SPRINTS, SPRINT_ISSUES, ISSUE_LABELS, LABELS and WORK_LOGS of Section 3.

Note how SPRINT_ISSUE_2NF(Org, Key, No, Sprint_Name) is in BCNF *with natural keys*: the project is part of both identifiers. Only after surrogate keys are introduced do Sprint_ID and Issue_ID each determine Project_ID, which is why keeping Project_ID in SPRINT_ISSUES becomes the documented exception of Section 6.

### 5.2 Proof B: the organization's member roster

**UNF.** The administrator's roster for one organization (one sheet per organization), one row per person, with the projects the person works in as a repeating group.

| Email | User_Name | Password_Hash | Account_Created | Projects (Key, Project_Name, Role) |
|---|---|---|---|---|
| ayesha.siddiqui@selab.pucit.example | Ayesha Siddiqui | $2b$12$… | 2026-09-04 | WEB, Campus Lost and Found Portal, Manager |
| bilal.ahmed@selab.pucit.example | Bilal Ahmed | $2b$12$… | 2026-09-05 | WEB, Campus Lost and Found Portal, Developer; MOB, Canteen Pre-Order Mobile App, Developer |
| zainab.raza@selab.pucit.example | Zainab Raza | $2b$12$… | 2026-09-08 | WEB, Campus Lost and Found Portal, QA Tester; LAB, Lab Equipment Booking System, QA Tester |

**1NF.** One row per person per project:

ROSTER_1NF(**Email, Project_Key**, User_Name, Password_Hash, Account_Created, Project_Name, Role)

| FD | Dependency | Type |
|---|---|---|
| B1 | Email → User_Name, Password_Hash, Account_Created | **partial** |
| B2 | Project_Key → Project_Name (within one organization's sheet) | **partial** |
| B3 | Email, Project_Key → Role | full |

Anomalies: a person who is not yet in a project cannot be stored (Project_Key is part of the key); a project without members cannot be stored; changing a password hash means updating one row per project.

**2NF.** Remove B1 and B2:

- ACCOUNT_2NF(**Email**, User_Name, Password_Hash, Account_Created)
- PROJECT_2NF(**Project_Key**, Project_Name)
- MEMBERSHIP_2NF(**Email, Project_Key**, Role)

**3NF and BCNF.** No relation has a non-key determinant: each FD's left side is the whole key. The three relations are in BCNF. Role names are moved to ROLES for domain integrity, as in Proof A.

**Final step: removing the sheet's assumptions.**

1. *"One sheet per organization."* With several organizations, Project_Key alone no longer determines a project (both SE Lab and Database Systems have a project WEB). The key of PROJECTS becomes (Organization_ID, Project_Key), kept as UNIQUE beside the surrogate Project_ID (BR-06), and USERS receives Organization_ID.
2. *"Every person has an e-mail."* A person must be storable before receiving a login (Phase 2, 5.1: history refers to users, accounts are optional). So the person (USERS: User_ID, Organization_ID, User_Name) is separated from the credentials (USER_ACCOUNTS: Account_ID, User_ID, Email, Password_Hash, Created_At). This is the 1:1 relationship HAS_ACCOUNT. It is justified by optional participation and security (NFR-07), not by an FD.
3. MEMBERSHIP becomes PROJECT_MEMBERS(Project_ID, User_ID, Role_ID).

### 5.3 Proof C: the board set-up sheet

**UNF.** The lead describes each board with its columns in one cell.

| Project_Key | Board_Name | Swimlanes | Columns (position. column name → status, final?) |
|---|---|---|---|
| WEB | WEB Sprint Board | ASSIGNEE | 1. To Do → To Do; 2. In Progress → In Progress; 3. On Hold → On Hold; 4. Code Review → In Review; 5. Testing → Testing; 6. Done → Done (final) |
| WEB | WEB QA Board | PRIORITY | 1. Ready for QA → In Review; 2. In Testing → Testing; 3. Verified → Done (final) |

**1NF.** BOARD_1NF(**Project_Key, Board_Name, Column_Name**, Swimlanes, Position, Status_Name, Is_Final). Candidate keys: {Project_Key, Board_Name, Column_Name} and {Project_Key, Board_Name, Position}.

| FD | Dependency | Type |
|---|---|---|
| C1 | Project_Key, Board_Name → Swimlanes | **partial** |
| C2 | Project_Key, Board_Name, Column_Name → Position, Status_Name | full |
| C3 | Project_Key, Board_Name, Position → Column_Name | full (second candidate key) |
| C4 | Status_Name → Is_Final | **transitive** |

**2NF.** BOARD_2NF(**Project_Key, Board_Name**, Swimlanes) and COLUMN_2NF(**Project_Key, Board_Name, Column_Name**, Position, Status_Name, Is_Final).

**3NF.** STATUS_3NF(**Status_Name**, Is_Final) and COLUMN_3NF(**Project_Key, Board_Name, Column_Name**, Position, Status_Name).

**BCNF.** COLUMN_3NF has two overlapping candidate keys; both determinants (C2 and C3) are candidate keys, so it is in BCNF.

**Final step.** A surrogate Board_ID replaces (Project_ID, Board_Name), which stays UNIQUE. COLUMN becomes the weak entity BOARD_COLUMNS(**Board_ID, Column_Name**, Status_ID, Position) with UNIQUE(Board_ID, Position): exactly BR-08.

## 6. Intentional Denormalization

### 6.1 SPRINT_ISSUES.Project_ID (2NF exception)

SPRINT_ISSUES(**Sprint_ID, Issue_ID**, Project_ID, Added_At) has the dependencies Sprint_ID → Project_ID and Issue_ID → Project_ID. Project_ID depends on *part* of the key, so the relation is only in 1NF. A normalized design would drop the column.

**Why it is kept.** BR-13 says an issue can only be put into a sprint of its own project. With Project_ID present, two composite foreign keys enforce this declaratively:

- (Sprint_ID, Project_ID) → SPRINTS(Sprint_ID, Project_ID)
- (Issue_ID, Project_ID) → ISSUES(Issue_ID, Project_ID)

Both must match with the *same* Project_ID value, so an issue of project A can never be linked to a sprint of project B. Without the column, BR-13 would need a trigger that reads two other tables on every insert, which can be bypassed if the trigger is disabled and is slower than an index lookup.

**Why the usual anomalies cannot occur.**

| Anomaly of a 2NF violation | Why it cannot happen here |
|---|---|
| Update: Project_ID changed in one row only | Each row's Project_ID must equal the sprint's and the issue's project, or a foreign key fails. |
| Update: project of a sprint or issue changed | ON UPDATE NO ACTION on both composite FKs rejects the change while SPRINT_ISSUES rows exist. |
| Insertion / deletion | Project_ID is not information of its own; it adds nothing that could be lost or that needs a row to exist. |

Cost: 4 bytes per row and two extra UNIQUE indexes (Issue_ID, Project_ID) and (Sprint_ID, Project_ID), which also serve the composite FKs.

### 6.2 Current value in ISSUES and in AUDIT_HISTORY (accepted redundancy)

The newest AUDIT_HISTORY entry of a field (for example Status_ID) holds the same value as the current ISSUES column. This is **not** a functional-dependency violation inside a relation, but it is redundancy across relations. It is accepted because:

- the history must be an immutable record (BR-05), so it cannot be the place where the current value is edited;
- reading the current value from the latest history row for every issue would make every report much slower (NFR-01, NFR-02).

Consistency is guaranteed by the Phase 8 AFTER UPDATE trigger, which writes the history from the same update. The Phase 6 verification script checks it for the sample data (checks C2 and C3 return 0).

### 6.3 Values deliberately not stored

Total minutes per issue, sprint completion rate, the issue display key (WEB-12) and "is blocked" are all derivable. Storing them would create update anomalies (every work log or status change would require recomputation), so they are computed in Phase 7 views.

## 7. Review of Phases 1 to 4: Errors and Inconsistencies Found

The group re-checked Phases 1 to 4 against the course document and against each other before building the schema. Findings and actions:

| # | Phase | Finding | Action |
|---|---|---|---|
| 1 | 2 | In TrackLane_Phase2_v1.pdf the use case diagram does not appear (page 4 shows a broken-image icon), although the PNG exists in the folder. | Fixed in TrackLane_Phase2_v2.pdf (diagram embedded). |
| 2 | 4 | TrackLane_Phase4_v1.md names the files TrackLane_Phase4_ERD_v1.drawio / .png, but the files in the folder are "TrackLane Phase 4 ERD Diagram.drawio / .png". | Files renamed to the documented names (this also follows the course naming rule). TrackLane_Phase4_v2.pdf re-exported. |
| 3 | 1–4 | Each phase folder still holds an older version with spaces in its name (for example "TrackLane Phase 2 SRS.md"). The older SRS describes a mandatory application layer that contradicts the v1 documents. | Older versions stay in the repository as _v1 files next to their _v2 replacements; the highest _vN of each document is the one submitted. |
| 4 | 2 | The v1 SRS dropped section 3.1 (interview). The course "strongly encourages" an interview with a real person; the older version only had a placeholder. | Open action: interview a team lead and add the findings to the SRS before the final report. |
| 5 | 2, 4 | FR-09 ("team-defined statuses") and Phase 4 decision 2 ("each team defines its own workflow") do not match the model: STATUS and STATUS_TRANSITIONS have no project or organization column, so all projects share one workflow. | Wording corrected in TrackLane_Phase2_v2 (FR-09, stakeholders, data sources, assumptions) and TrackLane_Phase4_v2 (decision 2): the workflow is defined once by the administrator and shared by all projects; it is stored as data, so it changes without schema changes. A per-project workflow is listed as future work. |
| 6 | 3 | "Tracked issue field" (BR-04) was never defined. | Defined: Title, Description, IssueType_ID, Priority_ID, Status_ID, Assignee_ID, plus sprint membership recorded as Sprint_ID. Values are stored as text (IDs for foreign keys). Enforced by a CHECK in Phase 6. |
| 7 | 3 | Nothing stops a project lead or member from belonging to a different organization than the project, or requires the lead to be a member of the project. | Proposed BR-17 (members and lead belong to the project's organization) and BR-18 (the lead is a Manager member of the project), to be enforced by Phase 8 triggers and added to the SRS then. The sample data already satisfies both (checks C9, C10). |
| 8 | 3 | Work logs, comments and audit entries reference USERS, so in principle a non-member could log work on an issue, although Phase 2 says members log work "in own projects". | Kept as designed (a member who later leaves must keep their old logs). Membership at the time of the change will be checked by a Phase 8 trigger; sample data checked by C8. |
| 9 | 3 | BOARDS had no uniqueness rule: two boards of a project could have the same name. | UNIQUE (Project_ID, Board_Name) added (Proof C). |
| 10 | 3 | Phase 3 lists only the constraints of the business rules. Several obvious validity rules were missing. | Added in Phase 6: names not blank, e-mail lower case and format, password hash length ≥ 50, project key format, swimlane values, minutes ≤ 1440 per log, audit field list and "old ≠ new". |
| 11 | 2 | The use case diagram does not connect the Supervisor to UC-09 View issue history, but scenario S16 says a supervisor reads the history. | Open action: add the association in the draw.io source and re-export. |
| 12 | repo | .gitignore excludes TrackLane_schema.sql, so a script with that name would never be committed, while the course requires all scripts in the repository. | Line removed from .gitignore; scripts are named TrackLane_Phase6_*_v1.sql. |

Checked and consistent: the 18 entities and 28 relationships of Phase 3 match the ERD; all cardinalities and participations in the ERD match Phase 3; the Phase 5 schema diagram's 32 lines match the 32 foreign keys of the DDL; all BR-01 to BR-16 trace to a constraint (Phase 6) or a Phase 8 trigger.

## 8. Change Log (Phase 5)

| Change | Reason |
|---|---|
| UNIQUE (Project_ID, Board_Name) on BOARDS | Proof C; board names identify boards for users |
| Tracked fields defined; AUDIT_HISTORY.Field_Name restricted to them | BR-04 needed a precise definition |
| Validity CHECKs added (see Section 7, #10) | Data quality rules of Phase 2, 5.3 enforced in the database |
| FR-09 and Phase 4 decision 2 reworded (shared workflow) | Match the model (Section 7, #5) |
| Proposed BR-17, BR-18 | Organization and lead consistency (Section 7, #7) |
| Referential actions chosen for all 32 foreign keys | Phase 5 requirement; retention rules of Phase 2, 5.1 |
| v2: Proof A rows replaced by real issues of the data set | The v1 rows did not exist in the Phase 6 data (Section 9, #1) |
| v2: BR-19 proposed (no final status while a prerequisite is not final) | Section 9, #5 |
| v2: Section 7 #3 reworded | There is no Archive folder; versions sit side by side |
| v3: STATUS.Is_Initial and USER_ACCOUNTS.Db_Role added (Section 10) | Phase 8 |

## 9. Second Review (v2): Phases 5 and 6 checked against the running database

The Phase 6 scripts were run on PostgreSQL and the claims of Phases 5 and 6 were tested with queries. Findings:

| # | Finding | Action |
|---|---|---|
| 1 | The three Proof A rows claimed to come from the Phase 6 data did not match it (other reporter, assignee, priority and sprints; one title does not exist) | Rows replaced by real issues (Section 5.1) |
| 2 | Phase 6 documents named one author and phase lead | Corrected in Phase 6 v2 |
| 3 | Phase 6 said every rule was tested and rejected; R6, To Do → Done by UPDATE and inserting an issue as Done are accepted until Phase 8 | Phase 6 v2, Section 3.2a lists them as open |
| 4 | Three comments were written by Supervisors, who are read-only | Sample data fixed, check C12 |
| 5 | Three Done issues depended on unfinished issues, against the definition of a dependency | Links re-pointed, check C13, BR-19 proposed (enforced by a Phase 8 trigger) |
| 6 | Verify v1 skipped issues without history (C2), never tested removals (C7) and labelled C6 as BR-14 | Verify v2 |
| 7 | BR-17 and BR-18 (Section 7 #7) were never added to the SRS; Phase 3 still allowed duplicate board names | SRS v3 (BR-17 to BR-19, R18 to R20) and Phase 3 v2 |
| 8 | No initial status exists, so a Phase 8 trigger on UPDATE alone can be bypassed with INSERT | Decision for Phase 8: trigger on INSERT or an initial-status flag on STATUS |

## 10. Third Review (v3): changes from Phase 8

| # | Change | Reason |
|---|---|---|
| 1 | STATUS gets Is_Initial (BOOLEAN NOT NULL DEFAULT FALSE, at most one TRUE row, never also final) | Closes finding 8 of Section 9: a new issue must start in the initial status, also when it is inserted directly (Phase 8 decision D1, trigger T1) |
| 2 | USER_ACCOUNTS gets Db_Role (VARCHAR(63), nullable, UNIQUE) | Links a database login to a user, so a person cannot act as somebody else (Phase 8 decision D7, BR-21) |
| 3 | Schema diagram v2 (TrackLane_Phase5_v2.drawio / .png) shows both columns; relational schema and FD table updated (rows 3 and 9) | ERD, schema and DDL must match |

Both relations stay in BCNF: each new attribute depends only on the key of its relation. The tables, keys and foreign keys of Sections 2 and 3 are otherwise unchanged (22 relations, 32 foreign keys).
