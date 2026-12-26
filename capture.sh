#!/usr/bin/env bash
set -euo pipefail

: "${CAPTURE_URL:?Set CAPTURE_URL to the exact preview URL}"
: "${CAPTURE_DIR:?Set CAPTURE_DIR to an output directory}"
/usr/bin/time -p mkdir -p "$CAPTURE_DIR"
/usr/bin/time -p node <<'NODE'
const fs = require('node:fs');
const path = require('node:path');
const { createRequire } = require('node:module');
const runtimeRequire = createRequire(path.join(process.env.HOME, '.local/share/omgithub-playwright/package.json'));
const { chromium } = runtimeRequire('playwright');
const url = process.env.CAPTURE_URL;
const output = path.resolve(process.env.CAPTURE_DIR);
const browserPath = process.env.CHROMIUM_EXECUTABLE || '/usr/bin/chromium';
const temporary = error => Object.assign(error, { exitCode: 75 });

(async () => {
  let browser;
  try {
    if (!fs.existsSync(browserPath)) throw temporary(new Error(`Browser executable unavailable: ${browserPath}`));
    browser = await chromium.launch({
      executablePath: browserPath,
      headless: true,
      timeout: 30000,
      args: ['--no-sandbox', '--disable-dev-shm-usage', '--enable-webgl', '--ignore-gpu-blocklist', '--use-gl=angle', '--use-angle=swiftshader']
    }).catch(temporary);

    for (const [name, width, height] of [['desktop', 1280, 800], ['mobile', 390, 844]]) {
      let page;
      try {
        page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: 1, isMobile: name === 'mobile', hasTouch: name === 'mobile', ignoreHTTPSErrors: true });
        page.setDefaultTimeout(30000);
        const pageErrors = [];
        page.on('pageerror', error => pageErrors.push(error.message));
        const response = await page.goto(url, { waitUntil: 'domcontentloaded', timeout: 45000 }).catch(error => { throw temporary(error); });
        if (!response || !response.ok()) {
          const status = response?.status();
          const error = new Error(`Preview returned HTTP ${status ?? 'no response'} at ${url}`);
          error.exitCode = !status || [408, 429, 500, 502, 503, 504].includes(status) ? 75 : 1;
          throw error;
        }
        // The game is a WebGL scene; wait for visible, non-zero canvas output rather than only HTML load.
        await page.waitForFunction(() => {
          const body = document.body;
          const canvas = document.querySelector('#game canvas');
          if (!body || !canvas || canvas.width < 2 || canvas.height < 2) return false;
          const bodyStyle = getComputedStyle(body);
          const rect = canvas.getBoundingClientRect();
          return bodyStyle.display !== 'none' && bodyStyle.visibility !== 'hidden' && rect.width > 0 && rect.height > 0 && getComputedStyle(canvas).visibility !== 'hidden';
        }, { timeout: 30000 }).catch(error => {
          throw Object.assign(new Error(`3D game canvas did not render visibly for ${name}: ${error.message}`), { exitCode: 1 });
        });
        const start = page.getByRole('button', { name: /begin expedition/i });
        if (await start.count()) await start.click({ timeout: 5000 });
        await page.waitForTimeout(1200);
        if (pageErrors.length) throw Object.assign(new Error(`JavaScript rendering error (${name}): ${pageErrors.join('; ')}`), { exitCode: 1 });
        await page.screenshot({ path: path.join(output, `final-${name}.png`), fullPage: false, timeout: 30000 }).catch(error => { throw temporary(error); });
        console.log(`Saved ${name} view (${width}x${height}) to ${path.join(output, `final-${name}.png`)}`);
      } finally {
        await page?.close().catch(() => {});
      }
    }
  } catch (error) {
    console.error(error);
    process.exitCode = error.exitCode || 1;
  } finally {
    await browser?.close().catch(error => { console.error(error); process.exitCode ||= 75; });
  }
})();
NODE
