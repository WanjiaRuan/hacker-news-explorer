"""Run the five SQL comparison files, print medians, and verify full results.
Example: .venv/bin/python 05_Index_Performance_Analysis/run_comparisons.py --repeats 6
Use --group 03 for one SQL file and --output /path/report.json to save new evidence.
"""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / '01_Prerequisites'))
from project_paths import BASE

# Editors often launch Homebrew Python instead of the project's virtual environment.
# Switch before importing database dependencies, preserving the script arguments.
if __name__ == '__main__':
    import importlib.util
    import os
    missing = [name for name in ('pymysql', 'cryptography') if importlib.util.find_spec(name) is None]
    if missing:
        environment = BASE / '.venv'
        python = environment / 'bin/python'
        if python.is_file() and Path(sys.prefix).resolve() != environment.resolve():
            print(f'[Python] Using project environment: {python}', flush=True)
            os.execv(str(python), [str(python), str(Path(__file__).resolve()), *sys.argv[1:]])
        raise SystemExit(
            'Missing dependencies: ' + ', '.join(missing) + '\n'
            'Create/install the project environment with:\n'
            f'  python3 -m venv "{environment}"\n'
            f'  "{python}" -m pip install -r "{BASE / "01_Prerequisites/requirements.txt"}"\n'
            'Then rerun this script.'
        )

import argparse
from collections import Counter
from datetime import datetime, timezone
import hashlib
import json
import platform
import statistics
from time import perf_counter
from connection import connect
from pymysql.cursors import DictCursor
from queries import active

def fingerprint(rows, ordered=False):
    # Compare row multisets; a different index may return unordered rows differently.
    encoded_rows = [json.dumps(r, sort_keys=True, default=str) for r in rows]
    encoded = encoded_rows if ordered else sorted(Counter(encoded_rows).items())
    payload = json.dumps(encoded, ensure_ascii=False).encode()
    return hashlib.sha256(payload).hexdigest()


def compare(cur, question, variants, repeats, ordered=False):
    records, expected = [], None
    for label, sql, invisible in variants:
        cur.execute("SET SESSION optimizer_switch = %s", (f'use_invisible_indexes={"on" if invisible else "off"}',))
        cur.execute(sql)
        rows = cur.fetchall()
        digest = fingerprint(rows, ordered)
        if expected is None:
            expected = digest
        if digest != expected:
            raise AssertionError(f'Results differ: {question} / {label}')
        cur.execute('EXPLAIN ANALYZE ' + sql)
        plan = next(iter(cur.fetchone().values()))
        cur.execute('EXPLAIN FORMAT=TRADITIONAL ' + sql)
        traditional = cur.fetchall()
        records.append(dict(label=label, sql=sql, invisible_indexes_enabled=invisible,
                            rows_returned=len(rows), result_sha256=digest, result_sample=rows[:3],
                            plan=plan, explain=traditional, times_ms=[]))
    # Warm-up above is excluded. Reverse the order each round to reduce order bias.
    for repetition in range(repeats):
        order = records if repetition % 2 == 0 else list(reversed(records))
        for record in order:
            enabled = 'on' if record['invisible_indexes_enabled'] else 'off'
            cur.execute('SET SESSION optimizer_switch = %s', (f'use_invisible_indexes={enabled}',))
            started = perf_counter()
            cur.execute(record['sql'])
            rows = cur.fetchall()
            elapsed = (perf_counter() - started) * 1000
            if fingerprint(rows, ordered) != expected:
                raise AssertionError(f'Result changed during timing: {question}')
            record['times_ms'].append(round(elapsed, 3))
    for record in records:
        record['median_ms'] = statistics.median(record['times_ms'])
        enabled = 'on' if record['invisible_indexes_enabled'] else 'off'
        cur.execute('SET SESSION optimizer_switch = %s', (f'use_invisible_indexes={enabled}',))
        cur.execute('EXPLAIN ANALYZE ' + record['sql'])
        record['plan_after_timing'] = next(iter(cur.fetchone().values()))
        cur.execute('EXPLAIN FORMAT=TRADITIONAL ' + record['sql'])
        record['explain_after_timing'] = cur.fetchall()
    print(question, [(r['label'], r['median_ms']) for r in records], flush=True)
    return dict(question=question, identical_results=True, order_checked=ordered, conditions=records)


