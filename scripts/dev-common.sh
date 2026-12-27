#!/bin/bash
# Shared configuration and helpers for invest-easy local development scripts.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
API_DIR="$REPO_ROOT/invest-easy-webapi"
WEB_DIR="$REPO_ROOT/invest-easy"
MOCK_DIR="$REPO_ROOT/dev/mocks"
DEV_DIR="$REPO_ROOT/.dev"
LOG_DIR="$DEV_DIR/logs"
RUN_DIR="$DEV_DIR/run"
API_LOG="$LOG_DIR/api.log"
WEB_LOG="$LOG_DIR/web.log"
MOCK_LOG="$LOG_DIR/mock.log"
API_PID_FILE="$RUN_DIR/api.pid"
WEB_PID_FILE="$RUN_DIR/web.pid"
MOCK_PID_FILE="$RUN_DIR/mock.pid"
API_PORT="${API_PORT:-8000}"
WEB_PORT="${WEB_PORT:-4200}"
MOCK_PORT="${MOCK_PORT:-9100}"

# Prefer a user-local toolchain (uv, Node 24) when present.
if [[ -d "$HOME/.local/bin" ]]; then
  export PATH="$HOME/.local/bin:$PATH"
fi

# Python used only for stdlib helpers (env file edits, detached spawning).
# Pick the first interpreter that actually runs; /usr/bin/python3 can be blocked
# on macOS until the Xcode license is accepted, so prefer uv-managed Pythons.
resolve_python() {
  local candidates=()
  local path_python
  path_python="$(command -v python3 || true)"
  [[ -n "${PYTHON_BIN:-}" ]] && candidates+=("$PYTHON_BIN")
  [[ -n "$path_python" ]] && candidates+=("$path_python")
  if command -v uv >/dev/null 2>&1; then
    local uv_python
    uv_python="$(uv python find 3.15 2>/dev/null || true)"
    [[ -n "$uv_python" ]] && candidates+=("$uv_python")
  fi
  candidates+=(
    "$HOME/.local/bin/python3"
    "$HOME/.local/bin/python3.15"
    "$HOME/.local/bin/python3.12"
    "$API_DIR/.venv/bin/python"
    "/usr/bin/python3"
  )
  local candidate
  for candidate in "${candidates[@]}"; do
    if [[ -n "$candidate" && -x "$candidate" ]] && "$candidate" -c 'import sys' >/dev/null 2>&1; then
      printf '%s' "$candidate"
      return 0
    fi
  done
  return 1
}
PYTHON_BIN="$(resolve_python || true)"
if [[ -z "$PYTHON_BIN" ]]; then
  PYTHON_BIN="$API_DIR/.venv/bin/python"
fi

