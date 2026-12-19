// Starts the runner's Chrome once before the chat browser tests and closes it.
// The first start on a fresh runner has taken anywhere from a second to more
// than the 15 seconds each test allows; later starts take about a second. This
// pays that cost here, with room to spare, so the tests keep their strict limit.
'use strict';
const fs = require('fs');
const path = require('path');
const chrome = process.env.CHROME_BIN || process.env.CHROMIUM_PATH;
const scratch = process.env.CHAT_TEST_TMP;
if (!chrome || !scratch) throw new Error('Set CHROME_BIN (or CHROMIUM_PATH) and CHAT_TEST_TMP');
fs.mkdirSync(scratch, { recursive: true });
process.env.TMPDIR = scratch; process.env.TEMP = scratch; process.env.TMP = scratch;
const root = path.resolve(__dirname, '../..');
const modulePath = process.env.PLAYWRIGHT_CORE_PATH || path.join(root, 'tgui/node_modules/playwright-core');
const { chromium } = require(modulePath);
const dir = fs.mkdtempSync(path.join(scratch, 'chat-warm-'));

(async function () {
  const began = Date.now();
  // Same launch as the tests, so the same parts of Chrome are loaded.
  const context = await chromium.launchPersistentContext(path.join(dir, 'profile'), {
    executablePath: chrome, headless: true, viewport: { width: 1000, height: 520 },
    timeout: 90000,
    args: ['--disable-background-networking', '--disable-extensions', '--disable-sync', '--host-resolver-rules=MAP * ~NOTFOUND'],
  });
  const page = context.pages()[0] || await context.newPage();
  await page.setContent('<p>warm</p>');
  await context.close();
  console.log('Chrome first start took ' + (Date.now() - began) + ' ms');
})().catch(error => { console.error(error); process.exitCode = 1; });
