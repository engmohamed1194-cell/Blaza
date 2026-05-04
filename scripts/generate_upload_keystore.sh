#!/usr/bin/env bash
# Generates a release keystore OUTSIDE the repo (never commit *.jks).
# Prerequisites: JDK keytool on PATH.
#
# Usage:
#   ./scripts/generate_upload_keystore.sh ~/secrets/blaza-upload-keystore.jks upload

set -euo pipefail

OUT_PATH="${1:-$HOME/secrets/blaza-upload-keystore.jks}"
ALIAS="${2:-upload}"

mkdir -p "$(dirname "$OUT_PATH")"

if [[ -f "$OUT_PATH" ]]; then
  echo "Refusing to overwrite existing file: $OUT_PATH"
  exit 1
fi

keytool -genkeypair -v \
  -storetype JKS \
  -keystore "$OUT_PATH" \
  -alias "$ALIAS" \
  -keyalg RSA \
  -keysize 2048 \
  -validity 10000

echo ""
echo "Keystore created at: $OUT_PATH"
echo "Next:"
echo "  1) Keep this file private; add *.jks to .gitignore if you copy it anywhere inside the repo tree."
echo "  2) Base64-encode for GitHub Secret RELEASE_KEYSTORE_BASE64 (single line):"
echo "     Linux: base64 -w0 < \"$OUT_PATH\""
echo "     macOS: base64 < \"$OUT_PATH\" | tr -d '\n'"
echo "  3) Add secrets: RELEASE_STORE_PASSWORD, RELEASE_KEY_ALIAS=$ALIAS, RELEASE_KEY_PASSWORD"
