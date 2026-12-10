#!/usr/bin/env sh
set -eu

REPO_ROOT="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
OPENAPI_PATH="${OPENAPI_PATH:-${REPO_ROOT}/docs/api/openapi.json}"
DART_OUT_DIR="${DART_OUT_DIR:-${REPO_ROOT}/packages/api_client/lib/src/generated}"

if [ "${1:-}" = "--check" ] || [ "${1:-}" = "--check-dart-client" ]; then
  exec python3 "${REPO_ROOT}/backend/scripts/export_openapi.py" \
    --check-dart-client \
    --output "${OPENAPI_PATH}" \
    --dart-out "${DART_OUT_DIR}"
fi

exec python3 "${REPO_ROOT}/backend/scripts/export_openapi.py" \
  --generate-dart-client \
  --output "${OPENAPI_PATH}" \
  --dart-out "${DART_OUT_DIR}"
