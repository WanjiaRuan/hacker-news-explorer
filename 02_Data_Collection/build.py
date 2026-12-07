"""Build a fresh MySQL snapshot. Switch the local pointer only after successful validation."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "01_Prerequisites"))
from project_paths import BASE, DATA, CONFIG, DESIGN, SQLS, WEB, EXAMPLES, read_sql
import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from datetime import date, datetime, timedelta
from functools import lru_cache, partial
import html
import json
import os
import re
import uuid
import pymysql
from publish_snapshot import publish_snapshot
from collect import BASE, DATA, UTC, atomic_json, get, read

from connection import connect

def utc(ts):
    return datetime.fromtimestamp(ts,UTC).replace(tzinfo=None) if ts is not None else None

def clean(text):
    return " ".join(html.unescape(re.sub(r"<[^>]{1,2048}>"," ",text or "")).split())

TOKEN=re.compile(r"[a-z0-9]+(?:[._+#-][a-z0-9]+)*", re.ASCII)
def load_phrase_patterns(path):
    by_length = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        words = line.lower().split()
        if words:
            phrase = " ".join(words)
            if len(words) < 2 or len(phrase) > 160:
                raise ValueError(f"Expected a phrase of 2+ words and at most 160 characters in {path}: {line}")
            by_length.setdefault(len(words), []).append(re.escape(phrase))
    # Look ahead so "open source code" indexes both "open source" and "source code".
    return [re.compile(r"\b(?=(" + "|".join(group) + r")\b)") for group in by_length.values()]

PHRASE_PATTERNS = load_phrase_patterns(CONFIG / "preset_phrases.txt")
STOP = {
    line.strip().lower()
    for filename in ("stopwords.txt", "hidden_terms.txt")
    for line in (CONFIG / filename).read_text(encoding="utf-8").splitlines()
    if line.strip()
}

def tokens(text):
    s=text.lower()
    counts = Counter(w for w in TOKEN.findall(s) if 1<len(w)<=160 and not w.isdecimal())
    for pattern in PHRASE_PATTERNS:
        counts.update(pattern.findall(s))
    return counts

@lru_cache(maxsize=40000)
def official(item, offline=False):
    path=DATA/"context_items"/f"{item}.json.gz"
    if path.exists():
        return read(path)
    if offline:
        raise FileNotFoundError(f"Missing offline context item: {path}")
    obj=get(f"https://hacker-news.firebaseio.com/v0/item/{item}.json")
    # Cache unavailable items too: an offline rebuild must reproduce that outcome.
    atomic_json(path,obj)
    return obj

def batches(sql, rows, cur, cap=3500):
    buf=[]
    for row in rows:
        buf.append(row)
        if len(buf)>=cap:
            cur.executemany(sql,buf);buf=[]
    if buf: cur.executemany(sql,buf)

def build(end,days,offline=False,publish=True):
    if days < 1 or end > datetime.now(UTC).date():
        raise ValueError("Use a positive day count and complete UTC days only")
    start=end-timedelta(days=days)
    stories, comments={},{}
    for i in range(days):
        day=start+timedelta(days=i)
        for h in read(DATA/"daily"/f"{day}-story.json.gz"):
            k=int(h["objectID"])
            stories[k]=(k,clean(h.get("title")),h.get("author"),utc(h["created_at_i"]),h.get("points"),h.get("num_comments"),h.get("url"),"indexed",False)
        for h in read(DATA/"daily"/f"{day}-comment.json.gz"):
            k=int(h["objectID"]);sid=h.get("story_id");parent=h.get("parent_id")
            comments[k]=(k,sid,None,parent,clean(h.get("comment_text")),h.get("author"),utc(h["created_at_i"]),"indexed",False)
    raw_c=len(comments); raw_s=len(stories)
    roots={c[1] for c in comments.values() if c[1] and c[1] not in stories}
    print("Indexed",raw_s,raw_c,"external roots",len(roots),flush=True)
    lookup = partial(official, offline=offline)
    with ThreadPoolExecutor(8) as pool:
        for sid,obj in zip(sorted(roots),pool.map(lookup,sorted(roots))):
            if obj and obj.get("type") not in (None,"story"): continue
            obj=obj or {}
            stories[sid]=(sid,clean(obj.get("title")),obj.get("by"),utc(obj.get("time")),obj.get("score"),obj.get("descendants"),obj.get("url"),"visible" if obj.get("title") else "unavailable",True)
        comments={k:c for k,c in comments.items() if c[1] in stories}
        excluded=raw_c-len(comments)
        checked=set()
        while True:
            missing={c[3]:c[1] for c in comments.values() if c[3] and c[3]!=c[1] and c[3] not in comments and c[3] not in checked}
            if not missing: break
            checked.update(missing)
            for pid,obj in zip(missing,pool.map(lookup,missing)):
                if not obj or obj.get("type")!="comment":continue
                comments[pid]=(pid,missing[pid],None,obj.get("parent"),clean(obj.get("text")),obj.get("by"),utc(obj.get("time")),"hidden" if obj.get("deleted") or obj.get("dead") else "visible",True)
    db="hn_explorer_"+end.strftime("%Y%m%d")+"_"+uuid.uuid4().hex[:8]
    conn=connect()
    with conn.cursor() as cur:
        cur.execute(f"CREATE DATABASE {db} CHARACTER SET utf8mb4 COLLATE utf8mb4_bin")
        conn.select_db(db)
        for stmt in (DESIGN/"schema.sql").read_text().split(";"):
            if stmt.strip():cur.execute(stmt)
        batches("INSERT INTO STORIES VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s)",stories.values(),cur)
        print("Loading comments",flush=True)
        batches("INSERT INTO COMMENTS VALUES (%s,%s,%s,%s,%s,%s,%s,%s,%s)",comments.values(),cur)
        cur.execute("""UPDATE COMMENTS c JOIN COMMENTS p ON p.comment_id=c.source_parent_id AND p.story_id=c.story_id
                       SET c.parent_comment_id=p.comment_id WHERE c.source_parent_id<>c.story_id""")
        terms={}
        for table,records,col,hidden in [("STORY_TERMS",stories,1,8),("COMMENT_TERMS",comments,4,8)]:
            buf=[]; new=[]
            def flush():
                if new: batches("INSERT INTO TERMS VALUES (%s,%s,%s,%s)",new,cur); new.clear()
                if buf: batches(f"INSERT INTO {table} VALUES (%s,%s,%s)",buf,cur);buf.clear()
            for k,rec in records.items():
                if rec[hidden]:continue
                for w,n in tokens(rec[col]).items():
                    if w not in terms:
                        tid=len(terms)+1;terms[w]=tid
                        new.append((tid,w,"phrase" if " " in w else "token",w not in STOP and len(w)>=3))
                    buf.append((k,terms[w],n))
                if len(buf)>=30000:flush()
            flush()
            print("Finished",table,flush=True)
        conn.commit()
        sizes={}
        for tbl in ("STORIES","COMMENTS","TERMS","STORY_TERMS","COMMENT_TERMS"):
            cur.execute(f"SELECT COUNT(*) FROM {tbl}");sizes[tbl]=cur.fetchone()[0]
        cur.execute("SELECT COUNT(*) FROM COMMENTS WHERE parent_comment_id IS NULL AND (source_parent_id IS NULL OR source_parent_id<>story_id)")
        unresolved=cur.fetchone()[0]
    summary=dict(database=db,start=str(start),end_exclusive=str(end),raw_stories=raw_s,raw_comments=raw_c,excluded_comments=excluded,unresolved_parents=unresolved,rows=sizes)
    # Keep the rebuild metadata even when the caller does not publish it.
    metadata_path = DATA / f"{db}.json"
    metadata_path.write_text(json.dumps(summary, indent=2), encoding="utf-8")
    if publish:
        publish_snapshot(conn, summary)
        summary = dict(summary, database="hn_explorer", snapshot=db)
        metadata_path.write_text(json.dumps(summary, indent=2), encoding="utf-8")
    conn.close()
    print(json.dumps(summary,indent=2),flush=True)
    print(f"Snapshot metadata: {metadata_path}", flush=True)
    return summary
if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("--end",type=date.fromisoformat,required=True);p.add_argument("--days",type=int,default=30)
    p.add_argument("--offline", action="store_true", help="Use only locally archived stories, comments, and context items.")
    p.add_argument("--no-publish", action="store_true", help="Build an isolated schema without changing hn_explorer or active.json.")
    a=p.parse_args();build(a.end,a.days,offline=a.offline,publish=not a.no_publish)