# LAN IP for phone/other-device access (empty if offline or unavailable).
detect_lan_ip() {
  if [[ -n "${LAN_IP:-}" ]]; then
    printf '%s' "$LAN_IP"
    return 0
  fi
  if command -v ipconfig >/dev/null 2>&1; then
    ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null || true
  elif command -v hostname >/dev/null 2>&1; then
    hostname -I 2>/dev/null | awk '{print $1}' || true
  fi
}
LAN_IP="$(detect_lan_ip || true)"
if [[ ! "$LAN_IP" =~ ^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  LAN_IP=""
fi

API_URL="http://localhost:$API_PORT"
WEB_URL="http://localhost:$WEB_PORT"
MOCK_URL="http://127.0.0.1:$MOCK_PORT"

mkdir -p "$LOG_DIR" "$RUN_DIR"

# Spawn a detached process group and print its leader PID.
# Usage: spawn_detached <cwd> <logfile> <cmd> [args...]
spawn_detached() {
  local cwd="$1" logfile="$2"
  shift 2
  "$PYTHON_BIN" - "$cwd" "$logfile" "$@" <<'PY'
import os, subprocess, sys
cwd, logfile = sys.argv[1], sys.argv[2]
cmd = sys.argv[3:]
with open(logfile, "ab") as out:
    p = subprocess.Popen(
        cmd,
        cwd=cwd,
        stdin=subprocess.DEVNULL,
        stdout=out,
        stderr=subprocess.STDOUT,
        start_new_session=True,
    )
print(p.pid)
PY
}

# List PIDs listening on a TCP port (best effort, portable fallback).
listeners_on_port() {
  local port="$1"
  if command -v lsof >/dev/null 2>&1; then
    lsof -tiTCP:"$port" -sTCP:LISTEN 2>/dev/null || true
  elif command -v fuser >/dev/null 2>&1; then
    fuser -n tcp "$port" 2>/dev/null | tr -s ' ' '\n' | grep -E '^[0-9]+$' || true
  elif command -v ss >/dev/null 2>&1; then
    ss -ltnp "sport = :$port" 2>/dev/null | grep -oE 'pid=[0-9]+' | cut -d= -f2 || true
  fi
}

# Kill a stored process group (and its port listeners as fallback).
# Usage: stop_pidfile <pidfile> <port>
stop_pidfile() {
  local pidfile="$1" port="$2"
  if [[ -f "$pidfile" ]]; then
    local pid
    pid="$(cat "$pidfile" 2>/dev/null || true)"
    if [[ -n "${pid:-}" ]] && kill -0 "$pid" 2>/dev/null; then
      kill -TERM -- "-$pid" 2>/dev/null || kill -TERM "$pid" 2>/dev/null || true
      for _ in $(seq 1 20); do
        kill -0 "$pid" 2>/dev/null || break
        sleep 0.25
      done
      kill -KILL -- "-$pid" 2>/dev/null || kill -KILL "$pid" 2>/dev/null || true
    fi
    rm -f "$pidfile"
  fi
  local listeners
  listeners="$(listeners_on_port "$port")"
  if [[ -n "$listeners" ]]; then
    kill -TERM $listeners 2>/dev/null || true
    for _ in $(seq 1 10); do
      listeners="$(listeners_on_port "$port")"
      [[ -z "$listeners" ]] && break
      sleep 0.25
    done
    listeners="$(listeners_on_port "$port")"
    [[ -n "$listeners" ]] && kill -KILL $listeners 2>/dev/null || true
  fi
}

# Remove the old placeholder instrument used before the Futu mock existed.
cleanup_placeholder_instrument() {
  "$API_DIR/.venv/bin/python" - "$API_DIR/db/easy.db" <<'PY'
import os, sqlite3, sys
db = sys.argv[1]
if not os.path.exists(db):
    sys.exit(0)
conn = sqlite3.connect(db)
try:
    tables = {r[0] for r in conn.execute("select name from sqlite_master where type='table'")}
    if "instruments" in tables:
        conn.execute("delete from instruments where code='SANDBOX.PLACEHOLDER'")
        conn.commit()
finally:
    conn.close()
PY
}

# Remove a key (and its line) from env/.env if present. Idempotent.
remove_env_key() {
  local file="$1" key="$2"
  [[ -f "$file" ]] || return 0
  "$PYTHON_BIN" - "$file" "$key" <<'PY'
import sys
path, key = sys.argv[1], sys.argv[2]
try:
    lines = open(path, encoding="utf-8").read().splitlines()
except FileNotFoundError:
    sys.exit(0)
out = [line for line in lines if not line.startswith(key + "=")]
if out != lines:
    open(path, "w", encoding="utf-8").write("\n".join(out) + ("\n" if out else ""))
PY
}

# Ensure a key in env/.env is non-empty; fill with mock value only when blank.
ensure_env_key() {
  local file="$1" key="$2" value="$3"
  "$PYTHON_BIN" - "$file" "$key" "$value" <<'PY'
import sys
path, key, value = sys.argv[1], sys.argv[2], sys.argv[3]
try:
    lines = open(path, encoding="utf-8").read().splitlines()
except FileNotFoundError:
    lines = []
found = False
out = []
for line in lines:
    if line.startswith(key + "="):
        found = True
        current = line.split("=", 1)[1].strip()
        if not current:
            line = f"{key}={value}"
    out.append(line)
if not found:
    out.append(f"{key}={value}")
open(path, "w", encoding="utf-8").write("\n".join(out) + "\n")
PY
}

# Ensure every given origin is present in ALLOW_ORIGINS in env/.env.
add_allow_origins() {
  local file="$1"
  shift
  "$PYTHON_BIN" - "$file" "$@" <<'PY'
import sys
path, origins = sys.argv[1], sys.argv[2:]
try:
    lines = open(path, encoding="utf-8").read().splitlines()
except FileNotFoundError:
    lines = []
found = False
out = []
for line in lines:
    if line.startswith("ALLOW_ORIGINS="):
        found = True
        current = [x.strip() for x in line.split("=", 1)[1].split(",") if x.strip()]
        for origin in origins:
            if origin not in current:
                current.append(origin)
        line = "ALLOW_ORIGINS=" + ",".join(current)
    out.append(line)
if not found:
    out.append("ALLOW_ORIGINS=" + ",".join(origins))
open(path, "w", encoding="utf-8").write("\n".join(out) + "\n")
PY
}

wait_for_http() {
  local name="$1" url="$2" timeout="$3" start end
  start="$(date +%s)"
  end=$((start + timeout))
  while [[ "$(date +%s)" -lt "$end" ]]; do
    if curl -fsS -m 3 -o /dev/null "$url" 2>/dev/null; then
      echo "$name ready at $url after $(( $(date +%s) - start ))s"
      return 0
    fi
    sleep 1
  done
  echo "$name failed to become ready at $url within ${timeout}s" >&2
  return 1
}
