/*
Purpose: Test whether candidate indexes change the actual co-occurrence query plan or timing.
Frontend/workload: Topic related terms; /api/topic; queries.py::make_sql("related").
Run the WHOLE file in MySQL Workbench. Each condition returns its actual rows and plan.
The final SELECT compares one warm run per condition, including client result-transfer overhead.
For six alternating repetitions, median times and full-result equality checks, run:
    .venv/bin/python 05_Index_Performance_Analysis/run_comparisons.py --group 05
Only temporary tables and session settings are changed. No indexes are created/dropped here.
Required candidates are declared INVISIBLE in 03_Database_Design/schema.sql.
The summary checks row counts only; use the Python runner to check every row and ordering.
*/
USE hn_explorer;
SET @previous_optimizer_switch = @@SESSION.optimizer_switch;
DROP TEMPORARY TABLE IF EXISTS comparison_results;
CREATE TEMPORARY TABLE comparison_results (
    case_name VARCHAR(180), variant VARCHAR(120), elapsed_ms DECIMAL(14,3), rows_returned BIGINT, matched_items BIGINT
);

-- BEGIN SETUP
SET @window_end = (SELECT DATE_ADD(DATE(MAX(created_at)), INTERVAL 1 DAY) FROM COMMENTS WHERE context_only=0);
SET @term_id=(SELECT term_id FROM TERMS WHERE normalized_text='claude code');
-- END SETUP

-- CASE: Claude Code co-occurrence over 7 days
-- BEGIN SETUP
SET @window_start=DATE_SUB(@window_end, INTERVAL 7 DAY);
-- END SETUP

-- VARIANT: Optimizer candidates off
-- INVISIBLE: off
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
WITH m AS (
SELECT 'comment' AS kind, d.comment_id AS doc_id, d.story_id, d.created_at
FROM COMMENTS d
JOIN COMMENT_TERMS l_q ON l_q.comment_id = d.comment_id
    AND l_q.term_id = @term_id
WHERE d.context_only = 0
    AND d.created_at >= @window_start
    AND d.created_at < @window_end
),

neighbors AS (
SELECT l.term_id, COUNT(*) AS n
FROM m
JOIN COMMENT_TERMS l ON m.kind = 'comment'
    AND l.comment_id = m.doc_id
GROUP BY l.term_id
)

SELECT t.normalized_text AS term, SUM(n) AS shared_docs
FROM neighbors
JOIN TERMS t USING (term_id)
WHERE t.displayable
    AND t.normalized_text NOT IN ('','claude','claude code','code')
GROUP BY t.term_id, t.normalized_text
ORDER BY shared_docs DESC, term
LIMIT 12;
SET @query_started = NOW(6);
-- BEGIN QUERY
WITH m AS (
SELECT 'comment' AS kind, d.comment_id AS doc_id, d.story_id, d.created_at
FROM COMMENTS d
JOIN COMMENT_TERMS l_q ON l_q.comment_id = d.comment_id
    AND l_q.term_id = @term_id
WHERE d.context_only = 0
    AND d.created_at >= @window_start
    AND d.created_at < @window_end
),

neighbors AS (
SELECT l.term_id, COUNT(*) AS n
FROM m
JOIN COMMENT_TERMS l ON m.kind = 'comment'
    AND l.comment_id = m.doc_id
GROUP BY l.term_id
)

SELECT t.normalized_text AS term, SUM(n) AS shared_docs
FROM neighbors
JOIN TERMS t USING (term_id)
WHERE t.displayable
    AND t.normalized_text NOT IN ('','claude','claude code','code')
GROUP BY t.term_id, t.normalized_text
ORDER BY shared_docs DESC, term
LIMIT 12;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
WITH m AS (
SELECT 'comment' AS kind, d.comment_id AS doc_id, d.story_id, d.created_at
FROM COMMENTS d
JOIN COMMENT_TERMS l_q ON l_q.comment_id = d.comment_id
    AND l_q.term_id = @term_id
WHERE d.context_only = 0
    AND d.created_at >= @window_start
    AND d.created_at < @window_end
),

neighbors AS (
SELECT l.term_id, COUNT(*) AS n
FROM m
JOIN COMMENT_TERMS l ON m.kind = 'comment'
    AND l.comment_id = m.doc_id
GROUP BY l.term_id
)

SELECT t.normalized_text AS term, SUM(n) AS shared_docs
FROM neighbors
JOIN TERMS t USING (term_id)
WHERE t.displayable
    AND t.normalized_text NOT IN ('','claude','claude code','code')
