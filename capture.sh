#!/usr/bin/env bash
set -Eeuo pipefail

cd "$(dirname "$0")"

: "${CAPTURE_URL:?Set CAPTURE_URL}" 
: "${CAPTURE_DIR:?Set CAPTURE_DIR}"

/usr/bin/time -p mkdir -p "$CAPTURE_DIR"

cat > /tmp/omgithub-capture.mjs <<'EOF'
import { chromium } from 'playwright';
EOF

SCRIPT_PATH="$PWD/.capture-temp.mjs"
cat > "$SCRIPT_PATH" <<'EOF'
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { createRequire } from 'node:module';

const runtime = join(process.env.HOME, '.local/share/omgithub-playwright');
const require = createRequire(join(runtime, 'package.json'));
const { chromium } = require('playwright');

const url = process.env.CAPTURE_URL;
const output = process.env.CAPTURE_DIR;
const isLinux = process.platform === 'linux';
const config = JSON.parse(readFileSync(join(runtime, isLinux ? 'linux.json' : 'metal.json'), 'utf8'));
if (isLinux) process.env.DISPLAY ||= ':' + readFileSync(join(runtime, 'display'), 'utf8').trim();

let browser;
try {
  browser = await chromium.launch({ ...config.browser.launchOptions, timeout: 30000 });
  for (const [name, width, height] of [['desktop', 1440, 900], ['mobile', 390, 844]]) {
    const page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: 1 });
    const consoleErrors = [];
    const pageErrors = [];
    page.on('console', message => {
      if (message.type() === 'error') consoleErrors.push(message.text());
    });
    page.on('pageerror', error => pageErrors.push(error.message));

    const response = await page.goto(url, { waitUntil: 'networkidle', timeout: 30000 });
    if (!response || !response.ok()) throw new Error(`Navigation failed: ${response ? response.status() : 'no response'} for ${url}`);
    await page.waitForTimeout(2500);

    const play = page.locator('#play');
    await play.waitFor({ state: 'visible', timeout: 10000 });
    await play.click();
    await page.waitForTimeout(3500);

    const rendered = await page.evaluate(() => {
      const canvas = document.querySelector('canvas');
      const text = document.body?.innerText?.trim() || '';
      const rect = canvas?.getBoundingClientRect();
      return {
        canvas: !!canvas,
        canvasWidth: rect?.width || 0,
        canvasHeight: rect?.height || 0,
        textLength: text.length,
        bodyWidth: document.body?.scrollWidth || 0
      };
    });
    if (!rendered.canvas) throw new Error('Rendering defect: no canvas found after starting the game');
    if (rendered.canvasWidth <= 0 || rendered.canvasHeight <= 0) throw new Error('Rendering defect: canvas has no visible size');
    if (rendered.bodyWidth <= 0) throw new Error('Rendering defect: document has no layout width');
    if (pageErrors.length) throw new Error(`Rendering defect: ${pageErrors.join('; ')}`);

    await page.screenshot({ path: `${output}/final-${name}.png`, fullPage: true });
    await page.close();
  }
} catch (error) {
  const navigationInfrastructure = /net::|ERR_|Navigation failed|timeout|Timed out|BrowserType|Executable|launch/i.test(error?.message || error?.toString() || '');
  console.error(error?.stack || error);
  process.exit(navigationInfrastructure ? 75 : 1);
} finally {
  await browser?.close().catch(() => {});
}
EOF

set +e
/usr/bin/time -p node "$SCRIPT_PATH"
STATUS=$?
set -e
rm -f "$SCRIPT_PATH"

if [[ $STATUS -ne 0 ]]; then
  exit "$STATUS"
fi

[[ -s "$CAPTURE_DIR/final-desktop.png" && -s "$CAPTURE_DIR/final-mobile.png" ]] || exit 1
exit 0
