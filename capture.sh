#!/usr/bin/env bash
set -euo pipefail

: "${CAPTURE_URL:?Set CAPTURE_URL}"
: "${CAPTURE_DIR:?Set CAPTURE_DIR}"

cd "$(dirname "$0")"
/usr/bin/time -p mkdir -p "$CAPTURE_DIR"

node "${RUNTIME_DIR:?}/scripts/default-capture.mjs"

/usr/bin/time -p test -f "$CAPTURE_DIR/final-desktop.png"
/usr/bin/time -p test -f "$CAPTURE_DIR/final-mobile.png"