def execute_script(cur, text):
    """Execute a trusted local multi-statement SQL block and consume every result set."""
    cur.execute(text)
    result_sets = []
    while True:
        if cur.description:
            result_sets.append(cur.fetchall())
        if not cur.nextset():
            break
    return result_sets


def run_file(cur, path, repeats):
    results, variants = [], []
    question = label = block = None
    lines = []
    invisible = ordered = False
    setups = []

    def flush_case():
        if variants:
            result = compare(cur, question, variants, repeats, ordered=ordered)
            result['setup_sql'] = list(setups)
            results.append(result)
            variants.clear()

    for line in path.read_text(encoding='utf-8').splitlines():
        if line == '-- BEGIN SETUP' or line == '-- BEGIN QUERY':
            block = line.removeprefix('-- BEGIN ')
            lines = []
        elif line == '-- END SETUP':
            text = '\n'.join(lines)
            execute_script(cur, text)
            setups.append(text)
            block = None
        elif line == '-- END QUERY':
            if not question or not label:
                raise ValueError(f'Missing case/variant in {path}')
            variants.append((label, '\n'.join(lines).strip().rstrip(';'), invisible))
            block = None
        elif block:
            lines.append(line)
        elif line.startswith('-- CASE: '):
            flush_case()
            question = line.removeprefix('-- CASE: ')
        elif line.startswith('-- VARIANT: '):
            label = line.removeprefix('-- VARIANT: ')
        elif line.startswith('-- INVISIBLE: '):
            invisible = line.removeprefix('-- INVISIBLE: ') == 'on'
        elif line.startswith('-- ORDERED: '):
            ordered = line.removeprefix('-- ORDERED: ') == 'true'
    flush_case()
    if not results:
        raise ValueError(f'No executable comparisons in {path}')
    return results


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('--group', choices=['01','02','03','04','05'])
    cli.add_argument('--repeats', type=int, default=6)
    cli.add_argument('--output', type=Path)
    args = cli.parse_args()
    if args.repeats < 2:
        cli.error('Use at least two repetitions')
    meta = active()
    folder = BASE / '05_Index_Performance_Analysis/SQLs'
    files = sorted(folder.glob((args.group or '') + '*.sql'))
    groups = []
    with connect(meta['database'], multi_statements=True) as db, db.cursor(DictCursor) as cur:
        cur.execute('SELECT @@SESSION.optimizer_switch AS settings, VERSION() AS version')
        original = cur.fetchone()
        try:
            for path in files:
                print(f'\n=== {path.stem} ===', flush=True)
                results = run_file(cur, path, args.repeats)
                groups.append({'file':str(path.relative_to(BASE)), 'cases':results})
                print('Case | Variant | Rows | Count value | Median ms | Identical results', flush=True)
                for result in results:
                    for condition in result['conditions']:
                        scalar = condition['result_sample'][0].get('matching_comments', '-') if condition['result_sample'] else '-'
                        print(f"{result['question']} | {condition['label']} | {condition['rows_returned']} | {scalar} | {condition['median_ms']:.3f} | PASS", flush=True)
        finally:
            cur.execute('SET SESSION optimizer_switch = %s', (original['settings'],))
    report = {'measured_at_utc':datetime.now(timezone.utc).isoformat(), 'snapshot':meta,
              'mysql_version':original['version'], 'python_version':platform.python_version(),
              'repeats_per_condition':args.repeats,
              'method':'Warm-up excluded; alternating condition order; execute+fetchall timed. Full result hashes checked every run. Before/after actual and traditional plans retained. No concurrent refresh/rebuild.',
              'groups':groups}
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(json.dumps(report,indent=2,default=str),encoding='utf-8')
        print(f'New results saved to {args.output}')
    print(f'Passed {len(groups)} groups; every condition returned identical results.')


if __name__ == '__main__':
    main()
