"""Read-only classroom examples executed against the same database as Explore."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "01_Prerequisites"))
from project_paths import BASE, DATA, CONFIG, DESIGN, SQLS, WEB, EXAMPLES, read_sql
from functools import lru_cache
from time import perf_counter
from build import BASE, DATA
from collect import read
from publish_snapshot import TABLES

PURPOSE = dict(STORIES='One HN story, including older stories needed by collected comments.',
               COMMENTS='One comment, with its story, parent and cleaned body.',
               TERMS='One normalized word or phrase and its display setting.',
               STORY_TERMS='One term per story title, with its number of occurrences.',
               COMMENT_TERMS='One term per comment, with its number of occurrences.')
SOURCE = read_sql("11_source_comment.sql")


def require_demo_window(meta):
    if not (meta['start'] <= '2026-11-12' and meta['end_exclusive'] >= '2026-11-19'):
        raise ValueError('The classroom demo requires the archived November 12–18 window. Run start.command --rebuild to restore the frozen snapshot.')


@lru_cache(maxsize=1)
def source_record():
    return next(row for row in read(DATA / 'daily/2026-11-13-comment.json.gz') if str(row['objectID']) == '50481028')


def schema(cur, meta):
    cur.execute('''SELECT UPPER(c.table_name) AS tbl, c.column_name AS field, c.column_type AS datatype,
       c.column_key AS field_key, k.referenced_table_name AS target, k.referenced_column_name AS target_field
FROM information_schema.columns c
LEFT JOIN information_schema.key_column_usage k ON k.table_schema = c.table_schema
    AND k.table_name = c.table_name AND k.column_name = c.column_name AND k.referenced_table_name IS NOT NULL
WHERE c.table_schema = DATABASE()
ORDER BY c.table_name, c.ordinal_position''')
    columns = cur.fetchall()
    cur.execute('''SELECT ROUND(SUM(data_length + index_length) / 1048576, 1) AS mib
FROM information_schema.tables WHERE table_schema = DATABASE()''')
    return dict(database=meta['database'], tables=[dict(name=t, purpose=PURPOSE[t], rows=meta['rows'][t],
                             columns=[c for c in columns if c['tbl'] == t]) for t in TABLES],
                mib=cur.fetchone()['mib'], raw=source_record(), sql=SOURCE)


COUNT = '''SELECT COUNT(*) AS matching_comments
FROM COMMENTS c{hint}
WHERE c.context_only = 0
    AND c.created_at >= '2026-11-18'
    AND c.created_at < '2026-11-19'
    AND LOCATE('from scratch', LOWER(c.body)) > 0'''
INDEXES = [('Table scan', ''), ('Date index', 'ix_experiment_created'),
           ('Context + date index', 'ix_experiment_context_created')]
CASES = {
    'comment': ('Comment primary key', '''SELECT c.comment_id, c.story_id, c.author
FROM COMMENTS c
WHERE c.comment_id = 50481028'''),
    'story': ('Comments by story ID', '''SELECT c.comment_id, c.story_id
FROM COMMENTS c
WHERE c.story_id = 50480936'''),
    'term': ('Comments by indexed phrase', '''SELECT COUNT(*) AS matching_comments
FROM TERMS t
JOIN COMMENT_TERMS ct ON ct.term_id = t.term_id
WHERE t.normalized_text = 'claude code'
    AND t.term_type = 'phrase\''''),
    'title': ('Same day, story titles', '''SELECT COUNT(*) AS matching_titles
FROM STORIES s
WHERE s.context_only = 0
    AND s.created_at >= '2026-11-18'
    AND s.created_at < '2026-11-19'
    AND LOCATE('from scratch', LOWER(s.title)) > 0'''),
}


def execution(cur, label, sql):
    start = perf_counter()
    cur.execute(sql)
    rows = cur.fetchall()
    duration = (perf_counter() - start) * 1000
    cur.execute('EXPLAIN ANALYZE\n' + sql)
    return dict(label=label, sql=sql, rows=rows, ms=round(duration, 2), plan=next(iter(cur.fetchone().values())))


def run(cur, case):
    if case == 'source':
        cur.execute(SOURCE)
        return cur.fetchall()
    if case == 'compare':
        results = []
        for label, index in INDEXES:
            cur.execute("SET SESSION optimizer_switch = 'use_invisible_indexes=" + ('on' if index else 'off') + "'")
            hint = f' FORCE INDEX ({index})' if index else ''
            results.append(execution(cur, label, COUNT.format(hint=hint)))
        return results
    if case not in CASES:
        raise ValueError('Unknown query example')
    return [execution(cur, *CASES[case])]
