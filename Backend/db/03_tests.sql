-- =====================================================================
--  TrackLane backend - tests of the triggers and procedures
--  File : db/03_tests.sql      Run: npm run db:test   (or psql -f db/03_tests.sql)
--
--  Every test runs in its own sub-transaction and is undone, so the data is
--  unchanged afterwards (only sequences advance). Plain SQL, no psql commands.
--  Sample-data facts: project 1 (WEB): manager 3, developers 4 5 6 8, QA 7,
--  supervisor 1. Issue 2 is To Do and assigned to 8. Issue 36 depends on 7,
--  7 on 12. Sprint 4 is CLOSED; sprint 5 is OPEN with 6 issues, 4 unfinished.
--  User 9 is in organization 1 but not in project 1; user 23 is in organization 2.
-- =====================================================================

CREATE TEMP TABLE t_result (seq SERIAL, test_id TEXT, what TEXT, expect TEXT, result TEXT, detail TEXT);

CREATE FUNCTION pg_temp.t(p_id TEXT, p_what TEXT, p_stmts TEXT[], p_fragment TEXT,
                          p_check TEXT DEFAULT NULL, p_expected TEXT DEFAULT NULL)
RETURNS VOID LANGUAGE plpgsql AS $$
DECLARE s TEXT; v TEXT; v_msg TEXT; v_res TEXT; v_det TEXT;
BEGIN
    BEGIN
        FOREACH s IN ARRAY p_stmts LOOP EXECUTE s; END LOOP;
        SET CONSTRAINTS ALL IMMEDIATE;               -- run deferred BR-18 checks now
        IF p_check IS NOT NULL THEN EXECUTE p_check INTO v; END IF;
        RAISE EXCEPTION '__accepted__';              -- always undo
    EXCEPTION WHEN OTHERS THEN v_msg := SQLERRM;
    END;
    IF v_msg = '__accepted__' THEN
        IF p_fragment IS NOT NULL THEN v_res := 'FAIL'; v_det := 'was accepted';
        ELSIF p_check IS NOT NULL THEN
            v_res := CASE WHEN v IS NOT DISTINCT FROM p_expected THEN 'PASS' ELSE 'FAIL' END;
            v_det := 'accepted; check = ' || COALESCE(v, 'NULL');
        ELSE v_res := 'PASS'; v_det := 'accepted';
        END IF;
    ELSE
        v_res := CASE WHEN p_fragment IS NOT NULL AND v_msg LIKE '%' || p_fragment || '%' THEN 'PASS' ELSE 'FAIL' END;
        v_det := left(v_msg, 100);
    END IF;
    INSERT INTO t_result (test_id, what, expect, result, detail)
    VALUES (p_id, p_what, CASE WHEN p_fragment IS NULL THEN 'allowed' ELSE 'refused' END, v_res, v_det);
END $$;

SELECT pg_temp.t('B-01', 'To Do -> Done by UPDATE (BR-01)',
  ARRAY['SELECT set_config(''tracklane.current_user_id'', ''8'', true)', 'UPDATE ISSUES SET Status_ID = 6 WHERE Issue_ID = 2'], 'BR-01');
SELECT pg_temp.t('B-02', 'To Do -> In Progress is recorded with the actor (BR-04)',
  ARRAY['SELECT set_config(''tracklane.current_user_id'', ''8'', true)', 'UPDATE ISSUES SET Status_ID = 2 WHERE Issue_ID = 2'], NULL,
  'SELECT Updater_ID || '' '' || Old_Field_Value || ''->'' || New_Field_Value FROM AUDIT_HISTORY WHERE Issue_ID = 2 AND Changed_At >= now()', '8 1->2');
SELECT pg_temp.t('B-03', 'three fields in one UPDATE give three history rows',
  ARRAY['SELECT set_config(''tracklane.current_user_id'', ''3'', true)', 'UPDATE ISSUES SET Title = ''x'', Priority_ID = 4, Assignee_ID = 5 WHERE Issue_ID = 2'], NULL,
  'SELECT count(*)::TEXT FROM AUDIT_HISTORY WHERE Issue_ID = 2 AND Changed_At >= now()', '3');
SELECT pg_temp.t('B-04', 'an UPDATE that changes nothing writes no history',
  ARRAY['SELECT set_config(''tracklane.current_user_id'', ''3'', true)', 'UPDATE ISSUES SET Title = Title WHERE Issue_ID = 2'], NULL,
  'SELECT count(*)::TEXT FROM AUDIT_HISTORY WHERE Changed_At >= now()', '0');
SELECT pg_temp.t('B-05', 'a tracked change without an acting user',
  ARRAY['UPDATE ISSUES SET Priority_ID = 4 WHERE Issue_ID = 2'], 'no acting user');
SELECT pg_temp.t('B-06', 'Testing -> Done while a prerequisite is To Do (BR-19)',
  ARRAY['SELECT set_config(''tracklane.current_user_id'', ''3'', true)', 'INSERT INTO ISSUE_LINKS VALUES (107, 2)', 'UPDATE ISSUES SET Status_ID = 6 WHERE Issue_ID = 107'], 'BR-19');
SELECT pg_temp.t('B-07', 'UPDATE of a history row (BR-05)',
  ARRAY['UPDATE AUDIT_HISTORY SET New_Field_Value = ''x'' WHERE Audit_ID = 1'], 'BR-05');
SELECT pg_temp.t('B-08', 'DELETE of a history row (BR-05)',
  ARRAY['DELETE FROM AUDIT_HISTORY WHERE Audit_ID = 1'], 'BR-05');
SELECT pg_temp.t('B-09', 'TRUNCATE of the history (BR-05)',
  ARRAY['TRUNCATE AUDIT_HISTORY'], 'BR-05');
