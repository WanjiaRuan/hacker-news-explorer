/*
Purpose: Compare scanning the link-table primary key with reverse lookup by term_id.
Frontend/workload: Indexed search in queries.py; Demo D comment-term lookup.
Run the WHOLE file in MySQL Workbench. Each condition returns its actual rows and plan.
The final SELECT compares one warm run per condition, including client result-transfer overhead.
For six alternating repetitions, median times and full-result equality checks, run:
    .venv/bin/python 05_Index_Performance_Analysis/run_comparisons.py --group 02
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

-- CASE: Claude Code comment IDs
-- BEGIN SETUP
SET @term_id=(SELECT term_id FROM TERMS WHERE normalized_text='claude code' AND term_type='phrase');
-- END SETUP

-- VARIANT: Without term lookup index
-- INVISIBLE: off
-- ORDERED: false
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
SELECT comment_id FROM COMMENT_TERMS IGNORE INDEX (term_id)
WHERE term_id=@term_id;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT comment_id FROM COMMENT_TERMS IGNORE INDEX (term_id)
WHERE term_id=@term_id;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT comment_id FROM COMMENT_TERMS IGNORE INDEX (term_id)
WHERE term_id=@term_id
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('Claude Code comment IDs', 'Without term lookup index', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: With term lookup index
-- INVISIBLE: off
-- ORDERED: false
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
SELECT comment_id FROM COMMENT_TERMS FORCE INDEX (term_id)
WHERE term_id=@term_id;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT comment_id FROM COMMENT_TERMS FORCE INDEX (term_id)
WHERE term_id=@term_id;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT comment_id FROM COMMENT_TERMS FORCE INDEX (term_id)
WHERE term_id=@term_id
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('Claude Code comment IDs', 'With term lookup index', @elapsed_ms, @returned_rows, @matched_items);

SELECT case_name, variant, rows_returned, matched_items, elapsed_ms,
       MIN(rows_returned) OVER (PARTITION BY case_name) =
       MAX(rows_returned) OVER (PARTITION BY case_name) AS same_row_count
FROM comparison_results
ORDER BY case_name, elapsed_ms, variant;
DROP TEMPORARY TABLE comparison_results;
SET SESSION optimizer_switch = @previous_optimizer_switch;
