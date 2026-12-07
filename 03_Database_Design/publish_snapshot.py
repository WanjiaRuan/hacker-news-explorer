"""Publish five physical tables together under the permanent Workbench schema."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "01_Prerequisites"))
from project_paths import BASE, DATA, CONFIG, DESIGN, SQLS, WEB, EXAMPLES, read_sql
import json
import re
import uuid


TABLES = ('STORIES', 'COMMENTS', 'TERMS', 'STORY_TERMS', 'COMMENT_TERMS')
SNAPSHOT = re.compile(r'hn_explorer_[0-9]{8}_[0-9a-f]{8}')


def publish_snapshot(conn, summary):
    source = summary['database']
    if not SNAPSHOT.fullmatch(source):
        raise ValueError('Invalid staging schema')
    meta = dict(summary, database='hn_explorer', snapshot=source)
    pending = DATA / f'active.{source}.tmp'
    pending.write_text(json.dumps(meta, indent=2))
    with conn.cursor() as cur:
        cur.execute("SELECT GET_LOCK('hn_explorer_publish', 30)")
        if cur.fetchone()[0] != 1:
            raise RuntimeError('A snapshot is already being published')
        try:
            cur.execute('CREATE DATABASE IF NOT EXISTS hn_explorer CHARACTER SET utf8mb4 COLLATE utf8mb4_bin')
            cur.execute("SELECT UPPER(table_name), table_type, table_comment FROM information_schema.tables WHERE table_schema='hn_explorer'")
            existing = {name: (kind, comment) for name, kind, comment in cur.fetchall()}
            switches, retired = [], []
            if existing:
                if set(existing) != set(TABLES):
                    raise RuntimeError('Unexpected objects in hn_explorer')
                kind, previous = existing['STORIES']
                if kind == 'BASE TABLE' and previous == source:
                    pending.replace(DATA / 'active.json')
                    return
                if kind == 'BASE TABLE' and SNAPSHOT.fullmatch(previous):
                    switches.extend(f'hn_explorer.{name} TO `{previous}`.{name}' for name in TABLES)
                elif all(info[0] == 'VIEW' for info in existing.values()):
                    cur.execute("SELECT table_schema FROM information_schema.view_table_usage WHERE view_schema='hn_explorer'")
                    refs = cur.fetchall()
                    if not refs or any(not SNAPSHOT.fullmatch(schema) for schema, in refs):
                        raise RuntimeError('Unrecognized views in hn_explorer')
                    suffix = uuid.uuid4().hex[:8]
                    for name in TABLES:
                        old = f'hn_explorer.`old_{name}_{suffix}`'
                        switches.append(f'hn_explorer.{name} TO {old}')
                        retired.append(old)
                else:
                    raise RuntimeError('Existing hn_explorer tables do not belong to this publisher')
            cur.execute(f'ALTER TABLE `{source}`.STORIES COMMENT = %s', (source,))
            switches.extend(f'`{source}`.{name} TO hn_explorer.{name}' for name in TABLES)
            cur.execute('RENAME TABLE ' + ', '.join(switches))
            pending.replace(DATA / 'active.json')
            if retired:
                cur.execute('DROP VIEW ' + ', '.join(retired))
        finally:
            cur.execute("SELECT RELEASE_LOCK('hn_explorer_publish')")
