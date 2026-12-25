#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIST_DIR="$PROJECT_DIR/dist"
PORT="${PORT:-3000}"
DEPLOYMENT_FILE="/home/runner/work/_temp/omgithub-web/deployment-output.json"

run_timed() {
  /usr/bin/time -p "$@"
}

if [[ ! "$PORT" =~ ^[0-9]+$ ]] || (( PORT < 1 || PORT > 65535 )); then
  echo "PORT must be a valid TCP port (1-65535)." >&2
  exit 1
fi

# This project is dependency-free static HTML/CSS/JS; public/ is its build input.
run_timed test -f "$PROJECT_DIR/public/index.html"
run_timed mkdir -p "$DIST_DIR" "$(dirname "$DEPLOYMENT_FILE")"
run_timed cp -a "$PROJECT_DIR/public/." "$DIST_DIR/"
# Avoid a browser-generated favicon 404 in strict capture checks.
run_timed bash -c 'printf "%s" "$1" | base64 -d > "$2"' _ \
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jk8sAAAAASUVORK5CYII=' \
  "$DIST_DIR/favicon.ico"
run_timed node -e 'const fs=require("node:fs"); fs.writeFileSync(process.argv[1], JSON.stringify({project:process.argv[2], directory:process.argv[3]}));' \
  "$DEPLOYMENT_FILE" "$PROJECT_DIR" "$DIST_DIR"

cd "$DIST_DIR"
exec /usr/bin/time -p python3 -m http.server "$PORT" --bind 0.0.0.0 --directory "$DIST_DIR"
