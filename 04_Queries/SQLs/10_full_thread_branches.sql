/*
Purpose: Rank readable descendants in a full cached discussion tree.
Frontend: Discussion reader -> full-tree branches; full_tree.py::rank_tree; /api/thread
Parameters: @nodes is a JSON array, @sid is its story. The sample contains actual cached nodes and the first 100 body characters used by this query.
Counting rule: context-only rows do not contribute to topic counts.
Run this complete file in MySQL Workbench against the submitted hn_explorer database.
*/
USE hn_explorer;
SET @sid=50480936;
SET @nodes='[{\"comment_id\": 50481017, \"parent_id\": 50480936, \"hidden\": false, \"body\": \"Thanks for posting! Facts from my end: I got \\\"Please run /login · API Error: 403 Attention Required!\"}, {\"comment_id\": 50481028, \"parent_id\": 50480936, \"hidden\": false, \"body\": \"Yeah, I\'ve noticed that I got booted from Claude Code and can\'t log-in again. (Graz, Austria.) Happe\"}, {\"comment_id\": 50481351, \"parent_id\": 50480936, \"hidden\": false, \"body\": \"Same here. Straight Claude Code with sub ● Please run /login · API Error: 403 Attention Required! | \"}, {\"comment_id\": 50481193, \"parent_id\": 50480936, \"hidden\": false, \"body\": \"Getting this frequently today within the last 2 hours: > \\\"Please run /login · API Error: 403 Attenti\"}, {\"comment_id\": 50481189, \"parent_id\": 50480936, \"hidden\": true, \"body\": \"\"}, {\"comment_id\": 50481034, \"parent_id\": 50480936, \"hidden\": true, \"body\": \"\"}, {\"comment_id\": 50481295, \"parent_id\": 50480936, \"hidden\": false, \"body\": \"I got logged out 5 times in last 30 minutes of work, mostly after finishing long background task. Af\"}, {\"comment_id\": 50480943, \"parent_id\": 50480936, \"hidden\": false, \"body\": \"Thanks for posting. Was wondering it was just me or not.\"}, {\"comment_id\": 50481257, \"parent_id\": 50480936, \"hidden\": false, \"body\": \"Same issue here, thrown out, oauth login failed. Clicking on cancel in Claude Code will throw you ba\"}, {\"comment_id\": 50481078, \"parent_id\": 50480936, \"hidden\": false, \"body\": \"It seems to have resolved for me now; I retried the auth link and it worked now.\"}, {\"comment_id\": 50481236, \"parent_id\": 50480936, \"hidden\": false, \"body\": \"Same in India. It works for few minutes then you get logged out of Claude Code\"}, {\"comment_id\": 50481228, \"parent_id\": 50480936, \"hidden\": false, \"body\": \"Yes happend to me as well- I am so disapponted . User from Malaysia\"}, {\"comment_id\": 50481242, \"parent_id\": 50480936, \"hidden\": false, \"body\": \"\\\"OAuth request failed\\\" when trying to login too.\"}, {\"comment_id\": 50481206, \"parent_id\": 50480936, \"hidden\": false, \"body\": \"Same issue, resolved a few minutes ago but happened again.\"}, {\"comment_id\": 50481223, \"parent_id\": 50480936, \"hidden\": false, \"body\": \"Confirmed from Germany.\"}, {\"comment_id\": 50480974, \"parent_id\": 50480936, \"hidden\": false, \"body\": \"Confermed from Italy\"}, {\"comment_id\": 50481209, \"parent_id\": 50480936, \"hidden\": false, \"body\": \"Same issue.\"}, {\"comment_id\": 50487096, \"parent_id\": 50480936, \"hidden\": false, \"body\": \"no vibe coding today :)\"}, {\"comment_id\": 50481231, \"parent_id\": 50480936, \"hidden\": false, \"body\": \"getting the same issue\"}, {\"comment_id\": 50481363, \"parent_id\": 50480936, \"hidden\": false, \"body\": \"happening here too\"}, {\"comment_id\": 50481316, \"parent_id\": 50480936, \"hidden\": true, \"body\": \"\"}, {\"comment_id\": 50481253, \"parent_id\": 50481017, \"hidden\": false, \"body\": \"I was able to login once, but later encountered the same error and also only get the little spinner\"}, {\"comment_id\": 50481091, \"parent_id\": 50481028, \"hidden\": false, \"body\": \"Its resolved for me. Also (Graz, Austria). 2 minutes ago i got to logon again\"}, {\"comment_id\": 50482271, \"parent_id\": 50481193, \"hidden\": false, \"body\": \"Seems completely fixed without any /login relogin for me...\"}, {\"comment_id\": 50481208, \"parent_id\": 50481193, \"hidden\": true, \"body\": \"\"}, {\"comment_id\": 50480988, \"parent_id\": 50480943, \"hidden\": false, \"body\": \"Also downdetector [0] has reported errors spiking as well. [0] https://downdetector.com/status/claud\"}, {\"comment_id\": 50481130, \"parent_id\": 50481091, \"hidden\": false, \"body\": \"Thanks for the heads-up. I was also just able to log-in. If you\'re working on anything interesting, \"}, {\"comment_id\": 50481183, \"parent_id\": 50481091, \"hidden\": false, \"body\": \"I managed to log in ~5 minutes ago but kicked out again now.\"}]';

-- BEGIN QUERY
WITH RECURSIVE nodes AS (
SELECT j.*
FROM JSON_TABLE(@nodes, '$[*]' COLUMNS (
    comment_id BIGINT PATH '$.comment_id',
    source_parent_id BIGINT PATH '$.parent_id',
    hidden INT PATH '$.hidden',
    body TEXT PATH '$.body'
)) j
),

tree AS (
SELECT comment_id AS root_id, comment_id, hidden, 0 AS depth
FROM nodes
WHERE source_parent_id = @sid

UNION ALL

SELECT t.root_id, c.comment_id, c.hidden, t.depth + 1
FROM tree t
JOIN nodes c ON c.source_parent_id = t.comment_id
)

SELECT t.root_id, IF(root.hidden, '[unavailable]', LEFT(root.body, 100)) AS opening,
       SUM(t.depth > 0 AND NOT t.hidden) AS readable_replies, MAX(t.depth) AS max_depth
FROM tree t
JOIN nodes root ON root.comment_id = t.root_id
GROUP BY t.root_id, root.hidden, root.body
ORDER BY readable_replies DESC, t.root_id;
-- END QUERY
