# TrackLane: Project Workflow

TrackLane is a **PostgreSQL database project** for Agile issue tracking. It is mainly a database engineering project, not a complete frontend application. The database stores work, enforces workflow rules, and produces reports.

The project is organized into seven design and implementation phases:

- [Phase 1 Proposal](./Phase%201/TrackLane_Phase1_v3.md)
- [Phase 2 Requirements](./Phase%202/TrackLane_Phase2_v4.md)
- [Phase 3 Entity Description](./Phase%203/TrackLane_Phase3_v3.md)
- [Phase 4 ERD](./Phase%204/TrackLane_Phase4_v3.md)
- [Phase 5 Relational Mapping](./Phase%205/TrackLane_Phase5_v3.md)
- [Phase 6 Physical Database](./Phase%206/TrackLane_Phase6_v3.md)
- [Phase 7 Queries and Views](./Phase%207/TrackLane_Phase7_v2.md)

## 1. Project setup

An organization creates projects and adds users:

```text
Organization
  └── Users
       └── Optional login account
```

Example:

- Organization: Codebridge Studio
- User: Hamza
- Project: Campus Lost and Found Portal
- Project key: WEB
- Project role: Developer

A user belongs to one organization but can participate in several projects.

TrackLane separates:

- `USERS`: personal information
- `USER_ACCOUNTS`: e-mail and password hash
- `PROJECT_MEMBERS`: the user's project and role

This separation allows some users to exist without login accounts.

## 2. Project creation

The administrator or project manager creates a project with:

- Organization
- Project name
- Project key
- Project lead

The project key must be unique inside that organization.

Example:

```text
Organization: Codebridge Studio
Project: Campus Lost and Found Portal
Project key: WEB
Project lead: Ayesha
```

The lead must be:

- A member of the organization
- A member of the project
- Assigned the Manager role

## 3. Adding team members

The manager adds members to `PROJECT_MEMBERS`.

Each membership contains:

- Project
- User
- One project role

Example:

| Project | User | Role |
|---|---|---|
| WEB | Hamza | Developer |
| WEB | Dawood | QA Tester |
| WEB | Ayesha | Manager |

A user cannot have two roles in the same project.

## 4. Workflow configuration

TrackLane uses a shared workflow:

```text
To Do
  └── In Progress
       ├── On Hold
       ├── In Review
       │    └── Testing
       │         └── Done
       └── Testing
            └── Done
```

`STATUS` stores the available statuses.

`STATUS_TRANSITIONS` stores which moves are legal.

Example allowed transitions:

```text
To Do -> In Progress
In Progress -> In Review
In Review -> Testing
Testing -> Done
On Hold -> In Progress
```

An invalid move such as:

```text
To Do -> Done
```

must be rejected.

The workflow belongs to the database configuration and is not hard-coded into an application.

## 5. Board creation

A project may have one or more boards.

A board consists of columns:

| Position | Column | Status |
|---:|---|---|
| 1 | Backlog | To Do |
| 2 | Active | In Progress |
| 3 | Review | In Review |
| 4 | Testing | Testing |
| 5 | Completed | Done |

`BOARDS` stores the board.

`BOARD_COLUMNS` stores the columns and links each column to a status.

The board is an interface representation. The actual issue status is stored in `ISSUES.Status_ID`.

## 6. Creating an issue

A project member reports an issue:

```text
Reporter = Hamza
Title = Login fails after password reset
Type = Bug
Priority = High
Status = To Do
Project = WEB
Assignee = Dawood
```

The issue is stored in `ISSUES`.

The database validates:

- The issue belongs to an existing project.
- The reporter belongs to that project.
- The assignee, when present, belongs to that project.
- The issue type exists.
- The priority exists.
- The starting status is the initial status.
- The title is not empty.

An issue can be left unassigned.

## 7. Assigning work

The manager or a permitted project member can:

- Assign an issue
- Reassign an issue
- Remove the assignee and make the issue unassigned

The assignee must be a project member because the foreign key uses:

```sql
(Project_ID, Assignee_ID) -> PROJECT_MEMBERS(Project_ID, User_ID)
```

This composite foreign key makes membership validation automatic.

## 8. Moving an issue through the workflow

When a member changes an issue status:

1. The database reads the issue's current status.
2. It checks whether `STATUS_TRANSITIONS` allows the move.
3. It updates `ISSUES.Status_ID`.
4. A trigger creates an audit-history row.
5. The transaction commits only if every rule succeeds.

Example:

```text
Old status: In Progress
New status: In Review
Actor: Dawood
Result: Allowed
```

An invalid status change leaves the issue and its history unchanged.

## 9. Issue dependencies

An issue can depend on another issue using `ISSUE_LINKS`.

Example:

```text
Issue 30: Launch the payment page
Depends on:
Issue 22: Complete the payment API
Issue 24: Pass the payment security tests
```

The database prevents:

- An issue depending on itself
- Direct circular dependencies
- Indirect circular dependencies
- Moving a dependent issue to Done while its prerequisites are unfinished
- Adding unfinished prerequisites to an already completed issue

`ISSUE_LINKS` represents whether work is blocked.

## 10. Sprint planning

A project manager creates an OPEN sprint:

```text
Project: WEB
Name: Sprint 3
Start date: 2026-01-10
End date: 2026-01-24
State: OPEN
```

Rules include:

