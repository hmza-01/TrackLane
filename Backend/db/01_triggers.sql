-- =====================================================================
--  TrackLane backend - database triggers
--  File : db/01_triggers.sql
--  Run  : after the Phase 6 scripts (DDL, SampleData) and the Phase 7 views
--         and indexes, on the same database. `npm run db:setup` runs it.
--
--  The backend never re-implements a rule in JavaScript: the rules live here,
--  in the database, so they also hold for psql, pgAdmin or any other client.
--  This file only ADDS functions and triggers. It does not change, add or drop
--  any table or column of the TrackLane schema (Phases 1 to 7).
--
--  The sample data must already be loaded: it inserts history rows directly and
--  its closed sprints already contain their issues, which T3 and T5 would refuse.
--
--  Every error message starts with the business rule it enforces (BR-xx); the
--  backend sends that message to the page unchanged.
--
--   T1  trg_issues_status_rules       ISSUES         BR-01 workflow, BR-19 prerequisites
--   T2  trg_issues_audit              ISSUES         BR-04 one history row per changed field
--   T3  trg_audit_no_change,          AUDIT_HISTORY  BR-05 history is append-only
--       trg_audit_no_truncate
--   T4  trg_issue_links_rules         ISSUE_LINKS    BR-02 no cycles, BR-19
--   T5  trg_sprint_issues_open_sprint SPRINT_ISSUES  BR-14 closed sprints are frozen
--   T6  trg_sprint_issues_audit       SPRINT_ISSUES  BR-15 sprint membership history
--   T7  trg_pm_same_org, trg_proj_same_org           BR-17 same organization
--   T8  ctg_proj_lead_is_manager, ctg_pm_lead_is_manager (deferred)  BR-18
--   T9  trg_work_logs_writer, trg_comments_writer    BR-20 writers are non-Supervisor members
-- =====================================================================

SET client_min_messages = warning;

BEGIN;

-- ---------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------

-- The acting user. The backend sets it for every write transaction with
--   SELECT set_config('tracklane.current_user_id', '<User_ID>', true)
-- (true = local to the transaction, so it cannot leak to the next request
-- that gets the same pooled connection). A routine may also pass it directly.
CREATE OR REPLACE FUNCTION fn_current_actor(p_actor INT DEFAULT NULL)
RETURNS INT LANGUAGE plpgsql STABLE AS $$
DECLARE
    v_actor INT := COALESCE(p_actor, NULLIF(current_setting('tracklane.current_user_id', true), '')::INT);
BEGIN
    IF v_actor IS NULL THEN
        RAISE EXCEPTION 'BR-04: no acting user; set tracklane.current_user_id first'
            USING ERRCODE = 'invalid_parameter_value';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM USERS WHERE User_ID = v_actor) THEN
        RAISE EXCEPTION 'user % does not exist', v_actor USING ERRCODE = 'invalid_parameter_value';
    END IF;
    RETURN v_actor;
END $$;

-- Role of a user in a project (NULL = not a member)
CREATE OR REPLACE FUNCTION fn_member_role(p_project INT, p_user INT)
RETURNS TEXT LANGUAGE sql STABLE AS $$
    SELECT r.Role_Name
    FROM PROJECT_MEMBERS m JOIN ROLES r ON r.Role_ID = m.Role_ID
    WHERE m.Project_ID = p_project AND m.User_ID = p_user;
$$;

-- BR-20: only a member of the project who is not a read-only Supervisor may write
CREATE OR REPLACE FUNCTION fn_assert_writer(p_project INT, p_user INT)
RETURNS TEXT LANGUAGE plpgsql STABLE AS $$
DECLARE v_role TEXT := fn_member_role(p_project, p_user);
BEGIN
    IF v_role IS NULL THEN
        RAISE EXCEPTION 'BR-20: user % is not a member of project %', p_user, p_project
            USING ERRCODE = 'insufficient_privilege';
    ELSIF v_role = 'Supervisor' THEN
        RAISE EXCEPTION 'BR-20: user % is a read-only Supervisor in project %', p_user, p_project
            USING ERRCODE = 'insufficient_privilege';
    END IF;
    RETURN v_role;
