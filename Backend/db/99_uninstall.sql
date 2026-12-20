-- =====================================================================
--  TrackLane backend - remove everything the backend added
--  File : db/99_uninstall.sql      Run: psql -d tracklane -f db/99_uninstall.sql
--  Drops only the triggers and routines of db/01 and db/02. The tables, data
--  and views of Phases 6 and 7 are not touched (rows written through the
--  backend stay, like any other data).
-- =====================================================================
BEGIN;
DROP TRIGGER IF EXISTS trg_issues_status_rules       ON ISSUES;
DROP TRIGGER IF EXISTS trg_issues_audit              ON ISSUES;
DROP TRIGGER IF EXISTS trg_audit_no_change           ON AUDIT_HISTORY;
DROP TRIGGER IF EXISTS trg_audit_no_truncate         ON AUDIT_HISTORY;
DROP TRIGGER IF EXISTS trg_issue_links_rules         ON ISSUE_LINKS;
DROP TRIGGER IF EXISTS trg_sprint_issues_open_sprint ON SPRINT_ISSUES;
DROP TRIGGER IF EXISTS trg_sprint_issues_audit       ON SPRINT_ISSUES;
DROP TRIGGER IF EXISTS trg_pm_same_org               ON PROJECT_MEMBERS;
DROP TRIGGER IF EXISTS trg_proj_same_org             ON PROJECTS;
DROP TRIGGER IF EXISTS ctg_proj_lead_is_manager      ON PROJECTS;
DROP TRIGGER IF EXISTS ctg_pm_lead_is_manager        ON PROJECT_MEMBERS;
DROP TRIGGER IF EXISTS trg_work_logs_writer          ON WORK_LOGS;
DROP TRIGGER IF EXISTS trg_comments_writer           ON COMMENTS;
DROP PROCEDURE IF EXISTS sp_change_issue_status(INT, INT, INT);
DROP PROCEDURE IF EXISTS sp_assign_issue(INT, INT, INT);
DROP PROCEDURE IF EXISTS sp_close_sprint(INT, INT, INT, INT);
DROP FUNCTION  IF EXISTS fn_plan_sprint(INT, INT);
DROP FUNCTION  IF EXISTS fn_trg_issues_status_rules(), fn_trg_issues_audit(), fn_trg_audit_no_change(),
                         fn_trg_issue_links_rules(), fn_trg_sprint_issues_open_sprint(), fn_trg_sprint_issues_audit(),
                         fn_trg_pm_same_org(), fn_trg_proj_same_org(), fn_trg_lead_is_manager(), fn_trg_writer_is_member();
DROP FUNCTION  IF EXISTS fn_assert_writer(INT, INT), fn_member_role(INT, INT), fn_current_actor(INT);
COMMIT;
