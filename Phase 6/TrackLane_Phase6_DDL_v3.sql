-- =====================================================================
--  TrackLane  -  Phase 6: Physical Database (DDL)
--  File   : TrackLane_Phase6_DDL_v3.sql
--  DBMS   : PostgreSQL 13 or later (tested on PostgreSQL 16)
--  Group  : TrackLane - Rana Muhammad Hamza (BCSF25M015), Muhammad Dawood Saleh Khan (BCSF25M038)
--  Version: v3 (schema identical to v1 and v2; only the final check query changed, see below)
--
--  Creates the 22 tables of the Phase 5 relational schema with every
--  declarative constraint: PRIMARY KEY, FOREIGN KEY (with referential
--  actions), UNIQUE, NOT NULL, CHECK, DEFAULT and one EXCLUDE constraint.
--
--  Rules that need procedural code (BR-01, BR-02 cycles, BR-04, BR-05,
--  BR-14, BR-15) are implemented as triggers in Phase 8. Extra indexes
--  are added in Phase 7 (with EXPLAIN before/after); here only the
--  indexes created automatically by PRIMARY KEY / UNIQUE / EXCLUDE exist.
--
--  Run on a clean database:
--      createdb tracklane
--      psql -d tracklane -v ON_ERROR_STOP=1 -f TrackLane_Phase6_DDL_v3.sql
--  The script is re-runnable: it drops the TrackLane tables first.
-- =====================================================================

-- hide the harmless "table does not exist, skipping" notices on a clean database
SET client_min_messages = warning;

BEGIN;

-- ---------------------------------------------------------------------
-- 0. Clean start (reverse dependency order) and required extension
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS AUDIT_HISTORY      CASCADE;
DROP TABLE IF EXISTS WORK_LOGS          CASCADE;
DROP TABLE IF EXISTS ATTACHMENTS        CASCADE;
DROP TABLE IF EXISTS COMMENTS           CASCADE;
DROP TABLE IF EXISTS ISSUE_LABELS       CASCADE;
DROP TABLE IF EXISTS ISSUE_LINKS        CASCADE;
DROP TABLE IF EXISTS SPRINT_ISSUES      CASCADE;
DROP TABLE IF EXISTS SPRINTS            CASCADE;
DROP TABLE IF EXISTS ISSUES             CASCADE;
DROP TABLE IF EXISTS BOARD_COLUMNS      CASCADE;
DROP TABLE IF EXISTS BOARDS             CASCADE;
DROP TABLE IF EXISTS STATUS_TRANSITIONS CASCADE;
DROP TABLE IF EXISTS LABELS             CASCADE;
DROP TABLE IF EXISTS STATUS             CASCADE;
DROP TABLE IF EXISTS PRIORITY           CASCADE;
DROP TABLE IF EXISTS ISSUE_TYPE         CASCADE;
DROP TABLE IF EXISTS PROJECT_MEMBERS    CASCADE;
DROP TABLE IF EXISTS PROJECTS           CASCADE;
DROP TABLE IF EXISTS ROLES              CASCADE;
DROP TABLE IF EXISTS USER_ACCOUNTS      CASCADE;
DROP TABLE IF EXISTS USERS              CASCADE;
DROP TABLE IF EXISTS ORGANIZATIONS      CASCADE;

-- btree_gist lets the EXCLUDE constraint on SPRINTS compare the integer
-- Project_ID with "=" inside a GiST index (BR-11). It is a trusted
-- extension, so the database owner can create it without superuser.
CREATE EXTENSION IF NOT EXISTS btree_gist;

-- ---------------------------------------------------------------------
-- 1. ORGANIZATIONS
-- ---------------------------------------------------------------------
CREATE TABLE ORGANIZATIONS (
    Organization_ID    SERIAL        NOT NULL,
    Organization_Name  VARCHAR(100)  NOT NULL,
    CONSTRAINT pk_organizations PRIMARY KEY (Organization_ID),
    CONSTRAINT ck_organizations_name_not_blank CHECK (btrim(Organization_Name) <> '')
);

-- ---------------------------------------------------------------------
-- 2. USERS
-- ---------------------------------------------------------------------
CREATE TABLE USERS (
    User_ID          SERIAL        NOT NULL,
    Organization_ID  INT           NOT NULL,
    User_Name        VARCHAR(100)  NOT NULL,
    CONSTRAINT pk_users PRIMARY KEY (User_ID),
    CONSTRAINT fk_users_organization FOREIGN KEY (Organization_ID)
        REFERENCES ORGANIZATIONS (Organization_ID) ON DELETE RESTRICT,
    CONSTRAINT ck_users_name_not_blank CHECK (btrim(User_Name) <> '')
);