END $$;

-- ---------------------------------------------------------------------
-- T1  ISSUES: permitted status moves (BR-01); no final status while a
--     prerequisite is unfinished (BR-19)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_trg_issues_status_rules()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
    v_final BOOLEAN;
    v_open  INT;
BEGIN
    IF NEW.Status_ID IS NOT DISTINCT FROM OLD.Status_ID THEN
        RETURN NEW;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM STATUS_TRANSITIONS
                   WHERE From_Status_ID = OLD.Status_ID AND To_Status_ID = NEW.Status_ID) THEN
        RAISE EXCEPTION 'BR-01: status change % -> % is not a permitted transition (issue %)',
            (SELECT Status_Name FROM STATUS WHERE Status_ID = OLD.Status_ID),
            (SELECT Status_Name FROM STATUS WHERE Status_ID = NEW.Status_ID),
            NEW.Issue_ID USING ERRCODE = 'check_violation';
    END IF;

    SELECT Is_Final INTO v_final FROM STATUS WHERE Status_ID = NEW.Status_ID;
    IF v_final THEN
        SELECT l.PreReq_Issue_ID INTO v_open
        FROM ISSUE_LINKS l
        JOIN ISSUES p ON p.Issue_ID = l.PreReq_Issue_ID
        JOIN STATUS s ON s.Status_ID = p.Status_ID
        WHERE l.Issue_ID = NEW.Issue_ID AND NOT s.Is_Final
        ORDER BY l.PreReq_Issue_ID LIMIT 1;
        IF v_open IS NOT NULL THEN
            RAISE EXCEPTION 'BR-19: issue % cannot reach a final status while prerequisite issue % is unfinished',
                NEW.Issue_ID, v_open USING ERRCODE = 'check_violation';
        END IF;
    END IF;
    RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS trg_issues_status_rules ON ISSUES;
CREATE TRIGGER trg_issues_status_rules
    BEFORE UPDATE OF Status_ID ON ISSUES
    FOR EACH ROW EXECUTE FUNCTION fn_trg_issues_status_rules();

-- ---------------------------------------------------------------------
-- T2  ISSUES: one AUDIT_HISTORY row per changed tracked field (BR-04)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_trg_issues_audit()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
    v_actor INT;
    v_at    TIMESTAMP := clock_timestamp();   -- not now(): orders two changes in one transaction
BEGIN
    IF  OLD.Title        IS NOT DISTINCT FROM NEW.Title
    AND OLD.Description  IS NOT DISTINCT FROM NEW.Description
    AND OLD.IssueType_ID IS NOT DISTINCT FROM NEW.IssueType_ID
    AND OLD.Priority_ID  IS NOT DISTINCT FROM NEW.Priority_ID
    AND OLD.Status_ID    IS NOT DISTINCT FROM NEW.Status_ID
    AND OLD.Assignee_ID  IS NOT DISTINCT FROM NEW.Assignee_ID THEN
        RETURN NULL;                          -- no tracked field changed (edge case E2)
    END IF;

    v_actor := fn_current_actor();

    INSERT INTO AUDIT_HISTORY (Issue_ID, Updater_ID, Field_Name, Old_Field_Value, New_Field_Value, Changed_At)
    SELECT NEW.Issue_ID, v_actor, f.name, f.old_v, f.new_v, v_at
    FROM (VALUES
            ('Title',        OLD.Title,              NEW.Title),
            ('Description',  OLD.Description,        NEW.Description),
            ('IssueType_ID', OLD.IssueType_ID::TEXT, NEW.IssueType_ID::TEXT),
            ('Priority_ID',  OLD.Priority_ID::TEXT,  NEW.Priority_ID::TEXT),
            ('Status_ID',    OLD.Status_ID::TEXT,    NEW.Status_ID::TEXT),
            ('Assignee_ID',  OLD.Assignee_ID::TEXT,  NEW.Assignee_ID::TEXT)
         ) AS f(name, old_v, new_v)
    WHERE f.old_v IS DISTINCT FROM f.new_v;
    RETURN NULL;
