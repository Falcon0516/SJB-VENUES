# Android Termux SMS Gateway Setup Guide

This guide configures a dedicated Android phone on your Tailscale network as a private HTTP-to-SMS relay for SJB Venue Hub (`SMS_PROVIDER=termux`).

## 1. Install Android Apps (F-Droid Only)

Do **not** install Termux from Google Play (those builds are deprecated and incompatible with `Termux:API`). Install from **F-Droid**:

1. **Termux**
2. **Termux:API**
3. **Termux:Boot** *(optional, for auto-start after device reboot)*

Grant **SMS** and **Phone** permissions to **Termux:API** in Android Settings (if greyed out on Android 14–16, tap `⋮` → *Allow restricted settings* first), and set **Battery optimization → Unrestricted** for **Termux**, **Termux:API**, and **Tailscale**.

## 2. Install Packages in Termux

No Rust/pip builds are required — `tools/termux_sms_gateway.py` runs purely on the Python standard library:

```bash
pkg update && pkg upgrade -y
pkg install -y python termux-api
```

Verify SMS permission works locally:

```bash
termux-sms-send -n "+919999999999" "Termux SMS test"
```

## 3. Deploy Gateway Script, Auto-Start on Open & Boot Hook

Copy `tools/termux_sms_gateway.py` to `~/sjb-sms-gateway/termux_sms_gateway.py` and `tools/termux_boot_start.sh` to `~/.termux/boot/start-sms-gateway.sh` (`chmod +x`), create `~/.termux-sms.env`, and source `start-sms-gateway.sh` in `~/.bashrc` so opening Termux immediately wakes the gateway:

```bash
mkdir -p ~/sjb-sms-gateway ~/.termux/boot
chmod +x ~/.termux/boot/start-sms-gateway.sh

cat > ~/.termux-sms.env <<'EOF'
TERMUX_SMS_API_KEY=replace-with-32-byte-random-hex-secret
TERMUX_SMS_HOST=0.0.0.0
TERMUX_SMS_PORT=8080
TERMUX_FORCE_SIM_SLOT=0
EOF
chmod 600 ~/.termux-sms.env
```

Add idempotent auto-start to `~/.bashrc` (and ensure `~/.bash_profile` sources `~/.bashrc`):

```bash
bash "$HOME/.termux/boot/start-sms-gateway.sh"
```

## 4. Verify Over Tailscale

From your VPS / backend host on the same Tailnet:

```bash
curl -s http://100.90.235.90:8080/healthz
curl -s -X POST http://100.90.235.90:8080/send-sms \
  -H "Content-Type: application/json" \
  -H "x-api-key: replace-with-32-byte-random-hex-secret" \
  -d '{"phone": "+919999999999", "message": "SJB Venue Hub test"}'
```

## 5. Configure SJB Venue Hub `.env` (Local & VPS)

Make sure the VPS (`187.127.150.33`) is joined to the same Tailscale network (`tailscale up`) so its Docker containers can reach `100.90.235.90:8080`:

```dotenv
SMS_PROVIDER=termux
SMS_WEBHOOK_URL=http://100.90.235.90:8080/send-sms
SMS_PROVIDER_API_KEY=replace-with-32-byte-random-hex-secret
SMS_WEBHOOK_SIM_SLOT=0
SMS_RATE_LIMIT_SECONDS=3.0
SMS_MAX_CHARS=160
SMS_DAILY_CAP=90
```