-- ---------------------------------------------------------------------
-- 3. USER_ACCOUNTS  (1:1 with USERS - UNIQUE(User_ID))
-- ---------------------------------------------------------------------
CREATE TABLE USER_ACCOUNTS (
    Account_ID     SERIAL        NOT NULL,
    User_ID        INT           NOT NULL,
    Email          VARCHAR(255)  NOT NULL,
    Password_Hash  VARCHAR(255)  NOT NULL,
    Created_At     TIMESTAMP     NOT NULL DEFAULT now(),
    CONSTRAINT pk_user_accounts PRIMARY KEY (Account_ID),
    CONSTRAINT uq_user_accounts_user  UNIQUE (User_ID),                 -- BR-16
    CONSTRAINT uq_user_accounts_email UNIQUE (Email),                   -- BR-16
    CONSTRAINT fk_user_accounts_user FOREIGN KEY (User_ID)
        REFERENCES USERS (User_ID) ON DELETE CASCADE,
    -- e-mails are stored in lower case so UNIQUE(Email) is case-insensitive
    CONSTRAINT ck_user_accounts_email_lower  CHECK (Email = lower(Email)),
    CONSTRAINT ck_user_accounts_email_format CHECK (Email ~ '^[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}$'),
    -- a real hash (bcrypt, argon2 ...) is never shorter than this; blocks plain text
    CONSTRAINT ck_user_accounts_hash_length  CHECK (length(Password_Hash) >= 50)
);

-- ---------------------------------------------------------------------
-- 4. ROLES
-- ---------------------------------------------------------------------
CREATE TABLE ROLES (
    Role_ID    SERIAL       NOT NULL,
    Role_Name  VARCHAR(50)  NOT NULL,
    CONSTRAINT pk_roles PRIMARY KEY (Role_ID),
    CONSTRAINT uq_roles_name UNIQUE (Role_Name),
    CONSTRAINT ck_roles_name_not_blank CHECK (btrim(Role_Name) <> '')
);

-- ---------------------------------------------------------------------
-- 5. PROJECTS
-- ---------------------------------------------------------------------
CREATE TABLE PROJECTS (
    Project_ID       SERIAL        NOT NULL,
    Organization_ID  INT           NOT NULL,
    ProjectLead_ID   INT           NOT NULL,
    Project_Key      VARCHAR(10)   NOT NULL,
    Project_Name     VARCHAR(100)  NOT NULL,
    CONSTRAINT pk_projects PRIMARY KEY (Project_ID),
    CONSTRAINT uq_projects_org_key UNIQUE (Organization_ID, Project_Key),   -- BR-06
    CONSTRAINT fk_projects_organization FOREIGN KEY (Organization_ID)
        REFERENCES ORGANIZATIONS (Organization_ID) ON DELETE RESTRICT,
    CONSTRAINT fk_projects_lead FOREIGN KEY (ProjectLead_ID)
        REFERENCES USERS (User_ID) ON DELETE RESTRICT,
    -- short upper-case code such as WEB or API2
    CONSTRAINT ck_projects_key_format CHECK (Project_Key ~ '^[A-Z][A-Z0-9]{1,9}$'),
    CONSTRAINT ck_projects_name_not_blank CHECK (btrim(Project_Name) <> '')
);

-- ---------------------------------------------------------------------
-- 6. PROJECT_MEMBERS  (associative entity, one role per user per project)
-- ---------------------------------------------------------------------
CREATE TABLE PROJECT_MEMBERS (
    Project_ID  INT  NOT NULL,
    User_ID     INT  NOT NULL,
    Role_ID     INT  NOT NULL,                                            -- BR-09
    CONSTRAINT pk_project_members PRIMARY KEY (Project_ID, User_ID),      -- BR-09
    CONSTRAINT fk_project_members_project FOREIGN KEY (Project_ID)
        REFERENCES PROJECTS (Project_ID) ON DELETE CASCADE,
    CONSTRAINT fk_project_members_user FOREIGN KEY (User_ID)
        REFERENCES USERS (User_ID) ON DELETE RESTRICT,
    CONSTRAINT fk_project_members_role FOREIGN KEY (Role_ID)
        REFERENCES ROLES (Role_ID) ON DELETE RESTRICT
);

