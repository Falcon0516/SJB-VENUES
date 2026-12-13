# Android Termux SMS Gateway Setup Guide

This guide configures a dedicated Android phone on your Tailscale network as a private HTTP-to-SMS relay for SJB Venue Hub (`SMS_PROVIDER=termux`).

## 1. Install Android Apps (F-Droid Only)

Do **not** install Termux from Google Play (those builds are deprecated and incompatible with `Termux:API`). Install all three from **F-Droid**:

1. **Termux**
2. **Termux:API**
3. **Termux:Boot**

Grant **SMS** permission to **Termux:API** in Android Settings, and set **Battery optimization -> Unrestricted** for Termux, Termux:API, Termux:Boot, and Tailscale.

## 2. Install Packages in Termux

```bash
pkg update && pkg upgrade -y
pkg install -y python termux-api
pip install --no-cache-dir fastapi uvicorn pydantic
```

Verify SMS permission works locally:

```bash
termux-sms-send -n "+919999999999" -s 0 "Termux SMS test"
```

## 3. Deploy Gateway Script & Boot Hook

Copy `tools/termux_sms_gateway.py` to `~/sjb-sms-gateway/termux_sms_gateway.py` on the phone, generate a strong API key, and store it in `~/.termux-sms.env`:

```bash
mkdir -p ~/sjb-sms-gateway ~/.termux/boot
# Copy tools/termux_sms_gateway.py -> ~/sjb-sms-gateway/termux_sms_gateway.py
# Copy tools/termux_boot_start.sh -> ~/.termux/boot/start-sms-gateway.sh
chmod +x ~/.termux/boot/start-sms-gateway.sh

cat > ~/.termux-sms.env <<'EOF'
TERMUX_SMS_API_KEY=replace-with-32-byte-random-hex-secret
TAILSCALE_IP=100.x.y.z
PORT=8080
EOF
chmod 600 ~/.termux-sms.env
```

> **Security**: Always bind `--host` to your Tailscale IP (`100.x.y.z`), never `0.0.0.0`, so the relay is unreachable from untrusted Wi-Fi/LAN clients. Keep `--workers 1` so `threading.Lock` serializes `termux-sms-send` calls cleanly.

## 4. Start & Verify

Start immediately (or reboot to test Termux:Boot):

```bash
bash ~/.termux/boot/start-sms-gateway.sh &
```

From the SJB Venue Hub backend host on the same Tailnet:

```bash
curl -s http://100.x.y.z:8080/healthz
curl -s -X POST http://100.x.y.z:8080/send-sms \
  -H "Content-Type: application/json" \
  -H "x-api-key: replace-with-32-byte-random-hex-secret" \
  -d '{"phone": "+919999999999", "message": "SJB Venue Hub test", "sim_slot": 0}'
```

## 5. Configure SJB Venue Hub `.env`

```dotenv
SMS_PROVIDER=termux
SMS_WEBHOOK_URL=http://100.x.y.z:8080/send-sms
SMS_PROVIDER_API_KEY=replace-with-32-byte-random-hex-secret
SMS_WEBHOOK_SIM_SLOT=0
SMS_RATE_LIMIT_SECONDS=3.0
SMS_MAX_CHARS=160
SMS_DAILY_CAP=90
```
