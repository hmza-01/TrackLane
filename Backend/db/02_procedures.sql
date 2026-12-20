-- =====================================================================
--  TrackLane backend - stored procedures and functions
--  File : db/02_procedures.sql      (run after db/01_triggers.sql)
--
--  The backend calls these with parameters ($1, $2, ...), never by gluing
--  values into SQL text. A routine does NOT repeat the rules of the triggers;
--  it adds what a trigger cannot know: who the caller is, whether that role may
--  do the job, and which row must be locked first (no lost update).
--
--   sp_change_issue_status(actor, issue, status)          board drag-and-drop
--   sp_assign_issue(actor, issue, assignee or NULL)       assignee drop-down
--   sp_close_sprint(actor, sprint, next or NULL, INOUT n) close a sprint, carry unfinished issues
--   fn_plan_sprint(actor, project) -> Sprint_ID           plan the next two-week sprint
-- =====================================================================

BEGIN;

-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_change_issue_status(
    p_actor INT, p_issue INT, p_new_status INT)
LANGUAGE plpgsql AS $$
DECLARE
    v_actor   INT := fn_current_actor(p_actor);
    v_project INT;
BEGIN
    SELECT Project_ID INTO v_project FROM ISSUES WHERE Issue_ID = p_issue FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'issue % does not exist', p_issue USING ERRCODE = 'no_data_found';
    END IF;
    PERFORM fn_assert_writer(v_project, v_actor);
    PERFORM set_config('tracklane.current_user_id', v_actor::TEXT, true);
    UPDATE ISSUES SET Status_ID = p_new_status WHERE Issue_ID = p_issue;   -- T1 checks, T2 records
END $$;

-- ---------------------------------------------------------------------
-- A Manager may assign anybody of the project, or unassign. A Developer or
-- QA Tester may only take an issue himself or give it back. BR-03 (assignee is
-- a member of the project) is the composite foreign key of Phase 6.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_assign_issue(
    p_actor INT, p_issue INT, p_assignee INT)
LANGUAGE plpgsql AS $$
DECLARE
    v_actor   INT := fn_current_actor(p_actor);
    v_project INT;
    v_current INT;
    v_role    TEXT;
BEGIN
    SELECT Project_ID, Assignee_ID INTO v_project, v_current
    FROM ISSUES WHERE Issue_ID = p_issue FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'issue % does not exist', p_issue USING ERRCODE = 'no_data_found';
    END IF;
    v_role := fn_assert_writer(v_project, v_actor);
    IF v_role <> 'Manager'
       AND NOT (p_assignee = v_actor OR (p_assignee IS NULL AND v_current = v_actor)) THEN
        RAISE EXCEPTION 'FR-08: only a Manager may assign issue % to another member; you may take it yourself',
            p_issue USING ERRCODE = 'insufficient_privilege';
    END IF;
    PERFORM set_config('tracklane.current_user_id', v_actor::TEXT, true);
    UPDATE ISSUES SET Assignee_ID = p_assignee WHERE Issue_ID = p_issue;
END $$;

-- ---------------------------------------------------------------------
-- Scenario S13: close a sprint. Manager of the project only. The closed sprint
-- keeps all its rows (its figures stay true); every unfinished issue is also
-- added to the next sprint (T6 writes one history row each). Everything runs in
-- the caller's transaction: if any step fails, nothing of it remains.
-- ---------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE sp_close_sprint(
    p_actor INT, p_sprint INT, p_next_sprint INT, INOUT p_carried INT DEFAULT NULL)
LANGUAGE plpgsql AS $$
DECLARE
    v_actor  INT := fn_current_actor(p_actor);
    v_sprint SPRINTS%ROWTYPE;
    v_next   SPRINTS%ROWTYPE;
