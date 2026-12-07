"""On-demand full official item tree with SQL branch ranking; never mix it into trend counts."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "01_Prerequisites"))
from project_paths import BASE, DATA, CONFIG, DESIGN, SQLS, WEB, EXAMPLES, read_sql
import argparse
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime
import json
from build import BASE, DATA, UTC, clean, connect, utc
from collect import atomic_json, get, read
from queries import active
import pymysql

def snapshot(sid,refresh=False):
    path=DATA/"full_threads"/f"{sid}.json.gz"
    if path.exists() and not refresh:return read(path)
    def item(i):
        return get(f"https://hacker-news.firebaseio.com/v0/item/{i}.json")
    root=item(sid)
    if not root or root.get("type")!="story":raise ValueError("No accessible story for that ID")
    todo={i:sid for i in root.get("kids",[])};seen={sid};rows=[];missing=[]
    with ThreadPoolExecutor(6) as pool:
        while todo:
            following={}
            for cid,obj in zip(todo,pool.map(item,todo)):
                parent=todo[cid];seen.add(cid)
                if not obj:
                    missing.append(cid);continue
                if obj.get("parent",parent)!=parent:
                    raise RuntimeError(f"Parent changed during crawl: {cid}")
                hidden=bool(obj.get("deleted") or obj.get("dead") or obj.get("type")!="comment")
                rows.append(dict(comment_id=cid,parent_id=parent,author=None if hidden else obj.get("by"),
                                 body="" if hidden else clean(obj.get("text")),time=obj.get("time"),hidden=hidden))
                following.update({i:cid for i in obj.get("kids",[]) if i not in seen})
            todo={i:p for i,p in following.items() if i not in seen}
    result=dict(sid=sid,title=root.get("title"),reported=root.get("descendants"),as_of=datetime.now(UTC).isoformat(),
                missing=missing,rows=rows)
    atomic_json(path,result);return result

def rank_tree(cur,snap):
    cur.execute(read_sql("10_full_thread_branches.sql"),
                dict(sid=snap["sid"],nodes=json.dumps(snap["rows"])))
    return cur.fetchall()

if __name__=="__main__":
    p=argparse.ArgumentParser();p.add_argument("id",type=int);p.add_argument("--refresh",action="store_true");a=p.parse_args()
    snap=snapshot(a.id,a.refresh)
    with connect(active()["database"]) as db, db.cursor(pymysql.cursors.DictCursor) as cur:
        ranks=rank_tree(cur,snap)
    print(json.dumps(dict(story_id=a.id,title=snap["title"],snapshot_time=snap["as_of"],unavailable_ids=snap["missing"],
                          fetched=len(snap["rows"]),hidden=sum(r["hidden"] for r in snap["rows"]),branches=ranks[:10]),ensure_ascii=False,default=str,indent=2))
