-- =====================================================================
--  TrackLane frontend: export the database to data.js
--  Run (any role that can read the tables and views, e.g. tl_owner):
--      psql -d tracklane -f export_data.sql
--  It writes data.js next to where you run it.  index.html loads data.js with a
--  plain <script> tag, so the page works from a double-click (no web server).
--  The seven report/overview lists are the Phase 7 VIEWS, read as they are, so the
--  reports on screen are the results of your own queries, not recalculated in JavaScript.
-- =====================================================================
\pset format unaligned
\pset tuples_only on
\o data.js
SELECT 'window.TL_DATA = ' || json_build_object(
  'exported_at', to_char(now(), 'YYYY-MM-DD HH24:MI'),
  'organizations',      (SELECT json_agg(t ORDER BY organization_id) FROM organizations t),
  'users',              (SELECT json_agg(t ORDER BY user_id) FROM users t),
  'roles',              (SELECT json_agg(t ORDER BY role_id) FROM roles t),
  'projects',           (SELECT json_agg(t ORDER BY project_id) FROM projects t),
  'project_members',    (SELECT json_agg(t ORDER BY project_id, user_id) FROM project_members t),
  'issue_type',         (SELECT json_agg(t ORDER BY issuetype_id) FROM issue_type t),
  'priority',           (SELECT json_agg(t ORDER BY priority_id) FROM priority t),
  'status',             (SELECT json_agg(t ORDER BY status_id) FROM status t),
  'status_transitions', (SELECT json_agg(t) FROM status_transitions t),
  'labels',             (SELECT json_agg(t ORDER BY label_id) FROM labels t),
  'issue_labels',       (SELECT json_agg(t) FROM issue_labels t),
  'boards',             (SELECT json_agg(t ORDER BY board_id) FROM boards t),
  'board_columns',      (SELECT json_agg(t ORDER BY board_id, position) FROM board_columns t),
  'issues',             (SELECT json_agg(t ORDER BY issue_id) FROM issues t),
  'sprints',            (SELECT json_agg(t ORDER BY sprint_id) FROM sprints t),
  'sprint_issues',      (SELECT json_agg(t) FROM sprint_issues t),
  'issue_links',        (SELECT json_agg(t) FROM issue_links t),
  'comments',           (SELECT json_agg(t ORDER BY comment_id) FROM comments t),
  'work_logs',          (SELECT json_agg(t ORDER BY worklog_id) FROM work_logs t),
  'audit_history',      (SELECT json_agg(t ORDER BY audit_id) FROM audit_history t),
  'v_issue_overview',   (SELECT json_agg(t ORDER BY issue_id) FROM v_issue_overview t),
  'v_sprint_summary',   (SELECT json_agg(t ORDER BY sprint_id) FROM v_sprint_summary t),
  'v_work_division',    (SELECT json_agg(t ORDER BY project_id, user_id) FROM v_work_division t),
  'v_blocked_issues',   (SELECT json_agg(t ORDER BY blocked_issue_id) FROM v_blocked_issues t)
)::text || ';';
\o