END $$;

DROP TRIGGER IF EXISTS trg_issues_audit ON ISSUES;
CREATE TRIGGER trg_issues_audit
    AFTER UPDATE ON ISSUES
    FOR EACH ROW WHEN (OLD.* IS DISTINCT FROM NEW.*)
    EXECUTE FUNCTION fn_trg_issues_audit();

-- ---------------------------------------------------------------------
-- T3  AUDIT_HISTORY is append-only (BR-05)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_trg_audit_no_change()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    RAISE EXCEPTION 'BR-05: AUDIT_HISTORY is append-only; % is not allowed', TG_OP
        USING ERRCODE = 'insufficient_privilege';
END $$;

DROP TRIGGER IF EXISTS trg_audit_no_change ON AUDIT_HISTORY;
CREATE TRIGGER trg_audit_no_change
    BEFORE UPDATE OR DELETE ON AUDIT_HISTORY
    FOR EACH ROW EXECUTE FUNCTION fn_trg_audit_no_change();

DROP TRIGGER IF EXISTS trg_audit_no_truncate ON AUDIT_HISTORY;
CREATE TRIGGER trg_audit_no_truncate
    BEFORE TRUNCATE ON AUDIT_HISTORY
    FOR EACH STATEMENT EXECUTE FUNCTION fn_trg_audit_no_change();

-- ---------------------------------------------------------------------
-- T4  ISSUE_LINKS: no dependency cycle (BR-02); a finished issue cannot get
--     an unfinished prerequisite (BR-19)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_trg_issue_links_rules()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
    v_dep_final BOOLEAN;
    v_pre_final BOOLEAN;
BEGIN
    -- two sessions adding A->B and B->A at the same moment would each see no cycle;
    -- one transaction-level lock serialises link changes (they are rare)
    PERFORM pg_advisory_xact_lock(hashtext('tracklane.issue_links'));

    IF EXISTS (
        WITH RECURSIVE chain(Issue_ID) AS (
            SELECT NEW.PreReq_Issue_ID
            UNION
            SELECT l.PreReq_Issue_ID FROM ISSUE_LINKS l JOIN chain c ON l.Issue_ID = c.Issue_ID
        )
        SELECT 1 FROM chain WHERE Issue_ID = NEW.Issue_ID
    ) THEN
        RAISE EXCEPTION 'BR-02: link % -> % would create a dependency cycle',
            NEW.Issue_ID, NEW.PreReq_Issue_ID USING ERRCODE = 'check_violation';
    END IF;

    SELECT s.Is_Final INTO v_dep_final FROM ISSUES i JOIN STATUS s ON s.Status_ID = i.Status_ID
    WHERE i.Issue_ID = NEW.Issue_ID;
    SELECT s.Is_Final INTO v_pre_final FROM ISSUES i JOIN STATUS s ON s.Status_ID = i.Status_ID
    WHERE i.Issue_ID = NEW.PreReq_Issue_ID;
    IF v_dep_final AND NOT v_pre_final THEN
        RAISE EXCEPTION 'BR-19: finished issue % cannot depend on unfinished issue %',
            NEW.Issue_ID, NEW.PreReq_Issue_ID USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS trg_issue_links_rules ON ISSUE_LINKS;
CREATE TRIGGER trg_issue_links_rules
    BEFORE INSERT OR UPDATE ON ISSUE_LINKS
    FOR EACH ROW EXECUTE FUNCTION fn_trg_issue_links_rules();

-- ---------------------------------------------------------------------
-- T5  SPRINT_ISSUES: nothing is added to or removed from a closed sprint (BR-14)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_trg_sprint_issues_open_sprint()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
    v_sprints INT[];
    v_sprint  INT;
    v_state   TEXT;