GROUP BY t.term_id, t.normalized_text
ORDER BY shared_docs DESC, term
LIMIT 12
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('Claude Code co-occurrence over 7 days', 'Optimizer candidates off', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Optimizer candidates on
-- INVISIBLE: on
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
WITH m AS (
SELECT 'comment' AS kind, d.comment_id AS doc_id, d.story_id, d.created_at
FROM COMMENTS d
JOIN COMMENT_TERMS l_q ON l_q.comment_id = d.comment_id
    AND l_q.term_id = @term_id
WHERE d.context_only = 0
    AND d.created_at >= @window_start
    AND d.created_at < @window_end
),

neighbors AS (
SELECT l.term_id, COUNT(*) AS n
FROM m
JOIN COMMENT_TERMS l ON m.kind = 'comment'
    AND l.comment_id = m.doc_id
GROUP BY l.term_id
)

SELECT t.normalized_text AS term, SUM(n) AS shared_docs
FROM neighbors
JOIN TERMS t USING (term_id)
WHERE t.displayable
    AND t.normalized_text NOT IN ('','claude','claude code','code')
GROUP BY t.term_id, t.normalized_text
ORDER BY shared_docs DESC, term
LIMIT 12;
SET @query_started = NOW(6);
-- BEGIN QUERY
WITH m AS (
SELECT 'comment' AS kind, d.comment_id AS doc_id, d.story_id, d.created_at
FROM COMMENTS d
JOIN COMMENT_TERMS l_q ON l_q.comment_id = d.comment_id
    AND l_q.term_id = @term_id
WHERE d.context_only = 0
    AND d.created_at >= @window_start
    AND d.created_at < @window_end
),

neighbors AS (
SELECT l.term_id, COUNT(*) AS n
FROM m
JOIN COMMENT_TERMS l ON m.kind = 'comment'
    AND l.comment_id = m.doc_id
GROUP BY l.term_id
)

SELECT t.normalized_text AS term, SUM(n) AS shared_docs
FROM neighbors
JOIN TERMS t USING (term_id)
WHERE t.displayable
    AND t.normalized_text NOT IN ('','claude','claude code','code')
GROUP BY t.term_id, t.normalized_text
ORDER BY shared_docs DESC, term
LIMIT 12;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
WITH m AS (
SELECT 'comment' AS kind, d.comment_id AS doc_id, d.story_id, d.created_at
FROM COMMENTS d
JOIN COMMENT_TERMS l_q ON l_q.comment_id = d.comment_id
    AND l_q.term_id = @term_id
WHERE d.context_only = 0
    AND d.created_at >= @window_start
    AND d.created_at < @window_end
),

neighbors AS (
SELECT l.term_id, COUNT(*) AS n
FROM m
JOIN COMMENT_TERMS l ON m.kind = 'comment'
    AND l.comment_id = m.doc_id
GROUP BY l.term_id
)

SELECT t.normalized_text AS term, SUM(n) AS shared_docs
FROM neighbors
JOIN TERMS t USING (term_id)
WHERE t.displayable
    AND t.normalized_text NOT IN ('','claude','claude code','code')
GROUP BY t.term_id, t.normalized_text
ORDER BY shared_docs DESC, term
LIMIT 12
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('Claude Code co-occurrence over 7 days', 'Optimizer candidates on', @elapsed_ms, @returned_rows, @matched_items);

-- CASE: Claude Code co-occurrence over 30 days
-- BEGIN SETUP
SET @window_start=DATE_SUB(@window_end, INTERVAL 30 DAY);
-- END SETUP

-- VARIANT: Optimizer candidates off
-- INVISIBLE: off
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
WITH m AS (
SELECT 'comment' AS kind, d.comment_id AS doc_id, d.story_id, d.created_at
FROM COMMENTS d
JOIN COMMENT_TERMS l_q ON l_q.comment_id = d.comment_id
    AND l_q.term_id = @term_id
WHERE d.context_only = 0
    AND d.created_at >= @window_start
    AND d.created_at < @window_end
),

neighbors AS (
SELECT l.term_id, COUNT(*) AS n
FROM m
JOIN COMMENT_TERMS l ON m.kind = 'comment'
    AND l.comment_id = m.doc_id
GROUP BY l.term_id
)

SELECT t.normalized_text AS term, SUM(n) AS shared_docs
FROM neighbors
JOIN TERMS t USING (term_id)
WHERE t.displayable
    AND t.normalized_text NOT IN ('','claude','claude code','code')
GROUP BY t.term_id, t.normalized_text
ORDER BY shared_docs DESC, term
LIMIT 12;
SET @query_started = NOW(6);
-- BEGIN QUERY
WITH m AS (
SELECT 'comment' AS kind, d.comment_id AS doc_id, d.story_id, d.created_at
FROM COMMENTS d
JOIN COMMENT_TERMS l_q ON l_q.comment_id = d.comment_id
    AND l_q.term_id = @term_id
WHERE d.context_only = 0
    AND d.created_at >= @window_start
    AND d.created_at < @window_end
),

neighbors AS (
SELECT l.term_id, COUNT(*) AS n
FROM m
JOIN COMMENT_TERMS l ON m.kind = 'comment'
    AND l.comment_id = m.doc_id
GROUP BY l.term_id
)

SELECT t.normalized_text AS term, SUM(n) AS shared_docs
FROM neighbors
JOIN TERMS t USING (term_id)
WHERE t.displayable
    AND t.normalized_text NOT IN ('','claude','claude code','code')
GROUP BY t.term_id, t.normalized_text
ORDER BY shared_docs DESC, term
LIMIT 12;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
WITH m AS (
SELECT 'comment' AS kind, d.comment_id AS doc_id, d.story_id, d.created_at
FROM COMMENTS d
JOIN COMMENT_TERMS l_q ON l_q.comment_id = d.comment_id
    AND l_q.term_id = @term_id
WHERE d.context_only = 0
    AND d.created_at >= @window_start
    AND d.created_at < @window_end
),

neighbors AS (
SELECT l.term_id, COUNT(*) AS n
FROM m
JOIN COMMENT_TERMS l ON m.kind = 'comment'
    AND l.comment_id = m.doc_id
GROUP BY l.term_id
)

SELECT t.normalized_text AS term, SUM(n) AS shared_docs
FROM neighbors
JOIN TERMS t USING (term_id)
WHERE t.displayable
    AND t.normalized_text NOT IN ('','claude','claude code','code')
GROUP BY t.term_id, t.normalized_text
ORDER BY shared_docs DESC, term
LIMIT 12
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('Claude Code co-occurrence over 30 days', 'Optimizer candidates off', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Optimizer candidates on
-- INVISIBLE: on
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
WITH m AS (
SELECT 'comment' AS kind, d.comment_id AS doc_id, d.story_id, d.created_at
FROM COMMENTS d
JOIN COMMENT_TERMS l_q ON l_q.comment_id = d.comment_id
    AND l_q.term_id = @term_id
WHERE d.context_only = 0
    AND d.created_at >= @window_start
    AND d.created_at < @window_end
),

neighbors AS (
SELECT l.term_id, COUNT(*) AS n
FROM m
JOIN COMMENT_TERMS l ON m.kind = 'comment'
    AND l.comment_id = m.doc_id
GROUP BY l.term_id
)

SELECT t.normalized_text AS term, SUM(n) AS shared_docs
FROM neighbors
JOIN TERMS t USING (term_id)
WHERE t.displayable
    AND t.normalized_text NOT IN ('','claude','claude code','code')
GROUP BY t.term_id, t.normalized_text
ORDER BY shared_docs DESC, term
LIMIT 12;
SET @query_started = NOW(6);
-- BEGIN QUERY
WITH m AS (
SELECT 'comment' AS kind, d.comment_id AS doc_id, d.story_id, d.created_at
FROM COMMENTS d
JOIN COMMENT_TERMS l_q ON l_q.comment_id = d.comment_id
    AND l_q.term_id = @term_id
WHERE d.context_only = 0
    AND d.created_at >= @window_start
    AND d.created_at < @window_end
),

neighbors AS (
SELECT l.term_id, COUNT(*) AS n
FROM m
JOIN COMMENT_TERMS l ON m.kind = 'comment'
    AND l.comment_id = m.doc_id
GROUP BY l.term_id
)

SELECT t.normalized_text AS term, SUM(n) AS shared_docs
FROM neighbors
JOIN TERMS t USING (term_id)
WHERE t.displayable
    AND t.normalized_text NOT IN ('','claude','claude code','code')
GROUP BY t.term_id, t.normalized_text
ORDER BY shared_docs DESC, term
LIMIT 12;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
WITH m AS (
SELECT 'comment' AS kind, d.comment_id AS doc_id, d.story_id, d.created_at
FROM COMMENTS d
JOIN COMMENT_TERMS l_q ON l_q.comment_id = d.comment_id
    AND l_q.term_id = @term_id
WHERE d.context_only = 0
    AND d.created_at >= @window_start
    AND d.created_at < @window_end
),

neighbors AS (
SELECT l.term_id, COUNT(*) AS n
FROM m
JOIN COMMENT_TERMS l ON m.kind = 'comment'
    AND l.comment_id = m.doc_id
GROUP BY l.term_id
)

SELECT t.normalized_text AS term, SUM(n) AS shared_docs
FROM neighbors
JOIN TERMS t USING (term_id)
WHERE t.displayable
    AND t.normalized_text NOT IN ('','claude','claude code','code')
GROUP BY t.term_id, t.normalized_text
ORDER BY shared_docs DESC, term
LIMIT 12
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('Claude Code co-occurrence over 30 days', 'Optimizer candidates on', @elapsed_ms, @returned_rows, @matched_items);

SELECT case_name, variant, rows_returned, matched_items, elapsed_ms,
       MIN(rows_returned) OVER (PARTITION BY case_name) =
       MAX(rows_returned) OVER (PARTITION BY case_name) AS same_row_count
FROM comparison_results
ORDER BY case_name, elapsed_ms, variant;
DROP TEMPORARY TABLE comparison_results;
SET SESSION optimizer_switch = @previous_optimizer_switch;
