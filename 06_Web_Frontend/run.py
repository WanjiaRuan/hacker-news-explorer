"""Start the local app; rebuild the frozen submission automatically on first use."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "01_Prerequisites"))
from project_paths import BASE, DATA, CONFIG, DESIGN, SQLS, WEB, EXAMPLES, read_sql
import argparse
import json
import os
import webbrowser

import pymysql
from build import DATA, build, connect
from queries import active
from publish_snapshot import TABLES
from serve import Handler, ThreadingHTTPServer


def prepare(rebuild=False):
    # Verify server credentials first; authentication/connection errors are not hidden.
    print('[MySQL] Checking connection', flush=True)
    with connect():
        pass
    print('[MySQL] Connected', flush=True)
    override = os.getenv('HN_SNAPSHOT_FILE')
    if override and rebuild:
        raise ValueError('Unset HN_SNAPSHOT_FILE before rebuilding the published database')
    needs_build = rebuild or (not override and not (DATA / 'active.json').exists())
    if not needs_build:
        metadata = active()
        print(f'[Data] Checking the five tables in {metadata["database"]}', flush=True)
        try:
            with connect(metadata['database']) as db, db.cursor() as cur:
                cur.execute('SHOW TABLES')
                found = {r[0].upper() for r in cur.fetchall()}
                if found != set(TABLES):
                    raise RuntimeError('The selected database does not contain the expected five tables. Run start.command --rebuild to restore the frozen dataset.')
        except pymysql.err.OperationalError as exc:
            if exc.args[0] != 1049 or override:  # Do not replace an explicitly selected snapshot.
                raise
            needs_build = True
    if needs_build:
        from datetime import date
        frozen = json.loads((DATA / 'submission.json').read_text(encoding='utf-8'))
        start, end = date.fromisoformat(frozen['start']), date.fromisoformat(frozen['end_exclusive'])
        print(f'[Data] Building frozen data offline: {start} through {end} (exclusive). This can take several minutes.', flush=True)
        build(end, (end - start).days, offline=True)
    metadata = active()
    print(f'[Data] Ready: {metadata["start"]} through {metadata["end_exclusive"]} (exclusive)', flush=True)
    return metadata


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--port', type=int, default=8765)
    cli.add_argument('--no-browser', action='store_true')
    cli.add_argument('--rebuild', action='store_true', help='Rebuild and publish the frozen submission before starting')
    args = cli.parse_args()
    try:
        meta = prepare(args.rebuild)
        print(f'[Server] Starting localhost port {args.port}', flush=True)
        with ThreadingHTTPServer(('127.0.0.1', args.port), Handler) as server:
            url = f'http://127.0.0.1:{args.port}/'
            print(f'Explorer: {url}\nDatabase: {meta["database"]}\nPress Control-C to stop.', flush=True)
            if not args.no_browser:
                print('[Browser] Opening Explorer', flush=True)
                webbrowser.open(url)
            server.serve_forever()
    except KeyboardInterrupt:
        print('\nExplorer stopped.')
    except Exception as exc:
        cli.exit(1, f'Could not start Explorer: {exc}\nStart MySQL and check 01_Prerequisites/mysql.env (copy mysql.env.example if needed).\n')


if __name__ == '__main__':
    main()