BEGIN
    IF TG_OP = 'INSERT' THEN
        v_sprints := ARRAY[NEW.Sprint_ID];
    ELSIF TG_OP = 'DELETE' THEN
        v_sprints := ARRAY[OLD.Sprint_ID];
    ELSE
        v_sprints := ARRAY[OLD.Sprint_ID, NEW.Sprint_ID];
    END IF;
    FOREACH v_sprint IN ARRAY v_sprints LOOP
        -- FOR SHARE waits for a running close of the same sprint, then sees CLOSED
        SELECT Sprint_State INTO v_state FROM SPRINTS WHERE Sprint_ID = v_sprint FOR SHARE;
        IF v_state = 'CLOSED' THEN
            RAISE EXCEPTION 'BR-14: sprint % is closed; its issues cannot change', v_sprint
                USING ERRCODE = 'check_violation';
        END IF;
    END LOOP;
    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;
    RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS trg_sprint_issues_open_sprint ON SPRINT_ISSUES;
CREATE TRIGGER trg_sprint_issues_open_sprint
    BEFORE INSERT OR UPDATE OR DELETE ON SPRINT_ISSUES
    FOR EACH ROW EXECUTE FUNCTION fn_trg_sprint_issues_open_sprint();

-- ---------------------------------------------------------------------
-- T6  SPRINT_ISSUES: history of sprint membership (BR-15), in the same shape
--     as the sample data: added = NULL -> sprint, removed = sprint -> NULL
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_trg_sprint_issues_audit()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
    v_actor INT := fn_current_actor();
    v_at    TIMESTAMP := clock_timestamp();
BEGIN
    IF TG_OP = 'UPDATE' THEN
        IF OLD.Sprint_ID = NEW.Sprint_ID AND OLD.Issue_ID = NEW.Issue_ID THEN
            RETURN NULL;                      -- only Added_At changed
        END IF;
    END IF;
    IF TG_OP IN ('DELETE', 'UPDATE') THEN
        INSERT INTO AUDIT_HISTORY (Issue_ID, Updater_ID, Field_Name, Old_Field_Value, New_Field_Value, Changed_At)
        VALUES (OLD.Issue_ID, v_actor, 'Sprint_ID', OLD.Sprint_ID::TEXT, NULL, v_at);
    END IF;
    IF TG_OP IN ('INSERT', 'UPDATE') THEN
        INSERT INTO AUDIT_HISTORY (Issue_ID, Updater_ID, Field_Name, Old_Field_Value, New_Field_Value, Changed_At)
        VALUES (NEW.Issue_ID, v_actor, 'Sprint_ID', NULL, NEW.Sprint_ID::TEXT, v_at);
    END IF;
    RETURN NULL;
END $$;

DROP TRIGGER IF EXISTS trg_sprint_issues_audit ON SPRINT_ISSUES;
CREATE TRIGGER trg_sprint_issues_audit
    AFTER INSERT OR UPDATE OR DELETE ON SPRINT_ISSUES
    FOR EACH ROW EXECUTE FUNCTION fn_trg_sprint_issues_audit();

-- ---------------------------------------------------------------------
-- T7  Members and leads belong to the project's organization (BR-17)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_trg_pm_same_org()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    IF (SELECT Organization_ID FROM USERS WHERE User_ID = NEW.User_ID)
       IS DISTINCT FROM (SELECT Organization_ID FROM PROJECTS WHERE Project_ID = NEW.Project_ID) THEN
        RAISE EXCEPTION 'BR-17: user % belongs to another organization than project %',
            NEW.User_ID, NEW.Project_ID USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS trg_pm_same_org ON PROJECT_MEMBERS;
CREATE TRIGGER trg_pm_same_org
    BEFORE INSERT OR UPDATE ON PROJECT_MEMBERS
    FOR EACH ROW EXECUTE FUNCTION fn_trg_pm_same_org();

