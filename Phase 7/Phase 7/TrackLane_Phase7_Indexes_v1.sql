-- =====================================================================
--  TrackLane  -  Phase 7: Indexes
--  File : TrackLane_Phase7_Indexes_v1.sql
--  DBMS : PostgreSQL 13 or later (tested on PostgreSQL 16)
--  Group: TrackLane - Rana Muhammad Hamza (BCSF25M015), Muhammad Dawood Saleh Khan (BCSF25M038)
--  Run after the Phase 6 v2 scripts. PostgreSQL does not index foreign key
--  columns by itself; these are the three indexes the reports need. The EXPLAIN
--  evidence (before/after on a 100,000-row copy) is in the Phase 7 document.
-- =====================================================================

-- idx_issues_project_status  [NFR-01]
-- Listing the issues of one project in one status is the most common board query. PostgreSQL creates no index on foreign key columns, so ISSUES.Project_ID and Status_ID have none.
CREATE INDEX idx_issues_project_status ON ISSUES (Project_ID, Status_ID);

-- idx_work_logs_issue_date  [NFR-02]
-- The sprint summary adds up the work logs of the sprint's issues inside the sprint dates. WORK_LOGS.Issue_ID has no index, so every sprint report scans the whole table. The INCLUDE columns let the report be answered from the index alone.
CREATE INDEX idx_work_logs_issue_date ON WORK_LOGS (Issue_ID, Work_Date) INCLUDE (User_ID, MinutesSpent);

-- idx_audit_history_issue_changed  [FR-28, NFR-10]
-- The history of one issue in time order is read constantly and AUDIT_HISTORY is the fastest growing table (NFR-10: one million rows). The index finds the rows of one issue already sorted.
CREATE INDEX idx_audit_history_issue_changed ON AUDIT_HISTORY (Issue_ID, Changed_At);

ANALYZE;
