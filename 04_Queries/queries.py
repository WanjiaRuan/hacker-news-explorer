"""Run the reader's SQL queries on the active immutable snapshot."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "01_Prerequisites"))
from project_paths import BASE, DATA, CONFIG, DESIGN, SQLS, WEB, EXAMPLES, read_sql
import argparse
from datetime import date,timedelta
import json
import os
import re
import pymysql
from build import BASE, DATA, connect

def active():
    path = Path(os.environ["HN_SNAPSHOT_FILE"]).expanduser() if os.getenv("HN_SNAPSHOT_FILE") else DATA / "active.json"
    if not path.exists():
        raise FileNotFoundError(f"No built snapshot at {path}. Run start.command to build the frozen local dataset first.")
    return json.loads(path.read_text(encoding="utf-8"))

def args_for(q="claude code",extra="",days=7,source="overall",day=None,minimum=0,min_matched_comments=0,meta=None,end_at=None):
    snap = meta or active()
    if days < 1 or source not in ("overall", "title", "comment"):
        raise ValueError("Invalid day count or source")
    end = date.fromisoformat(end_at or snap["end_exclusive"])
    if not date.fromisoformat(snap["start"]) < end <= date.fromisoformat(snap["end_exclusive"]):
        raise ValueError("Requested dates are outside this snapshot")
    start = max(date.fromisoformat(snap["start"]), end - timedelta(days=days))
    if day:
        chosen=date.fromisoformat(day)
        if not start <= chosen < end:
            raise ValueError("Selected day falls outside the window")
        start=chosen;end=chosen+timedelta(days=1)
    return dict(q=q.lower().strip(),extra=extra.lower().strip(),start=start,end=end,days=(end-start).days,last=end-timedelta(days=1),source=source,minimum=minimum,min_matched_comments=min_matched_comments)

SOURCES={"title":("STORIES","STORY_TERMS","story_id","title"),"comment":("COMMENTS","COMMENT_TERMS","comment_id","body")}
def selected(source):
    return SOURCES.items() if source=="overall" else [(source,SOURCES[source])]

UNION_ALL = "\n\nUNION ALL\n\n"

def match_sql(cur, p):
    flags = {}
    for key in ("q", "extra"):
        if p[key]:
            cur.execute("""SELECT term_id
FROM TERMS
WHERE normalized_text = %s""", (p[key],))
            row = cur.fetchone()
            flags[key] = row["term_id"] if row else None

    branches = []
    for kind, (tbl, link, pk, field) in selected(p["source"]):
        joins = []
        preds = ["d.context_only = 0", "d.created_at >= %(start)s", "d.created_at < %(end)s"]
        for key, tid in flags.items():
            if tid is None:
                preds.append(f"LOCATE(%({key})s, LOWER(d.{field})) > 0")
            else:
                p[key + "_id"] = tid
                joins.append(f"JOIN {link} l_{key} ON l_{key}.{pk} = d.{pk}\n"
                             f"    AND l_{key}.term_id = %({key}_id)s")
        branches.append("\n".join([
            f"SELECT '{kind}' AS kind, d.{pk} AS doc_id, d.story_id, d.created_at",
            f"FROM {tbl} d",
            *joins,
            "WHERE " + "\n    AND ".join(preds),
        ]))
    return UNION_ALL.join(branches)

def make_sql(cur, view, p):
    if view in ("branches", "context"):
        return read_sql({"context": "08_comment_ancestors.sql", "branches": "09_thread_branches.sql"}[view])

    if view in ("rising", "steady"):
        if p["days"] < 2:
            raise ValueError("Heat rankings require at least two complete days")
        parts = []
        for _, (tbl, link, pk, _) in selected(p["source"]):
            parts.append(f"""SELECT l.term_id, DATE(d.created_at) AS day, COUNT(*) AS n
FROM {tbl} d
JOIN {link} l ON l.{pk} = d.{pk}
WHERE d.context_only = 0
    AND d.created_at >= %(start)s
    AND d.created_at < %(end)s
GROUP BY l.term_id, day""")
        if view == "rising":
            ranking = "WHERE gain > 0\nORDER BY gain DESC, total DESC, term"
        else:
            ranking = "WHERE active_days >= 2\nORDER BY active_days DESC, total DESC, term"
        return f"""WITH daily AS (
{UNION_ALL.join(parts)}
),

stats AS (
SELECT t.normalized_text AS term, SUM(n) AS total, COUNT(DISTINCT day) AS active_days,
       SUM(IF(day = %(last)s, n, 0)) AS latest
FROM daily
JOIN TERMS t USING (term_id)
WHERE t.displayable
GROUP BY t.term_id, t.normalized_text
),