-- ---------------------------------------------------------------------
-- 7-9. Lookup tables: ISSUE_TYPE, PRIORITY, STATUS
-- ---------------------------------------------------------------------
CREATE TABLE ISSUE_TYPE (
    IssueType_ID    SERIAL       NOT NULL,
    IssueType_Name  VARCHAR(50)  NOT NULL,
    CONSTRAINT pk_issue_type PRIMARY KEY (IssueType_ID),
    CONSTRAINT uq_issue_type_name UNIQUE (IssueType_Name),
    CONSTRAINT ck_issue_type_name_not_blank CHECK (btrim(IssueType_Name) <> '')
);

CREATE TABLE PRIORITY (
    Priority_ID    SERIAL       NOT NULL,
    Priority_Name  VARCHAR(50)  NOT NULL,
    CONSTRAINT pk_priority PRIMARY KEY (Priority_ID),
    CONSTRAINT uq_priority_name UNIQUE (Priority_Name),
    CONSTRAINT ck_priority_name_not_blank CHECK (btrim(Priority_Name) <> '')
);

CREATE TABLE STATUS (
    Status_ID    SERIAL       NOT NULL,
    Status_Name  VARCHAR(50)  NOT NULL,
    Is_Final     BOOLEAN      NOT NULL DEFAULT FALSE,
    CONSTRAINT pk_status PRIMARY KEY (Status_ID),
    CONSTRAINT uq_status_name UNIQUE (Status_Name),
    CONSTRAINT ck_status_name_not_blank CHECK (btrim(Status_Name) <> '')
);

-- ---------------------------------------------------------------------
-- 10. STATUS_TRANSITIONS  (recursive M:N ALLOWS_TRANSITION on STATUS)
-- ---------------------------------------------------------------------
CREATE TABLE STATUS_TRANSITIONS (
    From_Status_ID  INT  NOT NULL,
    To_Status_ID    INT  NOT NULL,
    CONSTRAINT pk_status_transitions PRIMARY KEY (From_Status_ID, To_Status_ID),
    CONSTRAINT fk_status_transitions_from FOREIGN KEY (From_Status_ID)
        REFERENCES STATUS (Status_ID) ON DELETE CASCADE,
    CONSTRAINT fk_status_transitions_to FOREIGN KEY (To_Status_ID)
        REFERENCES STATUS (Status_ID) ON DELETE CASCADE,
    CONSTRAINT ck_status_transitions_not_self CHECK (From_Status_ID <> To_Status_ID)
);

-- ---------------------------------------------------------------------
-- 11. LABELS
-- ---------------------------------------------------------------------
CREATE TABLE LABELS (
    Label_ID    SERIAL       NOT NULL,
    Label_Name  VARCHAR(50)  NOT NULL,
    CONSTRAINT pk_labels PRIMARY KEY (Label_ID),
    CONSTRAINT uq_labels_name UNIQUE (Label_Name),
    CONSTRAINT ck_labels_name_not_blank CHECK (btrim(Label_Name) <> '')
);

-- ---------------------------------------------------------------------
-- 12. BOARDS
-- ---------------------------------------------------------------------
CREATE TABLE BOARDS (
    Board_ID       SERIAL        NOT NULL,
    Project_ID     INT           NOT NULL,
    Board_Name     VARCHAR(100)  NOT NULL,
    Swimlane_Type  VARCHAR(30)   NULL,      -- NULL = board without swimlanes
    CONSTRAINT pk_boards PRIMARY KEY (Board_ID),
    CONSTRAINT uq_boards_project_name UNIQUE (Project_ID, Board_Name),
    CONSTRAINT fk_boards_project FOREIGN KEY (Project_ID)
        REFERENCES PROJECTS (Project_ID) ON DELETE CASCADE,
    CONSTRAINT ck_boards_name_not_blank CHECK (btrim(Board_Name) <> ''),
    CONSTRAINT ck_boards_swimlane_type
        CHECK (Swimlane_Type IN ('ASSIGNEE', 'PRIORITY', 'ISSUE_TYPE', 'LABEL'))
);

