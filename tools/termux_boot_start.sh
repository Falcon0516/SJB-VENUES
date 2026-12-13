#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

# Idempotent Termux startup / Termux:Boot script for SJB Venue Hub SMS relay.
# Safe across Android force-stops and PID recycling (uses process cmdline + flock).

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

TARGET_SCRIPT="termux_sms_relay.py"
if [[ "${TERMUX_MODE:-ws_relay}" == "http" ]]; then
  TARGET_SCRIPT="termux_sms_gateway.py"
fi

# Verify actual python process rather than raw PID (prevents Android PID-reuse false positives)
if pgrep -f "[p]ython.*${TARGET_SCRIPT}" >/dev/null 2>&1; then
  exit 0
fi

cd "$GATEWAY_DIR"
if command -v setsid >/dev/null 2>&1; then
  nohup setsid python "$TARGET_SCRIPT" >>"$LOG_FILE" 2>&1 </dev/null &
else
  nohup python "$TARGET_SCRIPT" >>"$LOG_FILE" 2>&1 </dev/null &
fi
echo $! >"$PID_FILE"