BEGIN
    SELECT * INTO v_sprint FROM SPRINTS WHERE Sprint_ID = p_sprint FOR UPDATE;   -- a second close waits here
    IF NOT FOUND THEN
        RAISE EXCEPTION 'sprint % does not exist', p_sprint USING ERRCODE = 'no_data_found';
    END IF;
    IF fn_member_role(v_sprint.Project_ID, v_actor) IS DISTINCT FROM 'Manager' THEN
        RAISE EXCEPTION 'FR-20: only a Manager of the project may close a sprint'
            USING ERRCODE = 'insufficient_privilege';
    END IF;
    IF v_sprint.Sprint_State = 'CLOSED' THEN
        RAISE EXCEPTION 'sprint "%" is already closed', v_sprint.Sprint_Name USING ERRCODE = 'check_violation';
    END IF;
    IF p_next_sprint IS NOT NULL THEN
        SELECT * INTO v_next FROM SPRINTS WHERE Sprint_ID = p_next_sprint FOR UPDATE;
        IF NOT FOUND OR v_next.Project_ID <> v_sprint.Project_ID OR v_next.Sprint_State <> 'OPEN'
           OR v_next.Start_Date <= v_sprint.End_Date THEN
            RAISE EXCEPTION 'FR-21: sprint % is not an open later sprint of the same project', p_next_sprint
                USING ERRCODE = 'check_violation';
        END IF;
    END IF;

    PERFORM set_config('tracklane.current_user_id', v_actor::TEXT, true);
    p_carried := 0;
    IF p_next_sprint IS NOT NULL THEN
        INSERT INTO SPRINT_ISSUES (Sprint_ID, Issue_ID, Project_ID, Added_At)
        SELECT p_next_sprint, si.Issue_ID, si.Project_ID, clock_timestamp()
        FROM SPRINT_ISSUES si
        JOIN ISSUES i ON i.Issue_ID = si.Issue_ID
        JOIN STATUS s ON s.Status_ID = i.Status_ID
        WHERE si.Sprint_ID = p_sprint AND NOT s.Is_Final
        ON CONFLICT (Sprint_ID, Issue_ID) DO NOTHING;
        GET DIAGNOSTICS p_carried = ROW_COUNT;
    END IF;
    UPDATE SPRINTS SET Sprint_State = 'CLOSED' WHERE Sprint_ID = p_sprint;
END $$;

-- ---------------------------------------------------------------------
-- Plan the next sprint of a project: "Sprint <n+1>", starting the day after the
-- project's last sprint ends, two weeks long. Manager only. The EXCLUDE
-- constraint of Phase 6 still guards against overlaps.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_plan_sprint(p_actor INT, p_project INT)
RETURNS INT LANGUAGE plpgsql AS $$
DECLARE
    v_actor INT := fn_current_actor(p_actor);
    v_count INT;
    v_last  DATE;
    v_id    INT;
BEGIN
    IF fn_member_role(p_project, v_actor) IS DISTINCT FROM 'Manager' THEN
        RAISE EXCEPTION 'FR-19: only a Manager of the project may plan a sprint'
            USING ERRCODE = 'insufficient_privilege';
    END IF;
    -- lock the project row so two managers planning at once get consecutive sprints
    PERFORM 1 FROM PROJECTS WHERE Project_ID = p_project FOR UPDATE;
    SELECT count(*), max(End_Date) INTO v_count, v_last FROM SPRINTS WHERE Project_ID = p_project;
    v_last := COALESCE(v_last, CURRENT_DATE - 1);
    INSERT INTO SPRINTS (Project_ID, Sprint_Name, Start_Date, End_Date)
    VALUES (p_project, 'Sprint ' || (v_count + 1), v_last + 1, v_last + 14)
    RETURNING Sprint_ID INTO v_id;
    RETURN v_id;
END $$;

COMMIT;

-- Confirmation
SELECT p.proname AS routine, CASE p.prokind WHEN 'p' THEN 'procedure' ELSE 'function' END AS kind
FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public' AND p.proname IN ('sp_change_issue_status', 'sp_assign_issue', 'sp_close_sprint', 'fn_plan_sprint')
ORDER BY 1;
