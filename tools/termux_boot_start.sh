#!/data/data/com.termux/files/usr/bin/bash
set -euo pipefail

# Termux:Boot startup script for SJB Venue Hub SMS gateway.
# Copy to ~/.termux/boot/start-sms-gateway.sh and chmod +x.

termux-wake-lock

GATEWAY_DIR="${GATEWAY_DIR:-$HOME/sjb-sms-gateway}"
ENV_FILE="${ENV_FILE:-$HOME/.termux-sms.env}"
LOG_FILE="${LOG_FILE:-$HOME/termux-sms-gateway.log}"
PORT="${PORT:-8080}"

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

TAILSCALE_IP="${TAILSCALE_IP:-$(tailscale ip -4 2>/dev/null | head -n 1 || true)}"
if [[ -z "$TAILSCALE_IP" ]]; then
  echo "ERROR: Could not determine Tailscale IPv4 address (set TAILSCALE_IP or start Tailscale)." >>"$LOG_FILE"
  exit 1
fi

cd "$GATEWAY_DIR"
exec uvicorn termux_sms_gateway:app \
  --host "$TAILSCALE_IP" \
  --port "$PORT" \
  --workers 1 \
  >>"$LOG_FILE" 2>&1