-- ---------------------------------------------------------------------
-- 13. BOARD_COLUMNS  (weak entity of BOARDS, partial key Column_Name)
-- ---------------------------------------------------------------------
CREATE TABLE BOARD_COLUMNS (
    Board_ID     INT          NOT NULL,
    Column_Name  VARCHAR(50)  NOT NULL,
    Status_ID    INT          NOT NULL,
    Position     INT          NOT NULL,
    CONSTRAINT pk_board_columns PRIMARY KEY (Board_ID, Column_Name),      -- BR-08
    CONSTRAINT uq_board_columns_position UNIQUE (Board_ID, Position),     -- BR-08
    CONSTRAINT fk_board_columns_board FOREIGN KEY (Board_ID)
        REFERENCES BOARDS (Board_ID) ON DELETE CASCADE,
    CONSTRAINT fk_board_columns_status FOREIGN KEY (Status_ID)
        REFERENCES STATUS (Status_ID) ON DELETE RESTRICT,
    CONSTRAINT ck_board_columns_position_positive CHECK (Position > 0),   -- BR-08
    CONSTRAINT ck_board_columns_name_not_blank CHECK (btrim(Column_Name) <> '')
);

-- ---------------------------------------------------------------------
-- 14. ISSUES
-- ---------------------------------------------------------------------
CREATE TABLE ISSUES (
    Issue_ID      SERIAL        NOT NULL,
    Project_ID    INT           NOT NULL,
    Reporter_ID   INT           NOT NULL,
    Assignee_ID   INT           NULL,       -- NULL = unassigned
    IssueType_ID  INT           NOT NULL,
    Priority_ID   INT           NOT NULL,
    Status_ID     INT           NOT NULL,
    Title         VARCHAR(200)  NOT NULL,
    Description   TEXT          NULL,
    Created_At    TIMESTAMP     NOT NULL DEFAULT now(),
    CONSTRAINT pk_issues PRIMARY KEY (Issue_ID),
    -- superkey used as the target of SPRINT_ISSUES' composite FK (BR-13)
    CONSTRAINT uq_issues_id_project UNIQUE (Issue_ID, Project_ID),
    CONSTRAINT fk_issues_project FOREIGN KEY (Project_ID)
        REFERENCES PROJECTS (Project_ID) ON DELETE RESTRICT,
    -- BR-03: reporter and assignee must be members of THIS project
    CONSTRAINT fk_issues_reporter_member FOREIGN KEY (Project_ID, Reporter_ID)
        REFERENCES PROJECT_MEMBERS (Project_ID, User_ID) ON DELETE RESTRICT,
    CONSTRAINT fk_issues_assignee_member FOREIGN KEY (Project_ID, Assignee_ID)
        REFERENCES PROJECT_MEMBERS (Project_ID, User_ID) ON DELETE RESTRICT,
    CONSTRAINT fk_issues_type FOREIGN KEY (IssueType_ID)
        REFERENCES ISSUE_TYPE (IssueType_ID) ON DELETE RESTRICT,
    CONSTRAINT fk_issues_priority FOREIGN KEY (Priority_ID)
        REFERENCES PRIORITY (Priority_ID) ON DELETE RESTRICT,
    CONSTRAINT fk_issues_status FOREIGN KEY (Status_ID)
        REFERENCES STATUS (Status_ID) ON DELETE RESTRICT,
    CONSTRAINT ck_issues_title_not_blank CHECK (btrim(Title) <> '')
);

-- ---------------------------------------------------------------------
-- 15. SPRINTS
-- ---------------------------------------------------------------------
CREATE TABLE SPRINTS (
    Sprint_ID     SERIAL        NOT NULL,
    Project_ID    INT           NOT NULL,
    Sprint_Name   VARCHAR(100)  NOT NULL,
    Start_Date    DATE          NOT NULL,
    End_Date      DATE          NOT NULL,
    Sprint_State  VARCHAR(6)    NOT NULL DEFAULT 'OPEN',
    CONSTRAINT pk_sprints PRIMARY KEY (Sprint_ID),
    -- superkey used as the target of SPRINT_ISSUES' composite FK (BR-13)
    CONSTRAINT uq_sprints_id_project UNIQUE (Sprint_ID, Project_ID),
    CONSTRAINT uq_sprints_project_name UNIQUE (Project_ID, Sprint_Name),          -- BR-12
    CONSTRAINT fk_sprints_project FOREIGN KEY (Project_ID)
        REFERENCES PROJECTS (Project_ID) ON DELETE CASCADE,
    CONSTRAINT ck_sprints_dates CHECK (End_Date >= Start_Date),                    -- BR-10
    CONSTRAINT ck_sprints_state CHECK (Sprint_State IN ('OPEN', 'CLOSED')),
    CONSTRAINT ck_sprints_name_not_blank CHECK (btrim(Sprint_Name) <> ''),
    -- BR-11: two sprints of the same project may not share any day
    CONSTRAINT ex_sprints_no_overlap EXCLUDE USING gist (
        Project_ID WITH =,
        daterange(Start_Date, End_Date, '[]') WITH &&
    )
);

