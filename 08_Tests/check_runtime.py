"""Smoke-check the frozen submission through a running local server and Workbench SQL."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "01_Prerequisites"))
from project_paths import BASE, DATA, CONFIG, DESIGN, SQLS, WEB, EXAMPLES, read_sql
import argparse
import json, sys
from datetime import datetime, timezone
from urllib.request import urlopen, Request
from urllib.error import HTTPError
from build import connect
from pymysql.cursors import DictCursor
from queries import active
from run_comparisons import execute_script

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--output', type=Path)
parser.add_argument('--url', default='http://127.0.0.1:8765')
args = parser.parse_args()
base = args.url.rstrip('/')
checks=[]
def get(path, expected=200):
    try:
        with urlopen(base+path,timeout=90) as r:
            status=r.status
            obj=json.load(r) if 'application/json' in r.headers.get('Content-Type','') else r.read()
    except HTTPError as exc:
        status=exc.code;obj=json.load(exc)
    if status!=expected:raise AssertionError((path,status,obj))
    checks.append({'path':path,'status':status})
    return obj
for p in ('/','/demo','/app.js','/classroom.js','/demo.js','/style.css','/demo.css','/explore-home.jpg'):
    get(p)
meta=get('/api/meta')
assert meta['start'] <= '2026-11-12' and meta['end_exclusive'] >= '2026-11-19'
topic=get('/api/topic?q=claude+code&end=2026-11-19')
assert sum(r['n'] for r in topic['trend'] if r['kind']=='title')==54
assert sum(r['n'] for r in topic['trend'] if r['kind']=='comment')==225
both=get('/api/topic?q=claude+code&extra=codex&end=2026-11-19')
assert sum(r['n'] for r in both['trend'])==52
none=get('/api/topic?q=zz_no_such_final_review_phrase_001')
assert not none['stories'] and not none['trend']
get('/api/topic?q=test&day=2025-01-01',400)
get('/api/topic?q=test&days=0',400)
get('/api/topic?q=test&matched=-1',400)
get('/api/topic?q=%27%20OR%201%3D1%20--')
for p in ('/api/schema','/api/run?case=source','/api/run?case=compare',
          '/api/demo-diagram','/api/demo-summary?q=Claude+Code','/api/demo-trend?q=Claude+Code&day=2026-11-18',
          '/api/demo-step?q=Claude+Code&day=2026-11-18&step=group&run=1',
          '/api/thread?sid=50480936&full=1','/api/thread?sid=50245385','/api/refresh'):
    get(p)
request=Request(base+'/api/demo-pipeline',data=b'',headers={'Origin':base,'X-Explorer':'demo'},method='POST')
with urlopen(request,timeout=30) as r: assert json.load(r)['verified']
checks.append({'path':'POST /api/demo-pipeline','status':200,'verified':True})
examples=[]
with connect(active()['database'], multi_statements=True) as db,db.cursor(DictCursor) as cur:
    for p in sorted(EXAMPLES.glob('*.sql')):
        counts=[len(rows) for rows in execute_script(cur,p.read_text())]
        examples.append({'file':str(p.relative_to(BASE)),'result_sizes':counts})
report={'checked_at_utc':datetime.now(timezone.utc).isoformat(),'http_checks':checks,'workbench_examples':examples,'server_database':meta['database'],
        'notes':'No live data refresh or uncached full-tree download was triggered.'}
if args.output:
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(report,indent=2))
print('Passed',len(checks),'HTTP checks and',len(examples),'Workbench SQL files')
