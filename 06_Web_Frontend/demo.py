"""Live data for the five-page classroom walkthrough."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "01_Prerequisites"))
from project_paths import BASE, DATA, CONFIG, DESIGN, SQLS, WEB, EXAMPLES, read_sql
from datetime import date
import re

from build import clean, tokens, utc
from classroom import COUNT, INDEXES, SOURCE, execution, schema, source_record
from queries import args_for, make_sql, query

CID = 50481028
SID = 50480936
TERM = 'claude code'
TERM_SQL = """SELECT term_id
FROM TERMS
WHERE normalized_text = 'claude code'
    AND term_type = 'phrase'"""


def pipeline(cur):
    raw = source_record()
    body = clean(raw['comment_text'])
    count = tokens(body)[TERM]
    cur.execute('''CREATE TEMPORARY TABLE demo_comment (
        comment_id BIGINT PRIMARY KEY, story_id BIGINT, created_at DATETIME,
        body MEDIUMTEXT, normalized_text VARCHAR(160), occurrence_count INT)''')
    cur.execute('INSERT INTO demo_comment VALUES (%s, %s, %s, %s, %s, %s)',
                (int(raw['objectID']), raw['story_id'], utc(raw['created_at_i']), body, TERM, count))
    cur.execute('SELECT * FROM demo_comment')
    staged = cur.fetchone()
    cur.execute(SOURCE)
    stored = cur.fetchone()
    return dict(raw=raw, staged=staged, stored=stored,
                verified=bool(stored and all(stored[k] == v for k, v in staged.items())))


def diagram(cur, meta):
    info = schema(cur, meta)
    samples = {}
    for name, condition, args in (
        ('STORIES', 'story_id = %s', (SID,)), ('COMMENTS', 'comment_id = %s', (CID,)),
        ('TERMS', 'normalized_text = %s AND term_type = %s', (TERM, 'phrase')),
        ('STORY_TERMS', 'story_id = %s AND term_id = (SELECT term_id FROM TERMS WHERE normalized_text = %s)', (SID,'oauth')),
        ('COMMENT_TERMS', 'comment_id = %s AND term_id = (SELECT term_id FROM TERMS WHERE normalized_text = %s)', (CID,TERM))):
        cur.execute(f'SELECT * FROM {name} WHERE {condition}', args)
        samples[name] = cur.fetchone()
    return dict(tables=info['tables'], mib=info['mib'], samples=samples)


def measure(cur, label, sql):
    result = execution(cur, label, sql)
    rows = result.pop('rows')
    result['matches'] = rows[0]['matching_comments'] if rows and 'matching_comments' in rows[0] else len(rows)
    cur.execute('EXPLAIN FORMAT=TRADITIONAL ' + sql)
    result['keys'] = ', '.join(str(r['key'] or '—') for r in cur.fetchall())
    # These single-table cases each have one access node. Point lookups may
    # be resolved before execution, which MySQL reports as a one-row node.
    leaf = result['plan'].splitlines()[-1].strip()
    actual = re.search(r'actual time=[^)]*? rows=([\d.eE+-]+) loops=(\d+)', leaf)
    result.update(access=leaf, candidates=float(actual[1]) if actual else None,
                  loops=int(actual[2]) if actual else None)
    return result


def benchmark(cur):
    result = []
    for label, index in INDEXES:
        switch = 'on' if index else 'off'
        cur.execute(f"SET SESSION optimizer_switch = 'use_invisible_indexes={switch}'")
        hint = f' FORCE INDEX ({index})' if index else ''
        result.append(measure(cur, label, COUNT.format(hint=hint)))
    cur.execute("SET SESSION optimizer_switch = 'use_invisible_indexes=off'")
    cur.execute(TERM_SQL)
    term = cur.fetchone()
    if not term:
        raise ValueError('The selected phrase is missing from this snapshot.')
    tid = int(term['term_id'])
    experiments = {"date": result}
    for case, table, columns, condition, index in (
        ("story", "STORIES", "story_id, title", f"story_id = {SID}", "PRIMARY"),
        ("replies", "COMMENTS", "comment_id", f"story_id = {SID}", "story_id"),
        ("term", "TERMS", "term_id", "normalized_text = 'claude code' AND term_type = 'phrase'", "normalized_text"),
        ("titles", "STORY_TERMS", "story_id", f"term_id = {tid}", "term_id"),
        ("comments", "COMMENT_TERMS", "comment_id", f"term_id = {tid}", "term_id"),
    ):
        pair = []
        for hint, label in (("IGNORE", "Without lookup index"), ("FORCE", "With lookup index")):
            sql = f"SELECT {columns}\nFROM {table} {hint} INDEX ({index})\nWHERE {condition}"
            pair.append(measure(cur, label, sql))
        experiments[case] = pair
    return experiments


def summary(cur, meta, term):
    params = args_for(q=term, meta=meta, end_at='2026-11-19')
    daily = query(cur, 'trend', params)
    top = query(cur, 'concentration', params)
    leader = top[0] if top else None
    if leader:
        cur.execute("SELECT title FROM STORIES WHERE story_id = %s", (leader['story_id'],))
        leader['title'] = cur.fetchone()['title']
    return dict(trend=daily, leader=leader)


def daily_statements(cur, meta, day, term):
    selected = date.fromisoformat(day)
    if not date(2026, 11, 12) <= selected <= date(2026, 11, 18):
        raise ValueError('Choose November 12–18.')
    params = args_for(q=term, day=day, meta=meta, end_at='2026-11-19')
    template = make_sql(cur, 'trend', params)
    branches, aggregate = template.removeprefix('WITH m AS (\n').split('\n)\n', 1)
    title, comment = branches.split('\n\nUNION ALL\n\n')
    return tuple(cur.mogrify(statement, params) for statement in
                 (template, title, comment, aggregate.strip()))


def trend(cur, meta, day, term):
    full, *sections = daily_statements(cur, meta, day, term)
    result = execution(cur, 'Daily mentions', full)
    result['sections'] = sections
    return result


def trend_step(cur, meta, day, term, step, run):
    if step == 'lookup':
        sql = cur.mogrify("""SELECT term_id, normalized_text
FROM TERMS
WHERE normalized_text = %s""", (term.lower().strip(),))
        visible = sql
    else:
        full, titles, comments, grouped = daily_statements(cur, meta, day, term)
        queries = {'titles': titles, 'comments': comments, 'group': full}
        if step not in queries:
            raise ValueError('Unknown query step')
        sql = queries[step]
        visible = grouped if step == 'group' else sql
    result = execution(cur, step, sql) if run else {'sql': sql}
    result['visible'] = visible
    return result
