#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"

run_timed() {
  local label="$1"
  shift
  echo "[capture] $label"
  /usr/bin/time -f "[time] $label real=%e user=%U sys=%S" "$@"
}

if [[ -z "${CAPTURE_URL:-}" || -z "${CAPTURE_DIR:-}" ]]; then
  echo "[capture] CAPTURE_URL and CAPTURE_DIR are required" >&2
  exit 1
fi

mkdir -p "$CAPTURE_DIR"

RUNTIME_DIR="${RUNTIME_DIR:-/home/runner/work/_temp/omgithub-runtime}"
run_timed "capture desktop and mobile" env CAPTURE_URL="$CAPTURE_URL" CAPTURE_DIR="$CAPTURE_DIR" node "$RUNTIME_DIR/scripts/default-capture.mjs"

if [[ ! -s "$CAPTURE_DIR/final-desktop.png" || ! -s "$CAPTURE_DIR/final-mobile.png" ]]; then
  echo "[capture] required screenshot is missing or empty" >&2
  exit 1
fi

file "$CAPTURE_DIR/final-desktop.png" "$CAPTURE_DIR/final-mobile.png"
