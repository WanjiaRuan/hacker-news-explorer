"""Boundary checks that do not need MySQL or internet access."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "01_Prerequisites"))
from project_paths import BASE, DATA, CONFIG, DESIGN, SQLS, WEB, EXAMPLES, read_sql
from datetime import date, datetime, timezone
import tempfile
import unittest
from unittest.mock import patch

import build
import classroom
import collect
import serve
from run_comparisons import fingerprint
from queries import args_for, make_sql


class CoreChecks(unittest.TestCase):
    def test_collection_reuses_daily_file_without_network(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(collect, 'DATA', Path(tmp)), patch.object(collect, 'interval') as fetch:
            path = Path(tmp) / 'daily/2026-11-13-comment.json.gz'
            collect.atomic_json(path, [{'objectID': '123'}])
            collect.collect((date(2026, 11, 13), 'comment', False))
            fetch.assert_not_called()

    def test_refresh_uses_relocated_collection_and_build_scripts(self):
        with patch.object(serve.subprocess, 'run') as run, patch.dict(serve.refresh_state, status='running', message=''):
            serve.refresh('2026-12-05')
            self.assertEqual(len(run.call_args_list), 2)
            scripts = [Path(c.args[0][1]) for c in run.call_args_list]
            self.assertEqual([p.name for p in scripts], ['collect.py', 'build.py'])
            self.assertTrue(all(p.parent.name == '02_Data_Collection' and p.is_file() for p in scripts))
            self.assertEqual(serve.refresh_state['status'], 'done')

    def test_refresh_skips_an_already_current_utc_window(self):
        with patch.object(serve, 'datetime') as clock, patch.object(serve, 'active', return_value={'end_exclusive':'2026-12-05'}), patch.object(serve, 'Thread') as worker, patch.dict(serve.os.environ, {'HN_SNAPSHOT_FILE':''}), patch.dict(serve.refresh_state, status='idle', message=''):
            clock.now.return_value = datetime(2026, 12, 5, 12, tzinfo=timezone.utc)
            self.assertEqual(serve.start_refresh()['status'], 'done')
            worker.assert_not_called()

    def test_overlapping_phrases_and_repeated_mentions(self):
        counts = build.tokens('Open source code. Claude Code, Claude Code!')
        self.assertEqual(counts['open source'], 1)
        self.assertEqual(counts['source code'], 1)
        self.assertEqual(counts['claude code'], 2)

    def test_clean_html_preserves_unicode(self):
        self.assertEqual(build.clean('<p>中文 &amp; café</p>'), '中文 & café')

    def test_unavailable_item_is_reproducible_offline(self):
        with tempfile.TemporaryDirectory() as tmp, patch.object(build, 'DATA', Path(tmp)), patch.object(build, 'get', return_value=None) as get:
            build.official.cache_clear()
            self.assertIsNone(build.official(123))
            self.assertIsNone(build.official(123, offline=True))
            get.assert_called_once()
            self.assertIsNone(collect.read(Path(tmp) / 'context_items/123.json.gz'))
        build.official.cache_clear()

    def test_short_window_uses_actual_days(self):
        p = args_for(days=30, meta={'start': '2026-11-20', 'end_exclusive': '2026-11-24'})
        self.assertEqual(p['days'], 4)
        self.assertEqual(p['start'], date(2026, 11, 20))

    def test_outside_day_rejected(self):
        with self.assertRaisesRegex(ValueError, 'outside'):
            args_for(day='2026-11-01', meta={'start': '2026-11-20', 'end_exclusive': '2026-11-24'})

    def test_one_day_heat_rejected(self):
        p = args_for(days=1, meta={'start': '2026-11-20', 'end_exclusive': '2026-11-24'})
        with self.assertRaisesRegex(ValueError, 'two complete days'):
            make_sql(None, 'rising', p)

    def test_historical_demo_window_is_explicit(self):
        classroom.require_demo_window({'start': '2026-10-25', 'end_exclusive': '2026-11-24'})
        for meta in ({'start': '2026-11-15', 'end_exclusive': '2026-11-24'},
                     {'start': '2026-10-01', 'end_exclusive': '2026-11-01'}):
            with self.assertRaises(ValueError):
                classroom.require_demo_window(meta)

    def test_results_compare_as_multisets(self):
        a, b = {'id': 1}, {'id': 2}
        self.assertEqual(fingerprint([a, b]), fingerprint([b, a]))
        self.assertNotEqual(fingerprint([a, a, b]), fingerprint([a, b]))

    def test_sorted_query_checks_order_too(self):
        a, b = {'id': 1}, {'id': 2}
        self.assertNotEqual(fingerprint([a, b], ordered=True), fingerprint([b, a], ordered=True))

    def test_collection_splits_capped_interval(self):
        responses = [{'hits': [], 'nbHits': 1000},
                     {'hits': [{'objectID': '1'}], 'nbHits': 1},
                     {'hits': [{'objectID': '2'}], 'nbHits': 1}]
        with patch.object(collect, 'get', side_effect=responses) as get:
            self.assertEqual(collect.interval('comment', 0, 4), [{'objectID': '1'}, {'objectID': '2'}])
            self.assertEqual(get.call_count, 3)


if __name__ == '__main__':
    unittest.main()
