#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"
PROJECT_DIR="$(pwd -P)"
PORT="${PORT:-3000}"

/usr/bin/time -p test -f index.html
/usr/bin/time -p test -f style.css
/usr/bin/time -p test -f game.js

# Produce a static build inside the project rather than using worker-temp storage.
/usr/bin/time -p rm -rf dist
/usr/bin/time -p mkdir -p dist
/usr/bin/time -p cp index.html style.css game.js dist/
if [[ -d screenshots ]]; then
  /usr/bin/time -p cp -R screenshots dist/
fi

mkdir -p /home/runner/work/_temp/omgithub-web
cat > /home/runner/work/_temp/omgithub-web/deployment-output.json <<EOF
{"project":"${PROJECT_DIR}","directory":"${PROJECT_DIR}/dist"}
EOF

exec /usr/bin/time -p python3 -m http.server "$PORT" --bind 0.0.0.0 --directory dist
