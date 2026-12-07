/*
Purpose: Compare term-first/date-first joins across rare/common terms and 1/7/30-day windows.
Frontend/workload: Comment-only daily trend; /api/topic; 04_Queries/SQLs/03_topic_trend.sql.
Run the WHOLE file in MySQL Workbench. Each condition returns its actual rows and plan.
The final SELECT compares one warm run per condition, including client result-transfer overhead.
For six alternating repetitions, median times and full-result equality checks, run:
    .venv/bin/python 05_Index_Performance_Analysis/run_comparisons.py --group 04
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
-- END SETUP

-- CASE: github copilot over 1 days
-- BEGIN SETUP
SET @term_id=(SELECT term_id FROM TERMS WHERE normalized_text='github copilot');
SET @window_start=DATE_SUB(@window_end, INTERVAL 1 DAY);
-- END SETUP

-- VARIANT: Optimizer candidates off
-- INVISIBLE: off
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('github copilot over 1 days', 'Optimizer candidates off', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Optimizer candidates on
-- INVISIBLE: on
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('github copilot over 1 days', 'Optimizer candidates on', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Forced term-first
-- INVISIBLE: off
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('github copilot over 1 days', 'Forced term-first', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Forced date-first
-- INVISIBLE: on
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('github copilot over 1 days', 'Forced date-first', @elapsed_ms, @returned_rows, @matched_items);

-- CASE: github copilot over 7 days
-- BEGIN SETUP
SET @term_id=(SELECT term_id FROM TERMS WHERE normalized_text='github copilot');
SET @window_start=DATE_SUB(@window_end, INTERVAL 7 DAY);
-- END SETUP

-- VARIANT: Optimizer candidates off
-- INVISIBLE: off
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('github copilot over 7 days', 'Optimizer candidates off', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Optimizer candidates on
-- INVISIBLE: on
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('github copilot over 7 days', 'Optimizer candidates on', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Forced term-first
-- INVISIBLE: off
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('github copilot over 7 days', 'Forced term-first', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Forced date-first
-- INVISIBLE: on
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('github copilot over 7 days', 'Forced date-first', @elapsed_ms, @returned_rows, @matched_items);

-- CASE: github copilot over 30 days
-- BEGIN SETUP
SET @term_id=(SELECT term_id FROM TERMS WHERE normalized_text='github copilot');
SET @window_start=DATE_SUB(@window_end, INTERVAL 30 DAY);
-- END SETUP

-- VARIANT: Optimizer candidates off
-- INVISIBLE: off
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('github copilot over 30 days', 'Optimizer candidates off', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Optimizer candidates on
-- INVISIBLE: on
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('github copilot over 30 days', 'Optimizer candidates on', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Forced term-first
-- INVISIBLE: off
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('github copilot over 30 days', 'Forced term-first', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Forced date-first
-- INVISIBLE: on
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('github copilot over 30 days', 'Forced date-first', @elapsed_ms, @returned_rows, @matched_items);

-- CASE: claude code over 1 days
-- BEGIN SETUP
SET @term_id=(SELECT term_id FROM TERMS WHERE normalized_text='claude code');
SET @window_start=DATE_SUB(@window_end, INTERVAL 1 DAY);
-- END SETUP

-- VARIANT: Optimizer candidates off
-- INVISIBLE: off
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('claude code over 1 days', 'Optimizer candidates off', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Optimizer candidates on
-- INVISIBLE: on
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('claude code over 1 days', 'Optimizer candidates on', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Forced term-first
-- INVISIBLE: off
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('claude code over 1 days', 'Forced term-first', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Forced date-first
-- INVISIBLE: on
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('claude code over 1 days', 'Forced date-first', @elapsed_ms, @returned_rows, @matched_items);

-- CASE: claude code over 7 days
-- BEGIN SETUP
SET @term_id=(SELECT term_id FROM TERMS WHERE normalized_text='claude code');
SET @window_start=DATE_SUB(@window_end, INTERVAL 7 DAY);
-- END SETUP

-- VARIANT: Optimizer candidates off
-- INVISIBLE: off
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('claude code over 7 days', 'Optimizer candidates off', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Optimizer candidates on
-- INVISIBLE: on
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('claude code over 7 days', 'Optimizer candidates on', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Forced term-first
-- INVISIBLE: off
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('claude code over 7 days', 'Forced term-first', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Forced date-first
-- INVISIBLE: on
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('claude code over 7 days', 'Forced date-first', @elapsed_ms, @returned_rows, @matched_items);

-- CASE: claude code over 30 days
-- BEGIN SETUP
SET @term_id=(SELECT term_id FROM TERMS WHERE normalized_text='claude code');
SET @window_start=DATE_SUB(@window_end, INTERVAL 30 DAY);
-- END SETUP

-- VARIANT: Optimizer candidates off
-- INVISIBLE: off
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('claude code over 30 days', 'Optimizer candidates off', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Optimizer candidates on
-- INVISIBLE: on
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('claude code over 30 days', 'Optimizer candidates on', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Forced term-first
-- INVISIBLE: off
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('claude code over 30 days', 'Forced term-first', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Forced date-first
-- INVISIBLE: on
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('claude code over 30 days', 'Forced date-first', @elapsed_ms, @returned_rows, @matched_items);

-- CASE: code over 1 days
-- BEGIN SETUP
SET @term_id=(SELECT term_id FROM TERMS WHERE normalized_text='code');
SET @window_start=DATE_SUB(@window_end, INTERVAL 1 DAY);
-- END SETUP

-- VARIANT: Optimizer candidates off
-- INVISIBLE: off
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('code over 1 days', 'Optimizer candidates off', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Optimizer candidates on
-- INVISIBLE: on
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('code over 1 days', 'Optimizer candidates on', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Forced term-first
-- INVISIBLE: off
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('code over 1 days', 'Forced term-first', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Forced date-first
-- INVISIBLE: on
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('code over 1 days', 'Forced date-first', @elapsed_ms, @returned_rows, @matched_items);

-- CASE: code over 7 days
-- BEGIN SETUP
SET @term_id=(SELECT term_id FROM TERMS WHERE normalized_text='code');
SET @window_start=DATE_SUB(@window_end, INTERVAL 7 DAY);
-- END SETUP

-- VARIANT: Optimizer candidates off
-- INVISIBLE: off
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('code over 7 days', 'Optimizer candidates off', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Optimizer candidates on
-- INVISIBLE: on
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('code over 7 days', 'Optimizer candidates on', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Forced term-first
-- INVISIBLE: off
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('code over 7 days', 'Forced term-first', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Forced date-first
-- INVISIBLE: on
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('code over 7 days', 'Forced date-first', @elapsed_ms, @returned_rows, @matched_items);

-- CASE: code over 30 days
-- BEGIN SETUP
SET @term_id=(SELECT term_id FROM TERMS WHERE normalized_text='code');
SET @window_start=DATE_SUB(@window_end, INTERVAL 30 DAY);
-- END SETUP

-- VARIANT: Optimizer candidates off
-- INVISIBLE: off
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('code over 30 days', 'Optimizer candidates off', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Optimizer candidates on
-- INVISIBLE: on
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c JOIN COMMENT_TERMS ct ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('code over 30 days', 'Optimizer candidates on', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Forced term-first
-- INVISIBLE: off
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=off';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENT_TERMS ct FORCE INDEX (term_id)
STRAIGHT_JOIN COMMENTS c FORCE INDEX (PRIMARY) ON c.comment_id=ct.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('code over 30 days', 'Forced term-first', @elapsed_ms, @returned_rows, @matched_items);

-- VARIANT: Forced date-first
-- INVISIBLE: on
-- ORDERED: true
SET SESSION optimizer_switch = 'use_invisible_indexes=on';
EXPLAIN ANALYZE
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
SET @query_started = NOW(6);
-- BEGIN QUERY
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day;
-- END QUERY
SET @elapsed_ms = TIMESTAMPDIFF(MICROSECOND, @query_started, NOW(6)) / 1000.0;
SET @returned_rows = (SELECT COUNT(*) FROM (
SELECT DATE(c.created_at) AS day, COUNT(*) AS mentions
FROM COMMENTS c FORCE INDEX (ix_experiment_context_created)
STRAIGHT_JOIN COMMENT_TERMS ct FORCE INDEX (PRIMARY) ON ct.comment_id=c.comment_id
WHERE ct.term_id=@term_id AND c.context_only=0
    AND c.created_at>=@window_start AND c.created_at<@window_end
GROUP BY DATE(c.created_at)
ORDER BY day
) counted_results);
SET @matched_items=@returned_rows;
INSERT INTO comparison_results VALUES ('code over 30 days', 'Forced date-first', @elapsed_ms, @returned_rows, @matched_items);

SELECT case_name, variant, rows_returned, matched_items, elapsed_ms,
       MIN(rows_returned) OVER (PARTITION BY case_name) =
       MAX(rows_returned) OVER (PARTITION BY case_name) AS same_row_count
FROM comparison_results
ORDER BY case_name, elapsed_ms, variant;
DROP TEMPORARY TABLE comparison_results;
SET SESSION optimizer_switch = @previous_optimizer_switch;
