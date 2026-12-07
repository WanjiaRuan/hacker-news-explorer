/*
Purpose: Follow known ancestors from a selected comment.
Frontend: Context CLI and inspection; queries.py::make_sql("context")
Parameters: @cid or @sid; follows stored same-story parent relationships.
Counting rule: context-only rows do not contribute to topic counts.
Run this complete file in MySQL Workbench against the submitted hn_explorer database.
*/
USE hn_explorer;
SET @cid=50481028;

-- BEGIN QUERY
WITH RECURSIVE path AS (
SELECT comment_id, parent_comment_id, created_at, author, body, 0 AS hops
FROM COMMENTS
WHERE comment_id = @cid

UNION ALL

SELECT p.comment_id, p.parent_comment_id, p.created_at, p.author, p.body, c.hops + 1
FROM path c
JOIN COMMENTS p ON p.comment_id = c.parent_comment_id
)

SELECT comment_id, author, body, hops
FROM path
ORDER BY hops DESC;
-- END QUERY
