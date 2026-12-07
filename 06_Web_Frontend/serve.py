"""Local classroom interface backed by the active Hacker News MySQL snapshot."""
import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "01_Prerequisites"))
from project_paths import BASE, DATA, CONFIG, DESIGN, SQLS, WEB, EXAMPLES, read_sql
import argparse
from datetime import date, datetime, timedelta
from decimal import Decimal
from functools import lru_cache
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
import mimetypes
import os
import subprocess
from threading import Lock, Thread
from urllib.parse import parse_qs, urlsplit

from pymysql.cursors import DictCursor
from build import BASE, DATA, UTC, connect
import classroom
import demo
from full_tree import rank_tree, snapshot
from queries import active, args_for, query

refresh_lock = Lock()
refresh_state = {"status": "idle", "message": ""}


def refresh(end):
    try:
        for script, label in (("collect.py", "Collecting daily archives"), ("build.py", "Building the MySQL snapshot")):
            with refresh_lock:
                refresh_state["message"] = label
            subprocess.run([sys.executable, str(BASE / "02_Data_Collection" / script), "--end", end, "--days", "30"], check=True)
        result = {"status": "done", "message": "Snapshot updated"}
    except Exception as exc:
        result = {"status": "failed", "message": str(exc)}
    with refresh_lock:
        refresh_state.update(result)


def start_refresh():
    if os.getenv("HN_SNAPSHOT_FILE"):
        raise ValueError("Refresh is disabled while inspecting a selected snapshot. Unset HN_SNAPSHOT_FILE and restart to use the active database.")
    with refresh_lock:
        end = datetime.now(UTC).date().isoformat()
        if refresh_state["status"] != "running":
            if active()["end_exclusive"] == end:
                refresh_state.update(status="done", message="Snapshot already covers the latest complete UTC day")
            else:
                refresh_state.update(status="running", message="Starting collection")
                Thread(target=refresh, args=(end,), daemon=True).start()
        return dict(refresh_state)


@lru_cache(maxsize=12)
def heat(database, snapshot_id, start, end, days, mode):
    with connect(database) as db, db.cursor(DictCursor) as cur:
        return query(cur, mode, args_for(days=days, meta={"start": start, "end_exclusive": end}))


def positive(value):
    number = int(value)
    if number < 0:
        raise ValueError("Expected a nonnegative number")
    return number


def read_api(path, fields):
    meta = active()
    if path == "meta":
        return meta
    if path == "refresh":
        with refresh_lock:
            return dict(refresh_state)
    days = int(fields.get("days", 7))
    source = fields.get("source", "overall")
    if days not in (7, 30) or source not in ("overall", "title", "comment"):
        raise ValueError("Invalid search window or source")
    if path == "heat":
        mode = fields.get("mode", "rising")
        if mode not in ("rising", "steady"):
            raise ValueError("Unknown heat measure")
        return heat(meta["database"], meta.get("snapshot", meta["database"]), meta["start"], meta["end_exclusive"], days, mode)
    term = fields.get("q", "").strip()
    extra = fields.get("extra", "").strip()
    if len(term) > 160 or len(extra) > 160:
        raise ValueError("Search terms must be at most 160 characters")
    with connect(meta["database"]) as db, db.cursor(DictCursor) as cur:
        if path.startswith("demo-") or path in ("schema", "run"):
            classroom.require_demo_window(meta)
        if path == "demo-diagram":
            return demo.diagram(cur, meta)
        if path == "demo-benchmark":
            return demo.benchmark(cur)
        if path in ("demo-summary", "demo-trend", "demo-step") and not term:
            raise ValueError("Enter a word or phrase.")
        if path == "demo-step":
            return demo.trend_step(cur, meta, fields.get("day", "2026-11-18"), term,
                                   fields.get("step", "lookup"), fields.get("run") == "1")
        if path == "demo-summary":
            return demo.summary(cur, meta, term)
        if path == "demo-trend":
            return demo.trend(cur, meta, fields.get("day", "2026-11-18"), term)
        if path == "schema":
            return classroom.schema(cur, meta)
        if path == "run":
            return classroom.run(cur, fields.get("case"))
        if path == "topic":
            if not term:
                raise ValueError("Enter a search term")
            params = args_for(q=term, extra=extra, days=days, source=source, meta=meta, end_at=fields.get("end"))
            selected = fields.get("day")
            if selected and not params["start"] <= date.fromisoformat(selected) < params["end"]:
                raise ValueError("Selected day falls outside the window")
            filtered = args_for(q=term, extra=extra, days=days, source=source, meta=meta, end_at=fields.get("end"), day=selected,
                                minimum=positive(fields.get("minimum", 0)),
                                min_matched_comments=positive(fields.get("matched", 0)))
            daily = query(cur, "trend", dict(params, source="overall"))
            return {"start": params["start"], "end": params["end"], "daily_totals": daily,
                    "trend": [row for row in daily if source == "overall" or row["kind"] == source],
                    "related": query(cur, "related", filtered),
                    "concentration": query(cur, "concentration", filtered),
                    "stories": query(cur, "stories", filtered)}
        if path == "thread":
            sid = positive(fields["sid"])
            cur.execute("SELECT story_id, title, author, created_at, reported_comment_count FROM STORIES WHERE story_id = %s", (sid,))
            story = cur.fetchone()
            if not story:
                raise ValueError("Unknown story")
            if fields.get("full") == "1" or (DATA / "full_threads" / f"{sid}.json.gz").exists():
                snap = snapshot(sid)
                return {"story": story, "nodes": snap["rows"], "branches": rank_tree(cur, snap),
                        "scope": "Full thread archive", "missing": len(snap["missing"])}
            cur.execute(read_sql("07_thread_comments.sql"), {"sid": sid})
            nodes = cur.fetchall()
            return {"story": story, "nodes": nodes, "branches": query(cur, "branches", {"sid": sid}),
                    "scope": "MySQL snapshot", "missing": None}
    raise ValueError("Unknown endpoint")


