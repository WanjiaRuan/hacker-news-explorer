#!/bin/bash
# Start MySQL first. Double-click this file, or ./start.command [--port 8766] [--no-browser].
# --rebuild restores the submitted UTC window from local data; normal startup does not download.
set -euo pipefail
cd -- "$(dirname -- "$0")"
export PYTHONDONTWRITEBYTECODE=1
trap 'echo "Startup failed. See the error above."; if [[ -t 0 ]]; then read -r -p "Press Enter to close..."; fi' ERR
echo "[Setup] Project directory: $PWD"
if [[ -f 01_Prerequisites/mysql.env ]]; then
    echo "[Setup] Loading 01_Prerequisites/mysql.env"
    source 01_Prerequisites/mysql.env
else
    echo "[Setup] Using environment variables / default MySQL socket settings"
fi
if [[ ! -x .venv/bin/python ]]; then
    echo "[Python] Creating .venv with python3"
    python3 -m venv .venv
else
    echo "[Python] Using existing .venv"
fi
echo "[Dependencies] Checking requirements"
if ! .venv/bin/python -c 'import pymysql, cryptography; from importlib.metadata import version; assert version("PyMySQL") == "1.2.4"' >/dev/null 2>&1; then
    echo "[Dependencies] Installing 01_Prerequisites/requirements.txt"
    .venv/bin/python -m ensurepip --upgrade
    .venv/bin/python -m pip install -r 01_Prerequisites/requirements.txt
else
    echo "[Dependencies] Ready"
fi
.venv/bin/python 01_Prerequisites/check_environment.py "$@"
.venv/bin/python 06_Web_Frontend/run.py "$@"
