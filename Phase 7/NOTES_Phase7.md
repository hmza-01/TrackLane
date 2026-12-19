# Phase 7 pack: what it is and what you still do

Put the `Phase 7/` folder in the repo root. Built on **Phase 6 v2** (the updated pack), so push that first.

## Verified before handing over
- Fresh database: Phase 6 v2 DDL -> data -> Phase 7 Views -> Queries -> Indexes, `ON_ERROR_STOP=1`, no errors.
- Phase 6 `Verify_v2` still returns 0 on all 18 rows with the Phase 7 objects present.
- All sample results in the document come from the real run. EXPLAIN evidence from a 100,200-issue copy (PostgreSQL 16).

## Counts vs the course checklist
23 queries (min 20) | 6 JOIN, 4 with outer join (min 5) | 3 GROUP BY/HAVING | 3 subqueries, 2 correlated | 4 window/CTE, 2 recursive | 3 set operations | 8 views, 2 security (min 3) | 3 indexes with before/after (min 2).

## Before you push
1. Run the scripts on YOUR machine in this order: Phase 6 DDL v2, SampleData v2, Verify v2, then Phase 7 Views, Queries, Indexes. Take screenshots (course asks for evidence).
2. Reproduce the index evidence: create a copy DB, run Phase 6 DDL + data, `TrackLane_Phase7_ScaleTest_v1.sql`, then `TrackLane_Phase7_IndexEvidence_v1.sql`. Your times will differ from mine; the plan shapes and buffer counts should match. If they differ, paste your own output over Section 4 (it is your evidence).
3. Header says Phase lead = Dawood. The Phase 2 plan gave queries/views to Hamza and indexes to you; change the header to what is true.
4. Export PDF (`TrackLane_Phase7_v1.pdf`), add the AI-log entry:
   > Claude | "make Phase 7 from the updated phases" | Designed 23 queries, 8 views, 3 indexes, scale-test generator; ran them on PostgreSQL and produced the document | (write what YOU reviewed/changed)

## Suggested commits (your identity)
```
git add "Phase 7/TrackLane_Phase7_Views_v1.sql" "Phase 7/TrackLane_Phase7_Queries_v1.sql"
git commit -m "Phase 7: 8 views and 23 queries"
git add "Phase 7/TrackLane_Phase7_Indexes_v1.sql" "Phase 7/TrackLane_Phase7_ScaleTest_v1.sql" "Phase 7/TrackLane_Phase7_IndexEvidence_v1.sql"
git commit -m "Phase 7: three indexes with EXPLAIN evidence on a 100k-row copy"
git add "Phase 7/TrackLane_Phase7_v1.md" "Phase 7/TrackLane_Phase7_v1.pdf"
git commit -m "Phase 7 document and traceability update"
```

## Viva: be ready to explain
- Q01: why LEFT JOIN, and why `COUNT(i.Issue_ID)` (not `COUNT(*)`) shows 0 for idle members.
- Q10 vs Q12: what makes a subquery correlated.
- Q15/Q16: the recursive CTE, the `path` array and why it stops on cycles; why Q16 says Done is 4 moves away.
- `v_sprint_issue_status`: why a closed sprint is judged at its end date and what E9 (reopened issue) would break otherwise.
- Indexes: why PostgreSQL does not index foreign keys; column order `(Project_ID, Status_ID)`; what `INCLUDE` and "Index Only Scan, Heap Fetches 0" mean; why index 1 gains only ~3x (2% of rows match) while index 3 gains ~177x; why the demo database ignores the indexes.
- Be honest about limits: To Do time is not measurable (creation is not a history row); Q07/Q13 thresholds and project filters were chosen to keep samples short.
