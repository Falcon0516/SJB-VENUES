#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

# Idempotent Termux startup / Termux:Boot script for SJB Venue Hub SMS relay.
# Keeps wake-lock active, ensures sshd runs on :8022, and runs outbound WebSocket relay.

GATEWAY_DIR="${GATEWAY_DIR:-$HOME/sjb-sms-gateway}"
ENV_FILE="${ENV_FILE:-$HOME/.termux-sms.env}"
LOG_FILE="${LOG_FILE:-$HOME/termux-sms-gateway.log}"
PID_FILE="${PID_FILE:-$HOME/.termux-sms-gateway.pid}"

if command -v termux-wake-lock >/dev/null 2>&1; then
  termux-wake-lock || true
fi

if command -v sshd >/dev/null 2>&1 && ! pgrep -x sshd >/dev/null 2>&1; then
  sshd || true
fi

if [[ -f "$ENV_FILE" ]]; then
  set -a
  # shellcheck disable=SC1090
  source "$ENV_FILE"
  set +a
fi

if [[ -z "${TERMUX_SMS_API_KEY:-}" ]]; then
  echo "ERROR: TERMUX_SMS_API_KEY must be set in $ENV_FILE" >>"$LOG_FILE"
  exit 1
fi

if [[ -f "$PID_FILE" ]]; then
  OLD_PID="$(cat "$PID_FILE" 2>/dev/null || true)"
  if [[ -n "$OLD_PID" ]] && kill -0 "$OLD_PID" 2>/dev/null; then
    exit 0
  fi
fi

TARGET_SCRIPT="termux_sms_relay.py"
if [[ "${TERMUX_MODE:-ws_relay}" == "http" ]]; then
  TARGET_SCRIPT="termux_sms_gateway.py"
fi

cd "$GATEWAY_DIR"
nohup python "$TARGET_SCRIPT" >>"$LOG_FILE" 2>&1 </dev/null &
echo $! >"$PID_FILE"
