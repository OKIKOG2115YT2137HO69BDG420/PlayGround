#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
PROJECT_DIR="$(pwd)"
PORT="${PORT:-3000}"
DIST_DIR="$PROJECT_DIR/dist"
METADATA_DIR="${OPENCODE_WEB_DIR:-/home/runner/work/_temp/omgithub-web}"

run_timed() {
  local label="$1"
  shift
  echo "[start] $label"
  /usr/bin/time -f "[time] $label real=%e user=%U sys=%S" "$@"
}

mkdir -p "$DIST_DIR" "$METADATA_DIR"
run_timed "build static site" bash -c 'rm -rf "$1" && cp -R "$2" "$1"' _ "$DIST_DIR" "$PROJECT_DIR/public"

python3 - <<PY
import json
from pathlib import Path

project = Path("$PROJECT_DIR").resolve()
directory = Path("$DIST_DIR").resolve()
metadata = Path("$METADATA_DIR") / "deployment-output.json"
metadata.write_text(json.dumps({"project": str(project), "directory": str(directory)}), encoding="utf-8")
PY

if [[ ! -f "$DIST_DIR/index.html" ]]; then
  echo "[start] rendered build is missing index.html" >&2
  exit 1
fi

exec /usr/bin/time -f '[time] serve real=%e user=%U sys=%S' python3 -m http.server "$PORT" --bind 0.0.0.0 --directory "$DIST_DIR"
