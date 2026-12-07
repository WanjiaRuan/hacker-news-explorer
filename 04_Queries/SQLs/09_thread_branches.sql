/*
Purpose: Rank top-level branches using comments loaded in MySQL.
Frontend: Discussion reader -> snapshot branches; /api/thread
Parameters: @cid or @sid; follows stored same-story parent relationships.
Counting rule: context-only rows do not contribute to topic counts.
Run this complete file in MySQL Workbench against the submitted hn_explorer database.
*/
USE hn_explorer;
SET @sid=50480936;

-- BEGIN QUERY
WITH RECURSIVE tree AS (
SELECT comment_id AS root_id, comment_id, author, 0 AS depth
FROM COMMENTS
WHERE story_id = @sid
    AND source_parent_id = story_id

UNION ALL

SELECT t.root_id, c.comment_id, c.author, t.depth + 1
FROM tree t
JOIN COMMENTS c ON c.parent_comment_id = t.comment_id
WHERE c.story_id = @sid
)

SELECT t.root_id, LEFT(root.body, 110) AS opening,
       COUNT(*) - 1 AS descendant_replies, MAX(depth) AS max_depth,
       SUM(depth = 1) AS direct_replies, COUNT(DISTINCT t.author) AS authors
FROM tree t
JOIN COMMENTS root ON root.comment_id = t.root_id
GROUP BY t.root_id, root.body
ORDER BY descendant_replies DESC, t.root_id;
-- END QUERY