SELECT pg_temp.t('B-10', 'cycle through the chain 36 -> 7 -> 12 (BR-02)',
  ARRAY['INSERT INTO ISSUE_LINKS VALUES (12, 36)'], 'BR-02');
SELECT pg_temp.t('B-11', 'a harmless dependency is accepted',
  ARRAY['INSERT INTO ISSUE_LINKS VALUES (36, 2)'], NULL);
SELECT pg_temp.t('B-12', 'a Done issue gets an unfinished prerequisite (BR-19)',
  ARRAY['INSERT INTO ISSUE_LINKS VALUES (7, 2)'], 'BR-19');
SELECT pg_temp.t('B-13', 'add an issue to closed sprint 4 (BR-14)',
  ARRAY['SELECT set_config(''tracklane.current_user_id'', ''3'', true)', 'INSERT INTO SPRINT_ISSUES (Sprint_ID, Issue_ID, Project_ID) VALUES (4, 36, 1)'], 'BR-14');
SELECT pg_temp.t('B-14', 'add to open sprint 5 is recorded NULL -> 5 (BR-15)',
  ARRAY['SELECT set_config(''tracklane.current_user_id'', ''3'', true)', 'INSERT INTO SPRINT_ISSUES (Sprint_ID, Issue_ID, Project_ID) VALUES (5, 36, 1)'], NULL,
  'SELECT COALESCE(Old_Field_Value, ''NULL'') || ''->'' || New_Field_Value FROM AUDIT_HISTORY WHERE Issue_ID = 36 AND Changed_At >= now()', 'NULL->5');
SELECT pg_temp.t('B-15', 'user 23 of another organization joins project 1 (BR-17)',
  ARRAY['INSERT INTO PROJECT_MEMBERS VALUES (1, 23, 2)'], 'BR-17');
SELECT pg_temp.t('B-16', 'lead 9 is not a member of project 1 (BR-18, at commit)',
  ARRAY['UPDATE PROJECTS SET ProjectLead_ID = 9 WHERE Project_ID = 1'], 'BR-18');
SELECT pg_temp.t('B-17', 'Supervisor 1 logs work (BR-20)',
  ARRAY['INSERT INTO WORK_LOGS (Issue_ID, User_ID, MinutesSpent) VALUES (2, 1, 30)'], 'BR-20');
SELECT pg_temp.t('B-18', 'non-member 9 comments (BR-20)',
  ARRAY['INSERT INTO COMMENTS (Issue_ID, Author_ID, Description) VALUES (2, 9, ''hi'')'], 'BR-20');
SELECT pg_temp.t('B-19', 'developer 4 logs 30 minutes',
  ARRAY['INSERT INTO WORK_LOGS (Issue_ID, User_ID, MinutesSpent) VALUES (2, 4, 30)'], NULL);
SELECT pg_temp.t('B-20', 'sp_change_issue_status To Do -> Done (same answer as UPDATE)',
  ARRAY['CALL sp_change_issue_status(8, 2, 6)'], 'BR-01');
SELECT pg_temp.t('B-21', 'sp_change_issue_status by Supervisor 1',
  ARRAY['CALL sp_change_issue_status(1, 2, 2)'], 'BR-20');
SELECT pg_temp.t('B-22', 'sp_assign_issue: manager 3 reassigns 8 -> 4',
  ARRAY['CALL sp_assign_issue(3, 2, 4)'], NULL,
  'SELECT Updater_ID || '' '' || Old_Field_Value || ''->'' || New_Field_Value FROM AUDIT_HISTORY WHERE Issue_ID = 2 AND Field_Name = ''Assignee_ID'' AND Changed_At >= now()', '3 8->4');
SELECT pg_temp.t('B-23', 'sp_assign_issue: developer 5 assigns to developer 6',
  ARRAY['CALL sp_assign_issue(5, 2, 6)'], 'only a Manager');
SELECT pg_temp.t('B-24', 'sp_assign_issue: assignee 23 is not a member (Phase 6 FK)',
  ARRAY['CALL sp_assign_issue(3, 2, 23)'], 'fk_issues_assignee_member');
SELECT pg_temp.t('B-25', 'fn_plan_sprint + sp_close_sprint: 4 carried, sprint 5 keeps 6, CLOSED',
  ARRAY[$q$DO $b$ DECLARE n INT; c INT; BEGIN
            n := fn_plan_sprint(3, 1);
            CALL sp_close_sprint(3, 5, n, c); END $b$$q$], NULL,
  $q$SELECT (SELECT count(*) FROM SPRINT_ISSUES si JOIN SPRINTS s USING (Sprint_ID) WHERE s.Project_ID = 1 AND s.Sprint_Name = 'Sprint 6')
         || ' carried, ' || (SELECT count(*) FROM SPRINT_ISSUES WHERE Sprint_ID = 5) || ' kept, '
         || (SELECT Sprint_State FROM SPRINTS WHERE Sprint_ID = 5)$q$,
  '4 carried, 6 kept, CLOSED');
SELECT pg_temp.t('B-26', 'sp_close_sprint on closed sprint 4',
  ARRAY['CALL sp_close_sprint(3, 4, NULL, NULL)'], 'already closed');
SELECT pg_temp.t('B-27', 'sp_close_sprint by developer 4',
  ARRAY['CALL sp_close_sprint(4, 5, NULL, NULL)'], 'only a Manager');
SELECT pg_temp.t('B-28', 'fn_plan_sprint by developer 4',
  ARRAY['SELECT fn_plan_sprint(4, 1)'], 'only a Manager');

SELECT test_id, what, expect, result, detail FROM t_result ORDER BY seq;
