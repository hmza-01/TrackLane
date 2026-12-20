// The data the page needs, read live from the database in ONE query.
// It is the same query as Frontend/export_data.sql, so the page receives exactly
// the shape it already knows (window.TL_DATA). The reports are the Phase 7 views,
// read as they are: the backend does not recalculate anything.
const SNAPSHOT_SQL = `
SELECT json_build_object(
  'exported_at',        to_char(now(), 'YYYY-MM-DD HH24:MI'),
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
)::text AS data`;

// READ ONLY + REPEATABLE READ: all 25 parts come from one consistent snapshot,
// so a report never mixes data from before and after somebody else's change.
async function loadSnapshot(pool) {
  const client = await pool.connect();
  try {
    await client.query('BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY');
    const { rows } = await client.query(SNAPSHOT_SQL);
    await client.query('COMMIT');
    return rows[0].data; // JSON text, sent as it is
  } catch (err) {
    await client.query('ROLLBACK').catch(() => {});
    throw err;
  } finally {
    client.release();
  }
}

module.exports = { loadSnapshot };
