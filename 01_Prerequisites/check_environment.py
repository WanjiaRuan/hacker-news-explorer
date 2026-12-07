"""Technical preflight; called by start.command before starting the application."""
import argparse
import socket
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent))
import project_paths


def check(port=8765):
    if sys.version_info < (3, 10):
        raise RuntimeError('Python 3.10 or newer is required')
    import pymysql
    import cryptography
    from connection import connect
    print(f'[Python] {sys.version.split()[0]}; database dependencies ready', flush=True)
    print('[MySQL] Checking the local server and credentials', flush=True)
    with connect() as db, db.cursor() as cur:
        cur.execute('SELECT VERSION()')
        version = cur.fetchone()[0]
        if 'MariaDB' in version or tuple(int(x) for x in version.split('-')[0].split('.')[:3]) < (8, 0, 18):
            raise RuntimeError('Use MySQL 8.0.18+ for EXPLAIN ANALYZE, invisible indexes and JSON_TABLE')
    print(f'[MySQL] Connected; server reports {version}', flush=True)
    with socket.socket() as probe:
        probe.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        probe.bind(('127.0.0.1', port))
    print(f'[Port] 127.0.0.1:{port} is available', flush=True)


if __name__ == '__main__':
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--port', type=int, default=8765)
    args, _ = cli.parse_known_args()
    try:
        check(args.port)
    except Exception as exc:
        cli.exit(1, f'Preflight failed: {exc}\nStart MySQL; copy/edit 01_Prerequisites/mysql.env.example as mysql.env in that folder if needed.\n')
