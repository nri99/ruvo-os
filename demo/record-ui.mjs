// Records Ruvo's web UI in a running Ruvo OS VM as numbered screenshots, for demo/make-gif.py, and doubles as the
// end-to-end test: it signs in, gives an agent a task and fails unless the answer matches --expect.
//
//   RUVO_DIR=~/ruvo node demo/record-ui.mjs --password-file pw.txt --out build/demo/ui \
//     --task "What is 17 times 23?" --expect 391
//
// Playwright comes from a Ruvo checkout (RUVO_DIR), so this repo needs no packages of its own. The password is read
// from the file and typed into the page; it is never printed.
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';

const argv = process.argv.slice(2);
const args = Object.fromEntries(argv.flatMap((a, i) => (a.startsWith('--') ? [[a.slice(2), argv[i + 1] && !argv[i + 1].startsWith('--') ? argv[i + 1] : true]] : [])));
const url = (args.url || 'http://localhost:4779').replace(/\/$/, '');
const out = args.out || 'build/demo/ui';
const task = args.task || 'What is 17 times 23? Answer in one short sentence.';
const expect = new RegExp(args.expect || '391');
const timeoutMin = Number(args['timeout-min'] || 20);
if (!args['password-file']) { console.error('--password-file is required'); process.exit(2); }
const password = fs.readFileSync(args['password-file'], 'utf8').split(/\r?\n/)[0];

const require = createRequire(path.join(process.env.RUVO_DIR || '.', 'package.json'));
const { chromium } = require('playwright');

fs.rmSync(out, { recursive: true, force: true });
fs.mkdirSync(out, { recursive: true });
const frames = [];
let phase = 'login';
let n = 0;

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 1280, height: 760 }, deviceScaleFactor: 1 });
// DevTools screenshots: unlike page.screenshot they don't wait for a page that is still loading.
const cdp = await page.context().newCDPSession(page);
let capturing = true;
const started = Date.now();
const capture = (async () => {
  while (capturing) {
    const t = Date.now() - started;
    try {
      const { data } = await cdp.send('Page.captureScreenshot', { format: 'png' });
      const file = `${String(n++).padStart(5, '0')}.png`;
      fs.writeFileSync(path.join(out, file), Buffer.from(data, 'base64'));
      frames.push({ file, t, phase });
    } catch { /* between pages: skip this frame */ }
    await new Promise((r) => setTimeout(r, 250));
  }
})();

let failure = null;
try {
  await page.goto(`${url}/login`);
  await page.waitForTimeout(1200);
  await page.locator('#pw').pressSequentially(password, { delay: 25 });
  await page.waitForTimeout(400);
  await page.click('#go');
  await page.waitForSelector('#new-agent-btn', { state: 'visible', timeout: 60000 });
  phase = 'ready';
  await page.waitForTimeout(2500);

  if (args.resume === undefined) {
    // A new agent with the task (a fresh install has none yet).
    await page.click('#new-agent-btn');
    await page.waitForSelector('#new-agent-dialog[open]', { timeout: 10000 });
    await page.waitForTimeout(800);
    phase = 'type';
    await page.locator('#new-agent-form textarea[name="task"]').pressSequentially(task, { delay: 45 });
    await page.waitForTimeout(800);
    await page.click('#new-agent-form button[type="submit"]');
    await page.waitForFunction(() => document.querySelector('#send-btn')?.textContent.trim() === 'Queue', null, { timeout: 60000 }).catch(() => {});
  }
  else {
    // --resume: keep recording the newest agent.
    await page.locator('#agent-list .agent-item').first().click();
    await page.waitForTimeout(1500);
  }

  // Busy shows as "Queue" on the send button; done is "Send" again with the answer on the page. Actions that need
  // the owner's OK (running code) are approved as a person would, after a moment to read them.
  const deadline = Date.now() + timeoutMin * 60000;
  phase = 'wait';
  for (;;) {
    if (Date.now() > deadline) throw new Error(`no answer within ${timeoutMin} minutes`);
    const approve = page.getByRole('button', { name: 'Approve', exact: true });
    if (await approve.first().isVisible().catch(() => false)) {
      phase = 'approve';
      await page.waitForTimeout(2500);
      await approve.first().click();
      await page.waitForTimeout(1500);
      phase = 'wait';
      continue;
    }
    if ((await page.locator('#send-btn').textContent().catch(() => ''))?.trim() === 'Send') break;
    await page.waitForTimeout(1000);
  }
  phase = 'done';
  await page.waitForTimeout(4000);
  const text = await page.evaluate(() => document.body.innerText);
  if (!expect.test(text)) failure = `the answer doesn't match ${expect}`;
} catch (e) {
  failure = e.message.split('\n')[0];
} finally {
  capturing = false;
  await capture;
  fs.writeFileSync(path.join(out, 'frames.json'), JSON.stringify(frames, null, 1));
  await browser.close();
}
const seconds = Math.round((Date.now() - started) / 1000);
if (failure) { console.error(`FAIL after ${seconds} s: ${failure} (frames in ${out})`); process.exit(1); }
console.log(`PASS: signed in, the agent answered and matched ${expect} (${seconds} s, ${frames.length} frames in ${out})`);
