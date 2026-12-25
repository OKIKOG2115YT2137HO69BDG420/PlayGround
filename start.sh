#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$PROJECT_DIR"
PORT="${PORT:-3000}"
export PORT

run() {
  /usr/bin/time -p "$@"
}

if [[ -f package.json ]]; then
  if [[ ! -d node_modules ]]; then
    if [[ -f package-lock.json ]]; then
      run npm ci --no-audit --no-fund
    else
      run npm install --no-audit --no-fund
    fi
  fi
  if node -e "const p=require('./package.json'); process.exit(p.scripts?.build ? 0 : 1)"; then
    run npm run build
  fi
  if [[ -f dist/index.html ]]; then
    STATIC_DIR="$PROJECT_DIR/dist"
  elif [[ -f build/index.html ]]; then
    STATIC_DIR="$PROJECT_DIR/build"
  elif [[ -f out/index.html ]]; then
    STATIC_DIR="$PROJECT_DIR/out"
  elif [[ -f index.html ]]; then
    STATIC_DIR="$PROJECT_DIR"
  else
    echo "Build completed but no static index.html was found (checked dist/, build/, out/, and project root)." >&2
    exit 1
  fi
elif [[ -f dist/index.html ]]; then
  STATIC_DIR="$PROJECT_DIR/dist"
elif [[ -f index.html ]]; then
  STATIC_DIR="$PROJECT_DIR"
else
  echo "No static index.html or package.json exists in $PROJECT_DIR; cannot build or serve this project." >&2
  exit 1
fi

STATIC_DIR="$(cd "$STATIC_DIR" && pwd)"
case "$STATIC_DIR/" in
  "$PROJECT_DIR/"*) ;;
  *) echo "Static output must be inside $PROJECT_DIR (found $STATIC_DIR)." >&2; exit 1 ;;
esac

WEB_META_DIR="${OPENCODE_WEB_DIR:-/home/runner/work/_temp/omgithub-web}"
run mkdir -p "$WEB_META_DIR"
run node - "$PROJECT_DIR" "$STATIC_DIR" "$WEB_META_DIR/deployment-output.json" <<'NODE'
const fs = require('node:fs')
const [project, directory, output] = process.argv.slice(2)
fs.writeFileSync(output, JSON.stringify({ project, directory }, null, 2) + '\n')
NODE

run node - "$STATIC_DIR" <<'NODE'
const fs = require('node:fs')
const http = require('node:http')
const path = require('node:path')
const root = path.resolve(process.argv[2])
const port = Number(process.env.PORT || 3000)
const mime = {
  '.html': 'text/html; charset=utf-8', '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8', '.mjs': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8', '.svg': 'image/svg+xml',
  '.png': 'image/png', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg',
  '.webp': 'image/webp', '.ico': 'image/x-icon', '.woff': 'font/woff',
  '.woff2': 'font/woff2'
}
http.createServer((req, res) => {
  let pathname
  try { pathname = decodeURIComponent(new URL(req.url, 'http://localhost').pathname) }
  catch { res.writeHead(400).end('Bad request'); return }
  const candidate = path.resolve(root, `.${pathname}`)
  if (candidate !== root && !candidate.startsWith(root + path.sep)) {
    res.writeHead(403).end('Forbidden'); return
  }
  let file = candidate
  try {
    if (fs.statSync(file).isDirectory()) file = path.join(file, 'index.html')
  } catch {}
  if (!fs.existsSync(file) || !fs.statSync(file).isFile()) file = path.join(root, 'index.html')
  fs.readFile(file, (error, data) => {
    if (error) { res.writeHead(404).end('Not found'); return }
    res.writeHead(200, { 'Content-Type': mime[path.extname(file).toLowerCase()] || 'application/octet-stream', 'Cache-Control': 'no-cache' })
    res.end(data)
  })
}).listen(port, '0.0.0.0', () => console.log(`Serving ${root} on 0.0.0.0:${port}`))
NODE
