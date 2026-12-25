#!/usr/bin/env bash
set -Eeuo pipefail

PROJECT_DIR="$(/usr/bin/time -p pwd -P)"
cd "$PROJECT_DIR"
PORT="${PORT:-3000}"
[[ "$PORT" =~ ^[0-9]+$ ]] && (( PORT >= 1 && PORT <= 65535 )) || { echo "PORT must be a valid TCP port." >&2; exit 1; }
BUILD_DIR="$PROJECT_DIR/dist"
export PROJECT_DIR BUILD_DIR

/usr/bin/time -p npm ci --no-audit --no-fund
/usr/bin/time -p npm run build
[[ -f "$BUILD_DIR/index.html" && -f "$BUILD_DIR/game.js" ]] || { echo "Build did not create the required static files in $BUILD_DIR." >&2; exit 1; }

DEPLOYMENT_DIR="/home/runner/work/_temp/omgithub-web"
/usr/bin/time -p mkdir -p "$DEPLOYMENT_DIR"
/usr/bin/time -p node -e 'const fs=require("node:fs");const path=require("node:path");const project=process.env.PROJECT_DIR;const directory=path.resolve(process.env.BUILD_DIR);if(!directory.startsWith(project+path.sep))throw new Error("Built directory must remain inside the project");fs.writeFileSync("/home/runner/work/_temp/omgithub-web/deployment-output.json",JSON.stringify({project,directory},null,2)+"\n")'

cd "$BUILD_DIR"
echo "Serving $BUILD_DIR on 0.0.0.0:$PORT"
exec /usr/bin/time -p "$PROJECT_DIR/node_modules/.bin/serve" -s "$BUILD_DIR" -l "$PORT"
