/*
Purpose: Calculate each story share of matching comments.
Frontend: Topic -> concentration; /api/topic; queries.py::make_sql("concentration")
Parameters: @start inclusive, @end exclusive; overall titles + comments. @q must be an indexed term in this reference SQL. The frontend also supports unindexed text and source selection.
Counting rule: context-only rows do not contribute to topic counts.
Run this complete file in MySQL Workbench against the submitted hn_explorer database.
*/
USE hn_explorer;
SET @start = '2026-11-28';
SET @end = '2026-12-05';
SET @days = DATEDIFF(@end, @start);
SET @last = DATE_SUB(@end, INTERVAL 1 DAY);
SET @q = 'claude code';
SET @q_id = (SELECT term_id FROM TERMS WHERE normalized_text = @q);
SET @minimum = 0;
SET @min_matched_comments = 0;

-- BEGIN QUERY
WITH m AS (
SELECT 'title' AS kind, d.story_id AS doc_id, d.story_id, d.created_at
FROM STORIES d
JOIN STORY_TERMS l_q ON l_q.story_id = d.story_id
    AND l_q.term_id = @q_id
WHERE d.context_only = 0
    AND d.created_at >= @start
    AND d.created_at < @end

UNION ALL

SELECT 'comment' AS kind, d.comment_id AS doc_id, d.story_id, d.created_at
FROM COMMENTS d
JOIN COMMENT_TERMS l_q ON l_q.comment_id = d.comment_id
    AND l_q.term_id = @q_id
WHERE d.context_only = 0
    AND d.created_at >= @start
    AND d.created_at < @end
),

counts AS (
SELECT story_id, SUM(kind = 'comment') AS matched_comments, MAX(kind = 'title') AS title_hit,
       MAX(created_at) AS latest, MIN(IF(kind = 'comment', doc_id, NULL)) AS comment_id
FROM m
GROUP BY story_id
)

SELECT story_id, matched_comments, ROUND(matched_comments / SUM(matched_comments) OVER (), 4) AS share
FROM counts
WHERE matched_comments > 0
ORDER BY matched_comments DESC, story_id
LIMIT 20;
-- END QUERY
