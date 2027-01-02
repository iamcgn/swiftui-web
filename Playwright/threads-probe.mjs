// Started threads on a page's one thread (WebFoundation's _PageThreads): a thread that sleeps on
// for ever is stopped once it has slept 1 s in all and the page keeps drawing; a thread that
// sleeps twice and ends runs to its end; the NSLock, NSRecursiveLock and os_unfair_lock the
// stopped thread held can be taken again; the stop warns once in the console.
// Run with the Counter (or any) bundle served: node threads-probe.mjs http://127.0.0.1:8765/index.html
import { chromium } from 'playwright';

const url = process.argv[2] ?? 'http://127.0.0.1:8765/index.html';
const browser = await chromium.launch();
const page = await browser.newPage();
const warnings = [];
page.on('console', (message) => { if (message.type() === 'warning') warnings.push(message.text()); });
const pageErrors = [];
page.on('pageerror', (error) => pageErrors.push(String(error)));
await page.goto(url, { timeout: 120000 });
await page.waitForFunction(() => window.__swiftuiwebDebug && window.__swiftuiwebDebug.frameCount() > 0, null, { timeout: 120000 });

await page.evaluate(() => window.__swiftuiwebDebug.threads());
await page.waitForFunction(() => {
  const r = window.__swiftuiwebDebug.threadsResult();
  return r.loopFinished && r.shortThreadFinished;
}, null, { timeout: 60000 });
const result = await page.evaluate(() => window.__swiftuiwebDebug.threadsResult());
// The Counter page draws only when something changes, so a resize asks for a frame: it is drawn
// only if the page's thread is free again.
const framesBefore = await page.evaluate(() => window.__swiftuiwebDebug.frameCount());
const size = page.viewportSize() ?? { width: 1280, height: 720 };
await page.setViewportSize({ width: size.width - 40, height: size.height - 40 });
await page.waitForFunction((before) => window.__swiftuiwebDebug.frameCount() > before, framesBefore, { timeout: 15000 }).catch(() => {});
const framesAfter = await page.evaluate(() => window.__swiftuiwebDebug.frameCount());
console.log(JSON.stringify(result));

let failures = 0;
const check = (name, ok, detail) => { console.log(`${ok ? 'ok  ' : 'FAIL'} ${name}${detail !== undefined ? ` (${detail})` : ''}`); if (!ok) failures++; };
check('the looping thread was stopped, by name', result.stopped === 'probe.loop', result.stopped);
check('it slept about 1 s first (10 to 13 sleeps of 0.1 s)', result.loopTicks >= 10 && result.loopTicks <= 13, result.loopTicks);
check('code after its sleep never ran', result.loopPassedItsEnd === false);
check('the short thread ran to its end', result.shortFinished === true && result.shortThreadFinished === true);
check('the NSLock it held can be taken', result.lockFree === true);
check('the NSRecursiveLock it held can be taken', result.recursiveFree === true);
check('the os_unfair_lock it held can be taken', result.unfairFree === true);
check('the page draws again after the stop (a resize)', framesAfter > framesBefore, `${framesBefore} -> ${framesAfter}`);
const threadWarnings = warnings.filter((w) => w.includes('Thread that keeps sleeping'));
check('one console warning names the thread', threadWarnings.length === 1 && threadWarnings[0].includes('probe.loop'), threadWarnings.join(' | '));
check('the warning is the page stub wording', result.warning.includes('is a stub only in a browser'), result.warning);
check('no page error', pageErrors.length === 0, pageErrors.join(' | '));

await browser.close();
if (failures) { console.error(`${failures} check(s) failed`); process.exit(1); }
console.log('threads probe: all checks passed');