def serialize(value):
    if isinstance(value, (datetime, date)):
        return value.isoformat()
    if isinstance(value, Decimal):
        return float(value)
    raise TypeError(type(value).__name__)


class Handler(BaseHTTPRequestHandler):
    def send_body(self, status, content, mime):
        self.send_response(status)
        self.send_header("Content-Type", mime)
        self.send_header("Content-Length", str(len(content)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(content)

    def send_json(self, status, obj):
        self.send_body(status, json.dumps(obj, default=serialize).encode(), "application/json; charset=utf-8")

    def do_GET(self):
        url = urlsplit(self.path)
        if url.path == "/demo":
            self.send_body(200, (WEB / "demo.html").read_bytes(), "text/html; charset=utf-8")
            return
        if url.path in ("/", "/app.js", "/classroom.js", "/style.css", "/demo.js", "/demo.css", "/explore-home.jpg"):
            file = WEB / (url.path[1:] or "index.html")
            self.send_body(200, file.read_bytes(), mimetypes.guess_type(file)[0])
            return
        if not url.path.startswith("/api/"):
            self.send_error(404)
            return
        try:
            result = read_api(url.path[5:], {k: v[-1] for k, v in parse_qs(url.query).items()})
        except (KeyError, ValueError) as exc:
            self.send_json(400, {"error": str(exc)})
        except Exception as exc:
            self.log_error("%s", exc)
            self.send_json(503, {"error": "Could not load data. Check the local service and try again."})
        else:
            self.send_json(200, result)

    def do_POST(self):
        if urlsplit(self.path).path == "/api/demo-pipeline":
            if self.headers.get("X-Explorer") != "demo" or self.headers.get("Origin") != f"http://{self.headers.get('Host')}":
                self.send_json(403, {"error": "Open the pipeline in the local demo."})
                return
            try:
                classroom.require_demo_window(active())
                with connect(active()["database"]) as db, db.cursor(DictCursor) as cur:
                    self.send_json(200, demo.pipeline(cur))
            except ValueError as exc:
                self.send_json(400, {"error": str(exc)})
            except Exception as exc:
                self.log_error("%s", exc)
                self.send_json(503, {"error": "Pipeline failed. Check the archive and MySQL connection."})
            return
        if urlsplit(self.path).path != "/api/refresh":
            self.send_json(404, {"error": "Unknown POST endpoint"})
            return
        if self.headers.get("Origin") != f"http://{self.headers.get('Host')}" or self.headers.get("X-Explorer") != "refresh":
            self.send_json(403, {"error": "Refresh must be started from the local explorer"})
            return
        try:
            self.send_json(200, start_refresh())
        except ValueError as exc:
            self.send_json(400, {"error": str(exc)})


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--port", type=int, default=8765)
    port = parser.parse_args().port
    # Fail with an actionable message before opening a blank interface.
    try:
        metadata = active()
        with connect(metadata["database"]):
            pass
    except Exception as exc:
        parser.exit(1, f"Cannot start Explorer: {exc}\nRun start.command to check the environment and build the frozen dataset.\n")
    with ThreadingHTTPServer(("127.0.0.1", port), Handler) as server:
        print(f"HN Discussion Explorer: http://127.0.0.1:{port}", flush=True)
        server.serve_forever()
