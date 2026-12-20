# TrackLane: Project Proposal (Phase 1)

**Project title:** TrackLane: A Normalized Database for Agile Workflow and Issue Tracking

## 1. Group Information

| Item | Details |
|---|---|
| Group name | TrackLane |
| DBMS | PostgreSQL |
| GitHub repository | https://github.com/hmza-01/TrackLane (both members added as contributors) |

| Member | Roll number | Primary roles | Main responsibilities |
|---|---|---|---|
| Rana Muhammad Hamza | BCSF25M015 | Data Architect, Database Developer | ERD, normalization, queries, views, indexes, procedures, triggers, transactions |
| Muhammad Dawood Saleh Khan | BCSF25M038 | Project Manager, Requirements Analyst | Schedule and submissions, requirements document, traceability, performance tuning |

Shared by both members: QA and documentation (test plan, data dictionary, final report) and the optional frontend and backend.

## 2. Problem Statement

Student project groups and small development teams coordinate work through shared task lists, chat messages and spreadsheets. When several people contribute, it becomes hard to tell who is responsible for each task, what has changed and who changed it, whether a task moved through its workflow in a valid order, which tasks are blocked by others, and how much effort each person has spent. Because this information is scattered and can be edited silently, it is inconsistent and impossible to verify. TrackLane is a database that stores this work in one place and enforces its rules inside the database itself, so the recorded history and effort can be trusted.

## 3. Stakeholders

| Stakeholder | How they use the system |
|---|---|
| Organization administrators | Manage the organization and its users |
| Project managers and team leads | Create projects, add members, plan sprints, assign work and monitor progress |
| Developers and contributors | Work on assigned issues, update their status and log effort |
| QA testers | Report bugs and verify completed work |
| Project supervisors (e.g. course instructors) | Review activity, workload distribution and recorded contributions |

## 4. Why This Topic Is Important and Unique

Accountability and progress tracking decide whether group work succeeds, and teams usually discover problems only after the history is lost. TrackLane differs from a basic ticket list because the rules live in the database, not in an application: permitted status changes are stored as data and checked on every update, every change to an issue is recorded with who, when, old value and new value and cannot be altered, issue dependencies are validated so that circular dependencies are impossible, and work is grouped into sprints whose results can be measured. The focus is workflow validity, audit history and effort tracking, not screens.

## 5. Sample Questions the Database Should Answer

1. For each project, how is work divided: how many issues are assigned to each member, how many are unassigned, and how many minutes has each member logged?
2. Which issues are currently blocked, and by which unfinished issues (directly or through a chain of dependencies)?
3. For each sprint of a project, how many planned issues were completed by the sprint's end date, what is the completion rate, and how many minutes did each member log during the sprint?

## 6. Initial List of Entities and Relationship Tables

Rows 1 to 18 are the entities of the data model. Rows 19 to 22 are not entities: they are the tables that the four many-to-many relationships become (22 tables in total).

| # | Entity | # | Entity or table |
|---|---|---|---|
| 1 | ORGANIZATIONS | 12 | BOARDS |
| 2 | USERS | 13 | BOARD_COLUMNS |
| 3 | USER_ACCOUNTS | 14 | SPRINTS |
| 4 | PROJECTS | 15 | COMMENTS |
| 5 | ROLES | 16 | ATTACHMENTS |
| 6 | PROJECT_MEMBERS | 17 | WORK_LOGS |
| 7 | ISSUES | 18 | AUDIT_HISTORY |
| 8 | ISSUE_TYPE | 19 | SPRINT_ISSUES (relationship table) |
| 9 | PRIORITY | 20 | ISSUE_LABELS (relationship table) |
| 10 | STATUS | 21 | ISSUE_LINKS (relationship table) |
| 11 | LABELS | 22 | STATUS_TRANSITIONS (relationship table) |

The model includes many-to-many relationships (issues and labels, sprints and issues), resolved through the junction tables ISSUE_LABELS and SPRINT_ISSUES, a one-to-many relationship with a dependent (weak) entity (boards and board columns), and self-referencing relationships (issue dependencies, allowed status transitions), stored in ISSUE_LINKS and STATUS_TRANSITIONS.

## 7. Optional AI-Assisted Application Track (Frontend and Backend)

Yes, as an optional extension. After the database phases we plan to build a frontend and a backend (Section 7 of the project document) that call our own SQL, views and procedures with parameterized queries. The project does not depend on it: the Phase 9 demonstration can always be a SQL-script run of the complete workflow against the PostgreSQL database. The database design and all SQL in Phases 3 to 8 will be our own work. Any use of AI tools will be recorded in the AI usage log.