-- ---------------------------------------------------------------------
-- 16. SPRINT_ISSUES  (M:N IN_SPRINT, attribute Added_At)
--     Project_ID is an intentional 2NF exception (see Phase 5, 6):
--     it lets two composite FKs prove both sides are in the same project.
-- ---------------------------------------------------------------------
CREATE TABLE SPRINT_ISSUES (
    Sprint_ID   INT        NOT NULL,
    Issue_ID    INT        NOT NULL,
    Project_ID  INT        NOT NULL,
    Added_At    TIMESTAMP  NOT NULL DEFAULT now(),
    CONSTRAINT pk_sprint_issues PRIMARY KEY (Sprint_ID, Issue_ID),
    CONSTRAINT fk_sprint_issues_sprint FOREIGN KEY (Sprint_ID, Project_ID)        -- BR-13
        REFERENCES SPRINTS (Sprint_ID, Project_ID) ON DELETE RESTRICT,
    CONSTRAINT fk_sprint_issues_issue FOREIGN KEY (Issue_ID, Project_ID)          -- BR-13
        REFERENCES ISSUES (Issue_ID, Project_ID) ON DELETE RESTRICT
);

-- ---------------------------------------------------------------------
-- 17. ISSUE_LINKS  (recursive M:N DEPENDS_ON on ISSUES)
--     Issue_ID depends on (is blocked by) PreReq_Issue_ID.
-- ---------------------------------------------------------------------
CREATE TABLE ISSUE_LINKS (
    Issue_ID         INT  NOT NULL,
    PreReq_Issue_ID  INT  NOT NULL,
    CONSTRAINT pk_issue_links PRIMARY KEY (Issue_ID, PreReq_Issue_ID),
    CONSTRAINT fk_issue_links_issue FOREIGN KEY (Issue_ID)
        REFERENCES ISSUES (Issue_ID) ON DELETE CASCADE,
    CONSTRAINT fk_issue_links_prereq FOREIGN KEY (PreReq_Issue_ID)
        REFERENCES ISSUES (Issue_ID) ON DELETE CASCADE,
    CONSTRAINT ck_issue_links_not_self CHECK (Issue_ID <> PreReq_Issue_ID)       -- BR-02 (self)
);

-- ---------------------------------------------------------------------
-- 18. ISSUE_LABELS  (M:N TAGGED_WITH)
-- ---------------------------------------------------------------------
CREATE TABLE ISSUE_LABELS (
    Issue_ID  INT  NOT NULL,
    Label_ID  INT  NOT NULL,
    CONSTRAINT pk_issue_labels PRIMARY KEY (Issue_ID, Label_ID),
    CONSTRAINT fk_issue_labels_issue FOREIGN KEY (Issue_ID)
        REFERENCES ISSUES (Issue_ID) ON DELETE CASCADE,
    CONSTRAINT fk_issue_labels_label FOREIGN KEY (Label_ID)
        REFERENCES LABELS (Label_ID) ON DELETE CASCADE
);

-- ---------------------------------------------------------------------
-- 19. COMMENTS
-- ---------------------------------------------------------------------
CREATE TABLE COMMENTS (
    Comment_ID   SERIAL     NOT NULL,
    Issue_ID     INT        NOT NULL,
    Author_ID    INT        NOT NULL,
    Description  TEXT       NOT NULL,
    Created_At   TIMESTAMP  NOT NULL DEFAULT now(),
    CONSTRAINT pk_comments PRIMARY KEY (Comment_ID),
    CONSTRAINT fk_comments_issue FOREIGN KEY (Issue_ID)
        REFERENCES ISSUES (Issue_ID) ON DELETE CASCADE,
    CONSTRAINT fk_comments_author FOREIGN KEY (Author_ID)
        REFERENCES USERS (User_ID) ON DELETE RESTRICT,
    CONSTRAINT ck_comments_text_not_blank CHECK (btrim(Description) <> '')
);

