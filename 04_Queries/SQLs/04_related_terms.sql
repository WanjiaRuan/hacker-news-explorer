/*
Purpose: Count other terms in the same matching documents.
Frontend: Topic -> related terms; /api/topic; queries.py::make_sql("related")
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

neighbors AS (
SELECT l.term_id, COUNT(*) AS n
FROM m
JOIN STORY_TERMS l ON m.kind = 'title'
    AND l.story_id = m.doc_id
GROUP BY l.term_id

UNION ALL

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
    AND t.normalized_text <> @q
    AND FIND_IN_SET(t.normalized_text, REPLACE(@q, ' ', ',')) = 0
GROUP BY t.term_id, t.normalized_text
ORDER BY shared_docs DESC, term
LIMIT 12;
-- END QUERY
