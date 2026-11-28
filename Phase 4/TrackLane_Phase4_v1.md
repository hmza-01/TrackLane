# TrackLane: Entity Relationship Diagram (Phase 4)

**Members:** Rana Muhammad Hamza (BCSF25M015), Muhammad Dawood Saleh Khan (BCSF25M038)\
**Repository:** https://github.com/hmza-01/TrackLane  \
**Notation:** Chen (used consistently)  **Tool:** draw.io\
**Files:** TrackLane_Phase4_ERD_v1.drawio (source) and TrackLane_Phase4_ERD_v1.png (export)

## 1. ERD

![](TrackLane_Phase4_ERD_v1.png)

<div style="page-break-after: always"></div>

## 2. Notation

| Symbol | Meaning | Example in TrackLane |
|---|---|---|
| Rectangle | Entity | ISSUES, USERS, SPRINTS |
| Double rectangle | Weak entity | BOARD_COLUMNS |
| Rectangle with a diamond inside | Associative entity | PROJECT_MEMBERS |
| Diamond | Relationship | CONTAINS, IN_SPRINT |
| Double diamond | Identifying relationship of a weak entity | HAS_COLUMNS |
| Ellipse | Attribute | Title, Sprint_Name |
| Underlined attribute | Key attribute | Issue_ID |
| Attribute with dashed underline | Partial key of a weak entity | Column_Name |
| Dashed ellipse | Derived attribute (not stored) | Total_Minutes_Logged, Completion_Rate |
| Ellipse with attached ellipses | Composite attribute | Sprint_Period (Start_Date, End_Date) |
| Single line | Partial participation | ISSUES in ASSIGNED_TO (an issue may be unassigned) |
| Double line | Total participation | ISSUES in CONTAINS (every issue belongs to a project) |
| 1, N, M | Cardinality | PROJECTS 1 : N ISSUES; SPRINTS M : N ISSUES |
| Role names on a recursive relationship | Which side is which | DEPENDS_ON: dependent / prerequisite; ALLOWS_TRANSITION: from / to |

Foreign keys are not drawn as attributes in a Chen ERD; they come from the relationships and are added when the ERD is mapped to tables in Phase 5. All attributes, entities and relationships match the Phase 3 tables.

## 3. Specialization / Generalization

The ERD does not use specialization or generalization. Reasons:

1. **Issue types.** Bugs, tasks and stories have exactly the same attributes and follow the same rules. Subtypes would create identical tables with no extra attributes. A lookup entity ISSUE_TYPE lets teams add new types without changing the schema.
2. **User roles.** Manager, Developer, QA Tester and Supervisor are not kinds of user: the same user can be a developer in one project and a manager in another. Specializing USERS would force one role per user. Roles are therefore modelled per project through PROJECT_MEMBERS and ROLES.
3. **Final and non-final statuses.** They differ only in one yes/no property, so the attribute Is_Final is simpler and more flexible than two subtypes.

## 4. Design Justification

| # | Decision | Alternatives rejected | Why |
|---|---|---|---|
| 1 | Reporter and assignee are linked to PROJECT_MEMBERS (the membership), not directly to USERS. | (a) Link to USERS and check membership in a trigger. (b) Check membership only in the application. | Linking to the membership makes BR-03 a declarative rule (composite foreign keys) that cannot be bypassed and needs no procedural code. |
| 2 | The workflow is stored as data: the recursive M:N relationship ALLOWS_TRANSITION on STATUS, checked by a trigger. | (a) A fixed CHECK constraint listing allowed moves. (b) Hard-coded statuses in the application. | Each team defines its own workflow; storing transitions as rows lets the workflow change without changing the schema, while the database still rejects invalid moves (BR-01). |
| 3 | History is an append-only entity AUDIT_HISTORY with one row per changed field (who, when, field, old value, new value), written by a trigger. | (a) Updated_At / Updated_By columns on ISSUES. (b) A full copy of the ISSUES row for every change. | Columns on ISSUES keep only the last change and can be overwritten. Full row copies store mostly unchanged data. Field-level rows keep every old and new value with little redundancy and support the contribution and sprint reports (BR-04, BR-05). |

## 5. Corrections Compared to the Earlier ERD Draft

| Earlier draft | Corrected ERD |
|---|---|
| No cardinalities or participation shown; arrows used on lines | 1 / N / M on every relationship; single and double lines for participation; no arrows |
| No weak entity; BOARD_COLUMNS had its own surrogate key | BOARD_COLUMNS is a weak entity of BOARDS with partial key Column_Name and identifying relationship HAS_COLUMNS |
| No one-to-one relationship | USER_ACCOUNTS added with the 1:1 relationship HAS_ACCOUNT |
| USERS not connected to ORGANIZATIONS | HAS_USERS relationship added |
| ISSUE_LABELS, SPRINT_ISSUES, ISSUE_LINKS and STATUS_TRANSITIONS drawn as entities | Drawn as the M:N relationships TAGGED_WITH, IN_SPRINT, DEPENDS_ON and ALLOWS_TRANSITION; PROJECT_MEMBERS drawn as an associative entity |
| Many attributes missing (Title, Description, Created_At, Is_Final, Work_Date, Note, Uploaded_At, Added_At) | All attributes from Phase 3 shown |
| Foreign key attributes drawn on some entities | Foreign keys represented only by relationships |
| No specialization and no justification | Justification given in Section 3 |
| Entity named ORGANIZATION | ORGANIZATIONS, matching the schema |