-- ---------------------------------------------------------------------
-- 20. ATTACHMENTS
-- ---------------------------------------------------------------------
CREATE TABLE ATTACHMENTS (
    Attachment_ID  SERIAL        NOT NULL,
    Issue_ID       INT           NOT NULL,
    Path           VARCHAR(500)  NOT NULL,
    Uploaded_At    TIMESTAMP     NOT NULL DEFAULT now(),
    CONSTRAINT pk_attachments PRIMARY KEY (Attachment_ID),
    CONSTRAINT fk_attachments_issue FOREIGN KEY (Issue_ID)
        REFERENCES ISSUES (Issue_ID) ON DELETE CASCADE,
    CONSTRAINT ck_attachments_path_not_blank CHECK (btrim(Path) <> '')
);

-- ---------------------------------------------------------------------
-- 21. WORK_LOGS
-- ---------------------------------------------------------------------
CREATE TABLE WORK_LOGS (
    WorkLog_ID    SERIAL  NOT NULL,
    Issue_ID      INT     NOT NULL,
    User_ID       INT     NOT NULL,
    MinutesSpent  INT     NOT NULL,
    Work_Date     DATE    NOT NULL DEFAULT CURRENT_DATE,
    Note          TEXT    NULL,
    CONSTRAINT pk_work_logs PRIMARY KEY (WorkLog_ID),
    CONSTRAINT fk_work_logs_issue FOREIGN KEY (Issue_ID)
        REFERENCES ISSUES (Issue_ID) ON DELETE RESTRICT,
    CONSTRAINT fk_work_logs_user FOREIGN KEY (User_ID)
        REFERENCES USERS (User_ID) ON DELETE RESTRICT,
    CONSTRAINT ck_work_logs_minutes_positive CHECK (MinutesSpent > 0),           -- BR-07
    CONSTRAINT ck_work_logs_minutes_max_day  CHECK (MinutesSpent <= 1440)        -- one log <= 24 h
);

-- ---------------------------------------------------------------------
-- 22. AUDIT_HISTORY  (append-only; UPDATE/DELETE blocked by Phase 8 triggers)
-- ---------------------------------------------------------------------
CREATE TABLE AUDIT_HISTORY (
    Audit_ID         SERIAL       NOT NULL,
    Issue_ID         INT          NOT NULL,
    Updater_ID       INT          NOT NULL,
    Field_Name       VARCHAR(50)  NOT NULL,
    Old_Field_Value  TEXT         NULL,
    New_Field_Value  TEXT         NULL,
    Changed_At       TIMESTAMP    NOT NULL DEFAULT now(),
    CONSTRAINT pk_audit_history PRIMARY KEY (Audit_ID),
    CONSTRAINT fk_audit_history_issue FOREIGN KEY (Issue_ID)
        REFERENCES ISSUES (Issue_ID) ON DELETE RESTRICT,                         -- BR-05
    CONSTRAINT fk_audit_history_updater FOREIGN KEY (Updater_ID)
        REFERENCES USERS (User_ID) ON DELETE RESTRICT,
    -- only the tracked fields of an issue (and sprint membership) are audited
    CONSTRAINT ck_audit_history_field CHECK (Field_Name IN
        ('Title', 'Description', 'IssueType_ID', 'Priority_ID',
         'Status_ID', 'Assignee_ID', 'Sprint_ID')),
    -- an entry must record a real change (edge case E2)
    CONSTRAINT ck_audit_history_changed CHECK (Old_Field_Value IS DISTINCT FROM New_Field_Value)
);

COMMIT;

-- Quick confirmation: the 22 TrackLane tables must exist.
-- v3: read from the catalog (pg_tables), not from information_schema.tables.
-- information_schema only lists tables the CURRENT role has a right on, so after the
-- Phase 8 security script a restricted role saw fewer than 22 (tl_admin sees 11).
-- The second column names any table that is missing.
SELECT count(p.tablename) AS tracklane_tables,
       COALESCE(string_agg(t.name, ', ') FILTER (WHERE p.tablename IS NULL), 'none') AS missing_tables
FROM (VALUES ('organizations'), ('users'), ('user_accounts'), ('roles'), ('projects'),
             ('project_members'), ('issue_type'), ('priority'), ('status'), ('status_transitions'),
             ('labels'), ('boards'), ('board_columns'), ('issues'), ('sprints'), ('sprint_issues'),
             ('issue_links'), ('issue_labels'), ('comments'), ('attachments'), ('work_logs'),
             ('audit_history')) AS t(name)
LEFT JOIN pg_tables p ON p.schemaname = 'public' AND p.tablename = t.name;
