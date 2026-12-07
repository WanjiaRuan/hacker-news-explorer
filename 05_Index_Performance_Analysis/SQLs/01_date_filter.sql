/*
Purpose: Compare a table scan, date index, and context/date composite for identical single-day free-text search.
Frontend/workload: Topic free-text date filter; Demo/index lab uses the same query shape.
Run the WHOLE file in MySQL Workbench. Each condition returns its actual rows and plan.
The final SELECT compares one warm run per condition, including client result-transfer overhead.
For six alternating repetitions, median times and full-result equality checks, run:
    .venv/bin/python 05_Index_Performance_Analysis/run_comparisons.py --group 01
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

-- CASE: Single-day from scratch count
-- BEGIN SETUP
SET @window_end = (SELECT DATE_ADD(DATE(MAX(created_at)), INTERVAL 1 DAY) FROM COMMENTS WHERE context_only=0);
SET @window_start=DATE_SUB(@window_end, INTERVAL 1 DAY);
-- END SETUP

-- VARIANT: Baseline table scan
-- INVISIBLE: off
-- ORDERED: false
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
SELECT COUNT(*) AS matching_comments
FROM COMMENTS c
WHERE c.context_only=0 AND c.created_at>=@window_start AND c.created_at<@window_end
    AND LOCATE('from scratch', LOWER(c.body))>0;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT COUNT(*) AS matching_comments
FROM COMMENTS c
WHERE c.context_only=0 AND c.created_at>=@window_start AND c.created_at<@window_end
    AND LOCATE('from scratch', LOWER(c.body))>0;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT COUNT(*) AS matching_comments
FROM COMMENTS c
WHERE c.context_only=0 AND c.created_at>=@window_start AND c.created_at<@window_end
    AND LOCATE('from scratch', LOWER(c.body))>0
) counted_results);
SET @matched_items=(SELECT matching_comments FROM (SELECT COUNT(*) AS matching_comments
FROM COMMENTS c
WHERE c.context_only=0 AND c.created_at>=@window_start AND c.created_at<@window_end
    AND LOCATE('from scratch', LOWER(c.body))>0) scalar_result);
INSERT INTO comparison_results VALUES ('Single-day from scratch count', 'Baseline table scan', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Date index
-- INVISIBLE: on
-- ORDERED: false
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
SELECT COUNT(*) AS matching_comments
FROM COMMENTS c FORCE INDEX (ix_experiment_created)
WHERE c.context_only=0 AND c.created_at>=@window_start AND c.created_at<@window_end
    AND LOCATE('from scratch', LOWER(c.body))>0;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT COUNT(*) AS matching_comments
FROM COMMENTS c FORCE INDEX (ix_experiment_created)
WHERE c.context_only=0 AND c.created_at>=@window_start AND c.created_at<@window_end
    AND LOCATE('from scratch', LOWER(c.body))>0;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT COUNT(*) AS matching_comments
FROM COMMENTS c FORCE INDEX (ix_experiment_created)
WHERE c.context_only=0 AND c.created_at>=@window_start AND c.created_at<@window_end
    AND LOCATE('from scratch', LOWER(c.body))>0
) counted_results);
SET @matched_items=(SELECT matching_comments FROM (SELECT COUNT(*) AS matching_comments
FROM COMMENTS c FORCE INDEX (ix_experiment_created)
WHERE c.context_only=0 AND c.created_at>=@window_start AND c.created_at<@window_end
    AND LOCATE('from scratch', LOWER(c.body))>0) scalar_result);
INSERT INTO comparison_results VALUES ('Single-day from scratch count', 'Date index', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Context and date index
-- INVISIBLE: on
-- ORDERED: false
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
SELECT COUNT(*) AS matching_comments
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
WHERE c.context_only=0 AND c.created_at>=@window_start AND c.created_at<@window_end
    AND LOCATE('from scratch', LOWER(c.body))>0;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT COUNT(*) AS matching_comments
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
WHERE c.context_only=0 AND c.created_at>=@window_start AND c.created_at<@window_end
    AND LOCATE('from scratch', LOWER(c.body))>0;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT COUNT(*) AS matching_comments
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
WHERE c.context_only=0 AND c.created_at>=@window_start AND c.created_at<@window_end
    AND LOCATE('from scratch', LOWER(c.body))>0
) counted_results);
SET @matched_items=(SELECT matching_comments FROM (SELECT COUNT(*) AS matching_comments
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
WHERE c.context_only=0 AND c.created_at>=@window_start AND c.created_at<@window_end
    AND LOCATE('from scratch', LOWER(c.body))>0) scalar_result);
INSERT INTO comparison_results VALUES ('Single-day from scratch count', 'Context and date index', @elapsed_ms, @returned_rows, @matched_items);

SELECT case_name, variant, rows_returned, matched_items, elapsed_ms,
       MIN(rows_returned) OVER (PARTITION BY case_name) =
       MAX(rows_returned) OVER (PARTITION BY case_name) AS same_row_count
FROM comparison_results
ORDER BY case_name, elapsed_ms, variant;
DROP TEMPORARY TABLE comparison_results;
SET SESSION optimizer_switch = @previous_optimizer_switch;