- Sprint names must be unique within a project.
- End date cannot be before start date.
- Sprints in the same project cannot overlap.
- An issue can belong only to a sprint from the same project.
- Issues cannot be added or removed after the sprint is closed.

Issues are linked to sprints through `SPRINT_ISSUES`.

This supports carrying work into another sprint:

```text
Sprint 1: Issues 12, 13, 14
Sprint 2: Issue 14 carried over
```

Sprint membership is tracked in audit history.

## 11. Logging work

A member logs time against an issue:

```text
Issue: Login fails after password reset
User: Dawood
Minutes: 90
Date: 2026-01-18
Note: Reproduced issue and created fix
```

The database requires:

- Positive minutes
- A maximum of 1,440 minutes per work log
- An existing issue
- An existing user

Work logs allow reports for:

- Time per person
- Time per issue
- Time per project
- Time within a sprint
- Contribution levels

## 12. Comments and attachments

A member can comment on an issue:

```text
Issue: 30
Author: Hamza
Comment: API tests now pass
```

A file attachment stores only the file path:

```text
Issue: 30
Path: /attachments/payment-test-report.pdf
```

The actual file is stored outside the database.

## 13. Audit history

`AUDIT_HISTORY` records changes to tracked issue fields:

- Title
- Description
- Issue type
- Priority
- Status
- Assignee
- Sprint membership

Each row contains:

- Issue
- Acting user
- Field name
- Old value
- New value
- Change date and time

Example:

```text
Issue: 30
Updater: Hamza
Field: Status_ID
Old: 3
New: 4
Changed at: 2026-01-18 14:30
```

Audit history is append-only:

- Updates are rejected
- Deletion is rejected
- The issue cannot be deleted while history refers to it
- Every recorded actor must remain known

This creates a permanent, field-level change history.

## 14. Database protection

The project enforces rules at several levels:

| Mechanism | Examples |
|---|---|
| Primary keys | Unique IDs |
| Foreign keys | Valid projects, users, statuses and memberships |
| Composite foreign keys | Reporter and assignee belong to the issue project |
| Unique constraints | E-mail, project key, sprint name |
| Check constraints | Valid minutes, dates and nonblank text |
| EXCLUDE constraint | No overlapping project sprints |
| Triggers | Status workflow, audit history, dependency cycles, closed sprints |
| Transactions | A complete operation succeeds or no part of it is saved |

The 22-table schema is implemented in [TrackLane_Phase6_DDL_v3.sql](./Phase%206/TrackLane_Phase6_DDL_v3.sql).

## 15. Database table groups

### Identity and organization

- `ORGANIZATIONS`
- `USERS`
- `USER_ACCOUNTS`
- `ROLES`
- `PROJECTS`
- `PROJECT_MEMBERS`

### Workflow

- `ISSUE_TYPE`
- `PRIORITY`
- `STATUS`
- `STATUS_TRANSITIONS`
- `ISSUES`
- `ISSUE_LINKS`

### Planning and visualization

- `BOARDS`
- `BOARD_COLUMNS`
- `SPRINTS`
- `SPRINT_ISSUES`
- `LABELS`
- `ISSUE_LABELS`

### Collaboration and reporting

- `COMMENTS`
- `ATTACHMENTS`
- `WORK_LOGS`
- `AUDIT_HISTORY`

## 16. Complete issue lifecycle

```text
Organization created
       ↓
Project created
       ↓
Members and roles assigned
       ↓
Board and sprint created
       ↓
Issue reported
       ↓
Issue assigned
       ↓
Issue added to sprint
       ↓
Prerequisites added if necessary
       ↓
Work performed
       ↓
Work logged
       ↓
Comments and attachments added
       ↓
Status changed through valid transitions
       ↓
Issue reaches final status
       ↓
Sprint closes
       ↓
Completion and contribution reports generated
       ↓
Change history remains permanently stored
```

## 17. Reporting workflow

Phase 7 provides two kinds of output.

### 21 analytical queries

The queries demonstrate:

- Basic filtering
- Multi-table joins
- Outer joins
- `GROUP BY` and `HAVING`
- Subqueries
- Correlated subqueries
- Common table expressions
- Window functions
- `UNION`
- `INTERSECT`

They answer questions such as:

- How many issues does each project have?
- How many minutes has a member logged?
- Who reported and assigned each issue?
- Who wrote comments or logged work?
- Which issues contain comments?
- What is each issue's position within its project?
- Who logged the most time?

The SQL is in [TrackLane_Phase7_Queries_v2.sql](./Phase%207/TrackLane_Phase7_Queries_v2.sql).

### Three views

- `v_user_directory`
- `v_project_list`
- `v_issue_list`

The views hide sensitive or unnecessary columns. For example, `v_user_directory` excludes e-mail addresses and password hashes.

The view definitions are in [TrackLane_Phase7_Views_v2.sql](./Phase%207/TrackLane_Phase7_Views_v2.sql).

## 18. Overall architecture

```text
Requirements
    ↓
Entity design
    ↓
ERD
    ↓
Relational normalization
    ↓
PostgreSQL DDL
    ↓
Constraint enforcement
    ↓
Sample data
    ↓
Database verification
    ↓
Views and analytical queries
    ↓
Optional application or SQL demonstration
```

In short, the project is built around the principle that **important rules belong inside PostgreSQL**, not merely in a user interface.
