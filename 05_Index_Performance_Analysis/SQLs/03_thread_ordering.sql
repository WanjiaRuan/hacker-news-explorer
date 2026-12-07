/*
Purpose: Compare story lookup plus Sort with a chronological composite index, using real body/author columns.
Frontend/workload: Discussion reader; /api/thread; 04_Queries/SQLs/07_thread_comments.sql.
Run the WHOLE file in MySQL Workbench. Each condition returns its actual rows and plan.
The final SELECT compares one warm run per condition, including client result-transfer overhead.
For six alternating repetitions, median times and full-result equality checks, run:
    .venv/bin/python 05_Index_Performance_Analysis/run_comparisons.py --group 03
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

-- CASE: Small loaded thread
-- BEGIN SETUP
SET @story_id=(SELECT story_id FROM COMMENTS GROUP BY story_id HAVING COUNT(*) BETWEEN 20 AND 50 ORDER BY story_id LIMIT 1);
-- END SETUP

-- VARIANT: Existing story_id index plus Sort
-- INVISIBLE: off
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
SELECT comment_id, source_parent_id AS parent_id, author, body, availability='hidden' AS hidden
FROM COMMENTS FORCE INDEX (story_id)
WHERE story_id=@story_id
ORDER BY created_at, comment_id;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT comment_id, source_parent_id AS parent_id, author, body, availability='hidden' AS hidden
FROM COMMENTS FORCE INDEX (story_id)
WHERE story_id=@story_id
ORDER BY created_at, comment_id;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT comment_id, source_parent_id AS parent_id, author, body, availability='hidden' AS hidden
FROM COMMENTS FORCE INDEX (story_id)
WHERE story_id=@story_id
ORDER BY created_at, comment_id
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('Small loaded thread', 'Existing story_id index plus Sort', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Composite chronological index
-- INVISIBLE: on
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
SELECT comment_id, source_parent_id AS parent_id, author, body, availability='hidden' AS hidden
FROM COMMENTS FORCE INDEX (ix_experiment_story_created)
WHERE story_id=@story_id
ORDER BY created_at, comment_id;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT comment_id, source_parent_id AS parent_id, author, body, availability='hidden' AS hidden
FROM COMMENTS FORCE INDEX (ix_experiment_story_created)
WHERE story_id=@story_id
ORDER BY created_at, comment_id;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT comment_id, source_parent_id AS parent_id, author, body, availability='hidden' AS hidden
FROM COMMENTS FORCE INDEX (ix_experiment_story_created)
WHERE story_id=@story_id
ORDER BY created_at, comment_id
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('Small loaded thread', 'Composite chronological index', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Optimizer with candidates
-- INVISIBLE: on
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
SELECT comment_id, source_parent_id AS parent_id, author, body, availability='hidden' AS hidden
FROM COMMENTS 
WHERE story_id=@story_id
ORDER BY created_at, comment_id;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT comment_id, source_parent_id AS parent_id, author, body, availability='hidden' AS hidden
FROM COMMENTS 
WHERE story_id=@story_id
ORDER BY created_at, comment_id;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT comment_id, source_parent_id AS parent_id, author, body, availability='hidden' AS hidden
FROM COMMENTS 
WHERE story_id=@story_id
ORDER BY created_at, comment_id
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('Small loaded thread', 'Optimizer with candidates', @elapsed_ms, @returned_rows, @matched_items);

-- CASE: Large loaded thread
-- BEGIN SETUP
SET @story_id=(SELECT story_id FROM COMMENTS GROUP BY story_id ORDER BY COUNT(*) DESC, story_id LIMIT 1);
-- END SETUP

-- VARIANT: Existing story_id index plus Sort
-- INVISIBLE: off
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
SELECT comment_id, source_parent_id AS parent_id, author, body, availability='hidden' AS hidden
FROM COMMENTS FORCE INDEX (story_id)
WHERE story_id=@story_id
ORDER BY created_at, comment_id;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT comment_id, source_parent_id AS parent_id, author, body, availability='hidden' AS hidden
FROM COMMENTS FORCE INDEX (story_id)
WHERE story_id=@story_id
ORDER BY created_at, comment_id;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT comment_id, source_parent_id AS parent_id, author, body, availability='hidden' AS hidden
FROM COMMENTS FORCE INDEX (story_id)
WHERE story_id=@story_id
ORDER BY created_at, comment_id
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('Large loaded thread', 'Existing story_id index plus Sort', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Composite chronological index
-- INVISIBLE: on
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
SELECT comment_id, source_parent_id AS parent_id, author, body, availability='hidden' AS hidden
FROM COMMENTS FORCE INDEX (ix_experiment_story_created)
WHERE story_id=@story_id
ORDER BY created_at, comment_id;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT comment_id, source_parent_id AS parent_id, author, body, availability='hidden' AS hidden
FROM COMMENTS FORCE INDEX (ix_experiment_story_created)
WHERE story_id=@story_id
ORDER BY created_at, comment_id;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT comment_id, source_parent_id AS parent_id, author, body, availability='hidden' AS hidden
FROM COMMENTS FORCE INDEX (ix_experiment_story_created)
WHERE story_id=@story_id
ORDER BY created_at, comment_id
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('Large loaded thread', 'Composite chronological index', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Optimizer with candidates
-- INVISIBLE: on
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
SELECT comment_id, source_parent_id AS parent_id, author, body, availability='hidden' AS hidden
FROM COMMENTS 
WHERE story_id=@story_id
ORDER BY created_at, comment_id;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT comment_id, source_parent_id AS parent_id, author, body, availability='hidden' AS hidden
FROM COMMENTS 
WHERE story_id=@story_id
ORDER BY created_at, comment_id;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT comment_id, source_parent_id AS parent_id, author, body, availability='hidden' AS hidden
FROM COMMENTS 
WHERE story_id=@story_id
ORDER BY created_at, comment_id
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('Large loaded thread', 'Optimizer with candidates', @elapsed_ms, @returned_rows, @matched_items);

SELECT case_name, variant, rows_returned, matched_items, elapsed_ms,
       MIN(rows_returned) OVER (PARTITION BY case_name) =
       MAX(rows_returned) OVER (PARTITION BY case_name) AS same_row_count
FROM comparison_results
ORDER BY case_name, elapsed_ms, variant;
DROP TEMPORARY TABLE comparison_results;
SET SESSION optimizer_switch = @previous_optimizer_switch;
