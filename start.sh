#!/bin/bash
# Idempotently start the invest-easy local dev environment:
# mock external services (:9100) + FastAPI backend (:8000) + Angular frontend (:4200).
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/scripts/dev-common.sh"

# Stop any previous instances first (idempotent).
"$SCRIPT_DIR/stop.sh" >/dev/null 2>&1 || true

# --- Backend preparation ---
mkdir -p "$API_DIR/env" "$API_DIR/logs" "$API_DIR/db"
cd "$API_DIR"
if ! command -v uv >/dev/null 2>&1; then
  echo "uv is required (https://docs.astral.sh/uv/); install it and retry." >&2
  exit 1
fi
uv python install 3.15 >/dev/null 2>&1 || true
if ! uv sync --python 3.15 --frozen >/dev/null 2>&1; then
  uv sync --python 3.15
fi
if [[ -x "$API_DIR/.venv/bin/python" ]]; then
  PYTHON_BIN="$API_DIR/.venv/bin/python"
fi

if [[ ! -f "$API_DIR/env/.env" ]]; then
  cp "$API_DIR/.env.example" "$API_DIR/env/.env"
fi
# Remove retired settings that would break Settings validation (e.g. PR #16 removed akshare).
remove_env_key "$API_DIR/env/.env" "ENABLE_AK_INITIALIZATION"
ensure_env_key "$API_DIR/env/.env" "NEWS_API_KEY" "mock-key"
ensure_env_key "$API_DIR/env/.env" "DEEPSEEK_API_KEY" "mock-key"
ensure_env_key "$API_DIR/env/.env" "DEEPSEEK_API_BASE" "$MOCK_URL/v1"
ensure_env_key "$API_DIR/env/.env" "LLM_BASE_URL" "$MOCK_URL/v1"

# Ensure local frontend origins (and optional LAN origins) are allowed by CORS.
CORS_ORIGINS=(
  "http://localhost:$WEB_PORT"
  "http://127.0.0.1:$WEB_PORT"
)
if [[ -n "${LAN_IP:-}" ]]; then
  CORS_ORIGINS+=("http://$LAN_IP:$WEB_PORT" "http://$LAN_IP:$API_PORT")
fi
add_allow_origins "$API_DIR/env/.env" "${CORS_ORIGINS[@]}"
cleanup_placeholder_instrument

# --- Frontend preparation ---
# Local secrets (e.g. PRIMEUI_LICENSE) are passed via environment variables, never stored in the repo.
PRIMEUI_LICENSE="${PRIMEUI_LICENSE:-}"
# angular.json development config replaces environment.ts with environment.development.ts,
# which is gitignored and absent from the repo. Generate it locally (regenerated when the
# PrimeUI license is configured so the key never lands in tracked files).
if [[ ! -f "$WEB_DIR/src/environments/environment.development.ts" || -n "$PRIMEUI_LICENSE" ]]; then
  cat > "$WEB_DIR/src/environments/environment.development.ts" <<EOF
export const environment = {
  production: false,
  newsApiKey: '',
  apiBaseUrl: 'http://localhost:$API_PORT',
  primeUiLicense: '${PRIMEUI_LICENSE}'
};
EOF
fi
# Point frontend API_BASE_URL at the LAN IP when available so devices on the LAN can reach
# the backend. config.json is tracked, so mark it skip-worktree to keep `git status` clean.
if [[ -n "${LAN_IP:-}" ]]; then
  printf '{\n  "API_BASE_URL": "http://%s:%s"\n}\n' "$LAN_IP" "$API_PORT" > "$WEB_DIR/src/assets/config.json"
  git -C "$REPO_ROOT" update-index --skip-worktree invest-easy/src/assets/config.json 2>/dev/null || true
fi
if [[ ! -d "$WEB_DIR/node_modules" || "$WEB_DIR/package-lock.json" -nt "$WEB_DIR/node_modules/.package-lock.json" ]]; then
  if ! command -v npm >/dev/null 2>&1; then
    echo "npm is required (Node 24 recommended); install it and retry." >&2
    exit 1
  fi
  (
    cd "$WEB_DIR"
    npm ci --no-audit --no-fund >/dev/null 2>&1 || npm install --no-audit --no-fund >/dev/null 2>&1
  )
  git -C "$REPO_ROOT" checkout -- invest-easy/package-lock.json 2>/dev/null || true
fi

# --- Start mock external services (DeepSeek + NewsAPI; Futu is a PYTHONPATH stub) ---
: > "$MOCK_LOG"
MOCK_CMD=(env MOCK_PORT="$MOCK_PORT" "$PYTHON_BIN" "$MOCK_DIR/server.py")
MOCK_PID="$(spawn_detached "$MOCK_DIR" "$MOCK_LOG" "${MOCK_CMD[@]}")"
echo "$MOCK_PID" > "$MOCK_PID_FILE"
wait_for_http "mock" "$MOCK_URL/health" 30

# --- Start backend ---
: > "$API_LOG"
BACKEND_PYTHONPATH="$MOCK_DIR${PYTHONPATH:+:$PYTHONPATH}"
API_CMD=(
  env
  PYTHONPATH="$BACKEND_PYTHONPATH"
  MOCK_BASE_URL="$MOCK_URL"
  DEEPSEEK_API_BASE="$MOCK_URL/v1"
  LLM_BASE_URL="$MOCK_URL/v1"
  "$API_DIR/.venv/bin/python" -m uvicorn app.app:app
  --reload --reload-dir app --host 0.0.0.0 --port "$API_PORT"
)
API_PID="$(spawn_detached "$API_DIR" "$API_LOG" "${API_CMD[@]}")"
echo "$API_PID" > "$API_PID_FILE"
wait_for_http "backend" "$API_URL/" 90

# --- Start frontend ---
: > "$WEB_LOG"
WEB_CMD=(
  env
  PATH="$PATH"
  "$WEB_DIR/node_modules/.bin/ng" serve
  --host 0.0.0.0 --port "$WEB_PORT" --configuration development
)
WEB_PID="$(spawn_detached "$WEB_DIR" "$WEB_LOG" "${WEB_CMD[@]}")"
echo "$WEB_PID" > "$WEB_PID_FILE"
wait_for_http "frontend" "$WEB_URL/" 240

echo "invest-easy dev environment up: api=$API_URL web=$WEB_URL mock=$MOCK_URL logs=$LOG_DIR"
