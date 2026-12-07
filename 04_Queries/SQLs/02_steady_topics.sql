/*
Purpose: Rank terms by active days and total matching documents.
Frontend: Home -> steady topics; /api/heat?mode=steady; queries.py::make_sql("steady")
Parameters: @start inclusive, @end exclusive; overall titles + comments. 
Counting rule: context-only rows do not contribute to topic counts.
Run this complete file in MySQL Workbench against the submitted hn_explorer database.
*/
USE hn_explorer;
SET @start = '2026-11-28';
SET @end = '2026-12-05';
SET @days = DATEDIFF(@end, @start);
SET @last = DATE_SUB(@end, INTERVAL 1 DAY);

-- BEGIN QUERY
WITH daily AS (
SELECT l.term_id, DATE(d.created_at) AS day, COUNT(*) AS n
FROM STORIES d
JOIN STORY_TERMS l ON l.story_id = d.story_id
WHERE d.context_only = 0
    AND d.created_at >= @start
    AND d.created_at < @end
GROUP BY l.term_id, day

UNION ALL

SELECT l.term_id, DATE(d.created_at) AS day, COUNT(*) AS n
FROM COMMENTS d
JOIN COMMENT_TERMS l ON l.comment_id = d.comment_id
WHERE d.context_only = 0
    AND d.created_at >= @start
    AND d.created_at < @end
GROUP BY l.term_id, day
),

stats AS (
SELECT t.normalized_text AS term, SUM(n) AS total, COUNT(DISTINCT day) AS active_days,
       SUM(IF(day = @last, n, 0)) AS latest
FROM daily
JOIN TERMS t USING (term_id)
WHERE t.displayable
GROUP BY t.term_id, t.normalized_text
),

heat AS (
SELECT stats.*, latest - (total - latest) / (@days - 1) AS gain
FROM stats
)

SELECT *
FROM heat
WHERE active_days >= 2
ORDER BY active_days DESC, total DESC, term
LIMIT 30;
-- END QUERY