heat AS (
SELECT stats.*, latest - (total - latest) / (%(days)s - 1) AS gain
FROM stats
)

SELECT *
FROM heat
{ranking}
LIMIT 30"""

    matches = f"WITH m AS (\n{match_sql(cur, p)}\n)"
    if view == "trend":
        return matches + """

SELECT DATE(created_at) AS day, kind, COUNT(*) AS n
FROM m
GROUP BY day, kind
ORDER BY day, kind"""

    if view == "related":
        parts = []
        for kind, (_, link, pk, _) in selected(p["source"]):
            parts.append(f"""SELECT l.term_id, COUNT(*) AS n
FROM m
JOIN {link} l ON m.kind = '{kind}'
    AND l.{pk} = m.doc_id
GROUP BY l.term_id""")
        excluded = {p["q"], p["extra"], *p["q"].split(), *p["extra"].split()}
        p["excluded_terms"] = tuple(sorted(excluded))
        return matches + f""",

neighbors AS (
{UNION_ALL.join(parts)}
)

SELECT t.normalized_text AS term, SUM(n) AS shared_docs
FROM neighbors
JOIN TERMS t USING (term_id)
WHERE t.displayable
    AND t.normalized_text NOT IN %(excluded_terms)s
GROUP BY t.term_id, t.normalized_text
ORDER BY shared_docs DESC, term
LIMIT 12"""

    counts = matches + """,

counts AS (
SELECT story_id, SUM(kind = 'comment') AS matched_comments, MAX(kind = 'title') AS title_hit,
       MAX(created_at) AS latest, MIN(IF(kind = 'comment', doc_id, NULL)) AS comment_id
FROM m
GROUP BY story_id
)"""
    if view == "stories":
        return counts + """,

ranked AS (
SELECT s.story_id, COALESCE(NULLIF(s.title, ''), '原帖标题不可用') AS title,
       s.created_at, s.reported_comment_count,
       p.matched_comments, p.title_hit, p.latest, p.comment_id
FROM counts p
JOIN STORIES s USING (story_id)
WHERE COALESCE(s.reported_comment_count, 0) >= %(minimum)s
    AND p.matched_comments >= %(min_matched_comments)s
ORDER BY p.matched_comments DESC, p.latest DESC, s.story_id
LIMIT 100
)

SELECT r.*, c.body AS comment_body
FROM ranked r
LEFT JOIN COMMENTS c ON c.comment_id = r.comment_id
ORDER BY r.matched_comments DESC, r.latest DESC, r.story_id"""
    if view == "concentration":
        return counts + """

SELECT story_id, matched_comments, ROUND(matched_comments / SUM(matched_comments) OVER (), 4) AS share
FROM counts
WHERE matched_comments > 0
ORDER BY matched_comments DESC, story_id
LIMIT 20"""
    raise ValueError(view)

def query(cur,view,p):
    sql = make_sql(cur, view, p)
    cur.execute(sql, p)
    rows = cur.fetchall()
    if view == "stories":
        term = re.escape(p["q"])
        # An indexed word can also occur inside a longer word earlier in the body.
        match_pattern = re.compile(r"\b" + term + r"\b", re.IGNORECASE)
        literal = re.compile(term, re.IGNORECASE)
        for row in rows:
            body = row.pop("comment_body") or ""
            match = match_pattern.search(body) or literal.search(body)
            if match:
                start = max(0, match.start() - 48)
                end = min(len(body), match.end() + 80)
                row["comment_excerpt"] = ("…" if start else "") + body[start:end] + ("…" if end < len(body) else "")
    return rows

if __name__=="__main__":
    cli=argparse.ArgumentParser();cli.add_argument("view",choices=["rising","steady","trend","related","stories","concentration","branches","context"])
    cli.add_argument("q",nargs="?",default="claude code");cli.add_argument("--extra",default="")
    cli.add_argument("--source",choices=["overall","title","comment"],default="overall");cli.add_argument("--days",type=int,choices=[7,30],default=7)
    cli.add_argument("--day");cli.add_argument("--minimum",type=int,default=0);cli.add_argument("--id",type=int)
    cli.add_argument("--min-matched-comments", type=int, default=0)
    a=cli.parse_args();p=args_for(a.q,a.extra,a.days,a.source,a.day,a.minimum,a.min_matched_comments);p.update(sid=a.id,cid=a.id)
    with connect(active()["database"]) as db, db.cursor(pymysql.cursors.DictCursor) as cur:
        print(json.dumps(query(cur,a.view,p),ensure_ascii=False,default=str,indent=2))
