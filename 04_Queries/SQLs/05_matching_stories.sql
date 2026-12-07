/*
Purpose: List matching stories with counts and an example matching comment.
Frontend: Topic -> story list; /api/topic; queries.py::make_sql("stories")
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
),

ranked AS (
SELECT s.story_id, COALESCE(NULLIF(s.title, ''), '原帖标题不可用') AS title,
       s.created_at, s.reported_comment_count,
       p.matched_comments, p.title_hit, p.latest, p.comment_id
FROM counts p
JOIN STORIES s USING (story_id)
WHERE COALESCE(s.reported_comment_count, 0) >= @minimum
    AND p.matched_comments >= @min_matched_comments
ORDER BY p.matched_comments DESC, p.latest DESC, s.story_id
LIMIT 100
)

SELECT r.*, c.body AS comment_body
FROM ranked r
LEFT JOIN COMMENTS c ON c.comment_id = r.comment_id
ORDER BY r.matched_comments DESC, r.latest DESC, r.story_id;
-- END QUERY
