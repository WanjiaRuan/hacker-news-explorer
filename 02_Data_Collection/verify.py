"""Verify a snapshot against archived inputs, without network access or implicit SQL rewrites."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "01_Prerequisites"))
from project_paths import BASE, DATA, CONFIG, DESIGN, SQLS, WEB, EXAMPLES, read_sql
import argparse
from collections import Counter
from datetime import datetime, timedelta
import json
import re

from pymysql.cursors import DictCursor
from build import BASE, DATA, STOP, UTC, clean, connect
from collect import read
from full_tree import rank_tree
from queries import active, args_for, make_sql, query
from publish_snapshot import TABLES


def require(condition, message):
    if not condition:
        raise AssertionError(message)


def run(end=None, days=7, output=None):
    meta = active()
    params = args_for(meta=meta, end_at=end, days=days)
    pattern = re.compile(r'\bclaude code\b', re.I)
    evidence = {'checked_at_utc': datetime.now(UTC).isoformat(), 'snapshot': meta,
                'window': {'start': str(params['start']), 'end_exclusive': str(params['end'])}}
    expected = Counter()
    with connect(meta['database']) as db, db.cursor(DictCursor) as cur:
        cur.execute('SELECT VERSION() AS version')
        evidence['mysql_version'] = cur.fetchone()['version']
        counts = {}
        for table in TABLES:
            cur.execute(f'SELECT COUNT(*) AS n FROM {table}')
            counts[table] = cur.fetchone()['n']
        require(counts == meta['rows'], 'Table counts differ from snapshot metadata')
        evidence['table_counts'] = counts
        for kind, table, key, field in (('story', 'STORIES', 'story_id', 'title'),
                                        ('comment', 'COMMENTS', 'comment_id', 'comment_text')):
            cur.execute(f'SELECT {key} AS id FROM {table} WHERE context_only = 0')
            kept = {r['id'] for r in cur.fetchall()}
            require(len(kept) == meta['raw_stories' if kind == 'story' else 'raw_comments'] -
                    (meta['excluded_comments'] if kind == 'comment' else 0), 'Unexpected indexed record count')
            for offset in range(params['days']):
                day = params['start'] + timedelta(days=offset)
                for row in read(DATA / 'daily' / f'{day}-{kind}.json.gz'):
                    if int(row['objectID']) in kept and pattern.search(clean(row.get(field))):
                        expected[(str(day), 'title' if kind == 'story' else kind)] += 1
            cur.execute(f'''SELECT COUNT(*) AS n FROM {table}
WHERE context_only = 0 AND (created_at IS NULL OR created_at < %s OR created_at >= %s)''',
                        (meta['start'], meta['end_exclusive']))
            require(cur.fetchone()['n'] == 0, f'Out-of-window indexed records in {table}')
        trend = query(cur, 'trend', dict(params))
        actual = Counter({(str(r['day']), r['kind']): r['n'] for r in trend})
        require(expected == actual, 'Daily SQL counts differ from archived raw text')
        require(bool(expected), 'Choose a window containing Claude Code to exercise phrase search')
        evidence.update(trend=trend, independent_raw_counts_match=True)
        for table, link, key in (('STORIES', 'STORY_TERMS', 'story_id'),
                                  ('COMMENTS', 'COMMENT_TERMS', 'comment_id')):
            cur.execute(f'SELECT COUNT(*) AS n FROM {link} l JOIN {table} d USING ({key}) WHERE d.context_only = 1')
            require(cur.fetchone()['n'] == 0, f'Context-only rows indexed in {link}')
        cur.execute('SELECT normalized_text, displayable FROM TERMS')
        wrong = [r['normalized_text'] for r in cur.fetchall()
                 if bool(r['displayable']) != (r['normalized_text'] not in STOP and len(r['normalized_text']) >= 3)]
        require(not wrong, f'Display configuration differs from database: {wrong[:10]}')
        evidence['context_exclusion_and_display_rules_match'] = True
        for view in ('related', 'stories', 'concentration', 'steady', 'rising'):
            evidence[view] = query(cur, view, dict(params))[:10]
        both = query(cur, 'stories', dict(params, extra='agents.md'))
        evidence['two_terms'] = both[:5]
        for row in both:
            if row['comment_id']:
                cur.execute('SELECT body FROM COMMENTS WHERE comment_id = %s', (row['comment_id'],))
                body = cur.fetchone()['body'].lower()
                require('claude code' in body and 'agents.md' in body, 'AND matched different comments')
        cur.execute('''SELECT comment_id, story_id FROM COMMENTS
WHERE parent_comment_id IS NOT NULL ORDER BY comment_id LIMIT 1''')
        nested = cur.fetchone()
        require(nested is not None, 'No nested comment available for context verification')
        cid, sid = nested['comment_id'], nested['story_id']
        path = query(cur, 'context', dict(params, cid=cid))
        require(len(path) >= 2 and path[-1]['comment_id'] == cid, 'Invalid ancestor path')
        evidence['example_context_ids'] = [r['comment_id'] for r in path]
        evidence['loaded_branches'] = query(cur, 'branches', {'sid': sid})[:3]
        trees = []
        for file in sorted((DATA / 'full_threads').glob('*.json.gz')):
            snap = read(file)
            ranks = rank_tree(cur, snap)
            readable = sum(not r['hidden'] for r in snap['rows'])
            roots = sum(not r['hidden'] and r['parent_id'] == snap['sid'] for r in snap['rows'])
            require(sum(int(r['readable_replies']) for r in ranks) + roots == readable,
                    f'Full-tree branch totals do not reconcile: {file.name}')
            trees.append(dict(id=snap['sid'], as_of=snap['as_of'], items=len(snap['rows']),
                              readable=readable, missing=snap['missing'], branches=ranks))
        evidence['cached_full_trees'] = trees
        evidence['full_tree_check'] = 'passed' if trees else 'not run: no cached full thread'
        cur.execute('''SELECT COUNT(*) AS n FROM COMMENTS c JOIN STORIES s USING (story_id)
WHERE c.context_only = 0 AND s.created_at < %s''', (meta['start'],))
        evidence['comments_on_older_stories'] = cur.fetchone()['n']
    if output:
        output.parent.mkdir(parents=True, exist_ok=True)
        output.write_text(json.dumps(evidence, ensure_ascii=False, indent=2, default=str), encoding='utf-8')
        print(f'Report: {output}')
    print('Passed: raw counts, metadata, context exclusion, display rules, AND, ancestors and cached trees.')
    return evidence


if __name__ == '__main__':
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--end', help='Exclusive UTC end date; defaults to the snapshot end')
    cli.add_argument('--days', type=int, choices=(7, 30), default=7)
    cli.add_argument('--output', type=Path)
    args = cli.parse_args()
    run(args.end, args.days, args.output)