CREATE OR REPLACE FUNCTION fn_trg_proj_same_org()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
    IF (SELECT Organization_ID FROM USERS WHERE User_ID = NEW.ProjectLead_ID)
       IS DISTINCT FROM NEW.Organization_ID THEN
        RAISE EXCEPTION 'BR-17: lead % belongs to another organization than project %',
            NEW.ProjectLead_ID, NEW.Project_ID USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS trg_proj_same_org ON PROJECTS;
CREATE TRIGGER trg_proj_same_org
    BEFORE INSERT OR UPDATE ON PROJECTS
    FOR EACH ROW EXECUTE FUNCTION fn_trg_proj_same_org();

-- ---------------------------------------------------------------------
-- T8  The lead is a Manager member of the project (BR-18), checked at COMMIT
--     so a project and its first Manager can be inserted in one transaction
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_trg_lead_is_manager()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
    v_project INT;
    v_lead    INT;
BEGIN
    IF TG_OP = 'DELETE' THEN
        v_project := OLD.Project_ID;
    ELSE
        v_project := NEW.Project_ID;
    END IF;
    SELECT ProjectLead_ID INTO v_lead FROM PROJECTS WHERE Project_ID = v_project;
    IF NOT FOUND THEN
        RETURN NULL;                          -- the project itself was deleted
    END IF;
    IF fn_member_role(v_project, v_lead) IS DISTINCT FROM 'Manager' THEN
        RAISE EXCEPTION 'BR-18: lead % of project % must be a member with the Manager role',
            v_lead, v_project USING ERRCODE = 'check_violation';
    END IF;
    RETURN NULL;
END $$;

DROP TRIGGER IF EXISTS ctg_proj_lead_is_manager ON PROJECTS;
CREATE CONSTRAINT TRIGGER ctg_proj_lead_is_manager
    AFTER INSERT OR UPDATE OF ProjectLead_ID ON PROJECTS
    DEFERRABLE INITIALLY DEFERRED
    FOR EACH ROW EXECUTE FUNCTION fn_trg_lead_is_manager();

DROP TRIGGER IF EXISTS ctg_pm_lead_is_manager ON PROJECT_MEMBERS;
CREATE CONSTRAINT TRIGGER ctg_pm_lead_is_manager
    AFTER UPDATE OR DELETE ON PROJECT_MEMBERS
    DEFERRABLE INITIALLY DEFERRED
    FOR EACH ROW EXECUTE FUNCTION fn_trg_lead_is_manager();

-- ---------------------------------------------------------------------
-- T9  Work logs and comments are written by non-Supervisor members (BR-20)
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_trg_writer_is_member()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE
    v_project INT;
    v_user    INT;
BEGIN
    IF TG_TABLE_NAME = 'work_logs' THEN       -- IF, not CASE: COMMENTS has no User_ID
        v_user := NEW.User_ID;
    ELSE
        v_user := NEW.Author_ID;
    END IF;
    SELECT Project_ID INTO v_project FROM ISSUES WHERE Issue_ID = NEW.Issue_ID;
    IF v_project IS NOT NULL THEN             -- a missing issue is reported by the foreign key
        PERFORM fn_assert_writer(v_project, v_user);
    END IF;
    RETURN NEW;
END $$;

DROP TRIGGER IF EXISTS trg_work_logs_writer ON WORK_LOGS;
CREATE TRIGGER trg_work_logs_writer
    BEFORE INSERT OR UPDATE ON WORK_LOGS
    FOR EACH ROW EXECUTE FUNCTION fn_trg_writer_is_member();

DROP TRIGGER IF EXISTS trg_comments_writer ON COMMENTS;
CREATE TRIGGER trg_comments_writer
    BEFORE INSERT OR UPDATE ON COMMENTS
    FOR EACH ROW EXECUTE FUNCTION fn_trg_writer_is_member();

COMMIT;
