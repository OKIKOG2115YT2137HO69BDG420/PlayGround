#!/usr/bin/env bash
set -euo pipefail
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

: "${CAPTURE_URL:?Set CAPTURE_URL to the exact preview URL.}"
: "${CAPTURE_DIR:?Set CAPTURE_DIR to an output directory outside the source tree.}"

run() {
  /usr/bin/time -p "$@"
}

run mkdir -p "$CAPTURE_DIR"
run node <<'NODE'
;(async () => {
const fs = require('node:fs')
const path = require('node:path')
const { createRequire } = require('node:module')
const { pathToFileURL } = require('node:url')

const runtime = path.join(process.env.HOME, '.local/share/omgithub-playwright')
const configPath = path.join(runtime, process.platform === 'darwin' ? 'metal.json' : 'linux.json')
const url = process.env.CAPTURE_URL
const output = path.resolve(process.env.CAPTURE_DIR)
const projectRoot = process.cwd()
const timed = async (label, operation) => {
  const start = process.hrtime.bigint()
  const cpuStart = process.cpuUsage()
  try { return await operation() }
  finally {
    const real = Number(process.hrtime.bigint() - start) / 1e9
    const cpu = process.cpuUsage(cpuStart)
    console.log(`${label}: real ${real.toFixed(2)}\nuser ${(cpu.user / 1e6).toFixed(2)}\nsys ${(cpu.system / 1e6).toFixed(2)}`)
  }
}
const failAs = (error, code) => Object.assign(error instanceof Error ? error : new Error(String(error)), { exitCode: code })
let browser
let chromium
let config
let exitCode = 0
const renderingDefects = []

try {
  if (!/^https?:\/\//i.test(url)) throw failAs(new Error(`Invalid capture URL: ${url}`), 1)
  if (!fs.existsSync(configPath)) throw failAs(new Error(`Browser config not found: ${configPath}`), 75)
  try {
    chromium = createRequire(path.join(runtime, 'package.json'))('playwright').chromium
    config = JSON.parse(fs.readFileSync(configPath, 'utf8'))
  } catch (error) { throw failAs(error, 75) }
  const resolvedOutput = fs.realpathSync(output)
  if (resolvedOutput === projectRoot || resolvedOutput.startsWith(projectRoot + path.sep)) {
    throw failAs(new Error(`Capture output must be outside the project tree: ${resolvedOutput}`), 1)
  }
  if (process.platform === 'linux' && !process.env.DISPLAY) {
    const displayFile = path.join(runtime, 'display')
    if (fs.existsSync(displayFile)) process.env.DISPLAY = ':' + fs.readFileSync(displayFile, 'utf8').trim()
  }
  browser = await timed('browser launch', () => chromium.launch({ ...config.browser.launchOptions, timeout: 30000 }).catch(error => { throw failAs(error, 75) }))

  for (const [name, width, height] of [['desktop', 1280, 900], ['mobile', 390, 844]]) {
    const page = await timed(`${name} page creation`, () => browser.newPage({ viewport: { width, height } }).catch(error => { throw failAs(error, 75) }))
    page.setDefaultTimeout(30000)
    const pageErrors = []
    const failedResponses = []
    page.on('pageerror', error => pageErrors.push(error.message))
    page.on('response', response => {
      try {
        if (response.status() >= 400 && new URL(response.url()).origin === new URL(url).origin && !/\/favicon\.ico(?:\?|$)/i.test(response.url())) {
          failedResponses.push({ status: response.status(), url: response.url() })
        }
      } catch {}
    })

    let response
    try {
      response = await timed(`${name} navigation`, () => page.goto(url, { waitUntil: 'load', timeout: 45000 }))
    } catch (error) {
      await page.close().catch(() => {})
      throw failAs(error, 75)
    }
    if (!response) throw failAs(new Error(`Preview navigation returned no response: ${url}`), 75)
    if (!response.ok()) {
      const status = response.status()
      if ([408, 429, 500, 502, 503, 504].includes(status)) {
        await page.close().catch(() => {})
        throw failAs(new Error(`Temporary preview HTTP ${status}: ${url}`), 75)
      }
      renderingDefects.push(`Preview navigation failed with HTTP ${status}: ${url}`)
    }

    try {
      await timed(`${name} content render wait`, async () => {
        await page.locator('body').waitFor({ state: 'visible', timeout: 30000 })
        await page.waitForFunction(() => {
          const body = document.body
          if (!body || !body.children.length) return false
          const text = (body.innerText || '').trim()
          const canvas = [...body.querySelectorAll('canvas')].some(node => node.width > 0 && node.height > 0)
          const image = [...body.querySelectorAll('img')].some(node => node.complete && node.naturalWidth > 0)
          return text.length > 0 || canvas || image
        }, { timeout: 30000 })
        await page.evaluate(() => document.fonts?.ready)
      })

      const startModule = path.join(process.cwd(), '.omgithub/scripts/capture-start.mjs')
      if (fs.existsSync(startModule) && process.env.CAPTURE_AUTO_START !== 'false') {
        const { startForCapture } = await import(pathToFileURL(startModule).href)
        const result = await timed(`${name} optional start action`, () => startForCapture(page, { selector: process.env.CAPTURE_START_SELECTOR || '' }))
        console.log(`${name} start action: ${result.clicked ? 'clicked' : result.reason}`)
      }
      await timed(`${name} screenshot`, () => page.screenshot({ path: path.join(output, `final-${name}.png`), timeout: 30000 }).catch(error => { throw failAs(error, 75) }))
      await page.close()

      if (pageErrors.length) throw failAs(new Error(`${name} page errors: ${pageErrors.join('; ')}`), 1)
      if (failedResponses.length) {
        const temporary = failedResponses.some(item => [408, 429, 500, 502, 503, 504].includes(item.status))
        throw failAs(new Error(`${name} failed same-origin requests: ${failedResponses.map(item => `${item.status} ${item.url}`).join('; ')}`), temporary ? 75 : 1)
      }
      const screenshotPath = path.join(output, `final-${name}.png`)
      if (!fs.existsSync(screenshotPath) || fs.statSync(screenshotPath).size === 0) throw failAs(new Error(`Screenshot was not written: ${screenshotPath}`), 1)
    } catch (error) {
      await page.close().catch(() => {})
      throw error.exitCode ? error : failAs(error, 1)
    }
  }
} catch (error) {
  console.error(error)
  exitCode = error.exitCode || 1
} finally {
  if (browser) {
    try { await timed('browser close', () => browser.close()) }
    catch (error) { console.error(error); exitCode ||= 75 }
  }
}
process.exitCode = exitCode
})().catch(error => { console.error(error); process.exitCode = 1 })
NODE
