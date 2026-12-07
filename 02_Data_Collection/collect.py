"""Cache one gzip file per complete UTC day and item type. No search keyword filter."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "01_Prerequisites"))
from project_paths import BASE, DATA, CONFIG, DESIGN, SQLS, WEB, EXAMPLES, read_sql
import argparse
from concurrent.futures import ThreadPoolExecutor
from datetime import date, datetime, timedelta, timezone
import gzip
import json
import os
import subprocess
import tempfile
from urllib.parse import urlencode

UTC = timezone.utc

def get(url):
    raw = subprocess.check_output(["curl", "--fail", "--silent", "--show-error",
        "--retry", "5", "--retry-all-errors", "--retry-max-time", "100", "--max-time", "60", url])
    return json.loads(raw)

def atomic_json(path, rows):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as temp:
        with gzip.GzipFile(fileobj=temp, mode="wb") as stream:
            stream.write(json.dumps(rows, ensure_ascii=False).encode())
    Path(temp.name).replace(path)

def read(path):
    with gzip.open(path, "rt", encoding="utf-8") as f:
        return json.load(f)

def interval(kind, start, end):
    fields = "objectID,created_at_i,author,title,points,num_comments,url,story_id,parent_id,comment_text"
    params = dict(tags=kind, numericFilters=f"created_at_i>={start},created_at_i<{end}",
                  hitsPerPage=1000, attributesToRetrieve=fields, attributesToHighlight="[]")
    data = get("https://hn.algolia.com/api/v1/search_by_date?" + urlencode(params))
    hits = data["hits"]
    if data["nbHits"] >= 1000 or not data.get("exhaustiveNbHits", True) or len(hits) != data["nbHits"]:
        if end-start < 2:
            raise RuntimeError(f"Cannot resolve API result cap at {start}")
        mid = (start+end)//2
        return interval(kind,start,mid) + interval(kind,mid,end)
    return [{k:v for k,v in h.items() if k in fields.split(",")} for h in hits]

def collect(task):
    day,kind,refresh = task
    path = DATA / "daily" / f"{day}-{kind}.json.gz"
    if path.exists() and not refresh:
        return
    start = int(datetime.combine(day,datetime.min.time(),tzinfo=UTC).timestamp())
    rows = []
    step = 3600*2 if kind=="comment" else 86400
    for ts in range(start,start+86400,step):
        rows.extend(interval(kind,ts,min(ts+step,start+86400)))
    if len(rows) != len({h["objectID"] for h in rows}):
        raise RuntimeError(f"Duplicate IDs for {day}, {kind}")
    atomic_json(path, rows)
    print(day,kind,len(rows),flush=True)

if __name__=="__main__":
    p=argparse.ArgumentParser()
    p.add_argument("--end",type=date.fromisoformat,default=datetime.now(UTC).date(),help="exclusive UTC date")
    p.add_argument("--days",type=int,default=30)
    p.add_argument("--refresh",action="store_true")
    a=p.parse_args()
    if a.days < 1 or a.end > datetime.now(UTC).date():
        p.error("Use a positive day count and complete UTC days only")
    with ThreadPoolExecutor(4) as pool:
        list(pool.map(collect,[(a.end-timedelta(days=i),k,a.refresh) for i in range(1,a.days+1) for k in ("story","comment")]))
