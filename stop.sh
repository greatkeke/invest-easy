#!/bin/bash
# Stop the invest-easy local dev backend, frontend, and mock services.
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/scripts/dev-common.sh"

stop_pidfile "$WEB_PID_FILE" "$WEB_PORT"
stop_pidfile "$API_PID_FILE" "$API_PORT"
stop_pidfile "$MOCK_PID_FILE" "$MOCK_PORT"
echo "stopped invest-easy dev environment (api:$API_PORT web:$WEB_PORT mock:$MOCK_PORT)"
