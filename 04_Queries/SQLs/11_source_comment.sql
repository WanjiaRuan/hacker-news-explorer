/*
Purpose: Inspect one source comment, its story and indexed phrase.
Frontend: Database page and Demo A pipeline; classroom.py::SOURCE
Parameters: Fixed source comment 50481028 and phrase Claude Code.
Counting rule: context-only rows do not contribute to topic counts.
Run this complete file in MySQL Workbench against the submitted hn_explorer database.
*/
USE hn_explorer;


-- BEGIN QUERY
SELECT c.comment_id, c.story_id, s.title, c.source_parent_id,
       c.created_at, t.term_id, t.normalized_text, ct.occurrence_count, c.body
FROM COMMENTS c
JOIN STORIES s ON s.story_id = c.story_id
JOIN COMMENT_TERMS ct ON ct.comment_id = c.comment_id
JOIN TERMS t ON t.term_id = ct.term_id
WHERE c.comment_id = 50481028
    AND t.normalized_text = 'claude code';
-- END QUERY
