/*
Purpose: Read loaded comments in chronological order with a deterministic tie-breaker.
Frontend: Discussion reader; /api/thread; serve.py
Parameters: @sid is a story ID. Includes context records for reading.
Counting rule: context-only rows do not contribute to topic counts.
Run this complete file in MySQL Workbench against the submitted hn_explorer database.
*/
USE hn_explorer;
SET @sid = 50480936;

-- BEGIN QUERY
SELECT comment_id, source_parent_id AS parent_id, author, body,
       availability = 'hidden' AS hidden
FROM COMMENTS
WHERE story_id = @sid
ORDER BY created_at, comment_id;
-- END QUERY
