// Shadows' page-only stubs in Chromium (Examples/ShadowStubs): an app that calls Network's
// connection and listener, dnssd's browse, LocalAuthentication's two evaluations, Vision's text
// recognition and the keychain's user-presence item builds and runs; each line the page paints
// shows the stub's answer and "warned"; each API's "is a stub only" console warning appears
// exactly once, and still once after "Run again" calls every stub a second time.
//   node shadow-stubs-probe.mjs http://127.0.0.1:8774/index.html
import { chromium } from 'playwright';

const url = process.argv[2] || 'http://127.0.0.1:8774/index.html';
// The API strings the stubs pass to `_WebStub.pageOnly`, and the line each call paints.
const apis = [
  'NWConnection.start(queue:)',
  'NWListener.start(queue:)',
  'DNSServiceBrowse(_:_:_:_:_:_:_:)',
  'LAContext.canEvaluatePolicy(_:error:)',
  'LAContext.evaluatePolicy(_:localizedReason:)',
  'VNImageRequestHandler.perform(_:)',
  'SecItemAdd(_:_:)',
  'SecItemCopyMatching(_:_:)',
];
const lines = [
  'nw connection waiting(ENETDOWN) warned',
  'nw listener failed(ENETDOWN) warned',
  'dnssd browse -65563 ref nil warned',        // kDNSServiceErr_ServiceNotRunning
  'la canEvaluate false -6 warned',            // LAError.biometryNotAvailable
  'la evaluate false -6 warned',
  'vision perform 19 results nil warned',      // VNErrorCode.unsupportedRequest
  'sec add 0 warned',                          // errSecSuccess
  'sec copy 0 data ok warned',
];

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 800, height: 600 }, deviceScaleFactor: 2 });
const problems = [];
const warnings = [];
page.on('pageerror', e => problems.push('pageerror: ' + e.message));
page.on('console', m => {
  if (m.type() === 'warning') warnings.push(m.text());
  if (m.type() === 'error') problems.push('console: ' + m.text());
});
let failures = 0;
const check = (name, ok, detail) => { console.log(`${ok ? 'PASS' : 'FAIL'} ${name}${!ok && detail ? ` (${detail})` : ''}`); if (!ok) failures++; };

// A CI runner takes well over Playwright's 30 s default to fetch and compile the wasm.
await page.goto(url, { waitUntil: 'commit', timeout: 180000 });
await page.waitForFunction(() => window.__swiftuiwebDebug && window.__swiftuiwebDebug.frameCount() > 0, null, { timeout: 180000 });
const texts = async () => (await page.evaluate(() => window.__swiftuiwebDebug.displayList()))
  .filter(c => c.startsWith('drawText')).map(c => (c.match(/"([^"]*)"/) || [])[1]).filter(Boolean);
const settled = async (marker, budget = 20000) => {
  const deadline = Date.now() + budget;
  let seen = await texts();
  while (!seen.includes(marker) && Date.now() < deadline) { await page.waitForTimeout(100); seen = await texts(); }
  return seen;
};
const stubWarnings = api => warnings.filter(w => w.includes(`SwiftUI Web: ${api} is a stub only`)).length;
const checkRun = (run, seen) => {
  check(`run ${run} finished`, seen.includes(`stubs: run ${run}`), JSON.stringify(seen));
  for (const line of lines) check(`run ${run}: "${line}"`, seen.includes(line), JSON.stringify(seen.filter(t => t.split(' ')[0] === line.split(' ')[0])));
  for (const api of apis) check(`run ${run}: ${api} warned once`, stubWarnings(api) === 1, `${stubWarnings(api)} warnings`);
};

checkRun(1, await settled('stubs: run 1'));

// Every stub a second time: the same answers, and no second warning.
const again = page.locator('button[aria-label="Run again"]');
const box = await again.boundingBox().catch(() => null);
check('the "Run again" button is in the overlay', !!box);
if (box) {
  await page.mouse.click(box.x + box.width / 2, box.y + box.height / 2);
  checkRun(2, await settled('stubs: run 2'));
}

for (const problem of problems) check('no page or console error', false, problem);
await browser.close();
if (failures) { console.error(`shadow stubs probe: ${failures} check(s) failed`); process.exit(1); }
console.log('shadow stubs probe: all checks passed');
