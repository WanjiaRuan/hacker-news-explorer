/*
Purpose: Search the frozen classroom week. Expected totals: 54 titles, 225 comments.
Frontend: Topic page; /api/topic
Parameters: Concrete example: November 12-18 UTC.
Counting rule: context-only rows do not contribute to topic counts.
Run this complete file in MySQL Workbench against the submitted hn_explorer database.
*/
USE hn_explorer;
SET @start='2026-11-12';
SET @end='2026-11-19';
SET @q='claude code';
SET @q_id=(SELECT term_id FROM TERMS WHERE normalized_text=@q);
SET @minimum=0;
SET @min_matched_comments=0;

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
)

SELECT DATE(created_at) AS day, kind, COUNT(*) AS n
FROM m
GROUP BY day, kind
ORDER BY day, kind;
-- END QUERY
