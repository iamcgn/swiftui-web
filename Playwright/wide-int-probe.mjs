// A 64-bit Int crossing into JavaScript (Examples/WideInt, decision 0033): the app, a debug build
// with the -objc-int64 SDK, passes integers above 32 bits to JavaScript and back and leaves what
// it saw in `globalThis.__wideInt`. As released, JavaScriptKit asserts a 32-bit Int, so the app
// stopped at the first one (EasyCrypto's crash at launch); scripts/patches/javascriptkit-int64.patch.
//   node wide-int-probe.mjs <url>
import { chromium } from 'playwright';
const url = process.argv[2];
let failures = 0;
const check = (name, ok, detail = '') => { console.log((ok ? 'PASS ' : 'FAIL ') + name + (detail ? `  ${detail}` : '')); if (!ok) failures++; };
const browser = await chromium.launch();
const page = await browser.newPage();
const errors = [];
page.on('pageerror', e => errors.push(String(e).slice(0, 400)));
page.on('console', m => { if (m.type() === 'error' && !/Failed to load resource/.test(m.text())) errors.push(m.text().slice(0, 400)); });
await page.goto(url, { waitUntil: 'commit', timeout: 120000 });
await page.waitForFunction(() => globalThis.__wideInt?.done, null, { timeout: 60000 }).catch(() => {});
const r = await page.evaluate(() => globalThis.__wideInt ?? null);
console.log('INFO ' + JSON.stringify(r));
check('the app ran to the end (no trap on a 64-bit Int)', r?.done === true, errors.join(' | '));
if (r) {
  check('Int is 64 bits in this build', r.bitWidth === 64, `bitWidth ${r.bitWidth}`);
  check('Int above 2^31 arrives as the same number', r.wide === 419320825566, `${r.wide}`);
  check('a negative Int below -2^31 arrives as the same number', r.negative === -5000000000, `${r.negative}`);
  check('UInt above 2^32 arrives as the same number', r.unsigned === 6000000000, `${r.unsigned}`);
  check('2^53 - 1 arrives exactly', r.largest === 9007199254740991, `${r.largest}`);
  check('a JavaScript number above 32 bits decodes into Int', r.intBack === true);
  check('and into UInt', r.uintBack === true);
  check('a negative one round-trips', r.negativeBack === true);
  check('a typed array of Int is a BigInt64Array', r.typedClass === 'BigInt64Array', r.typedClass);
  check('with one element per Int', r.typedLength === 4, `${r.typedLength}`);
  check('whose first element is the Int', r.typedFirst === '419320825566', r.typedFirst);
  check("its bytes come back unchanged", r.typedRoundTrip === true);
  check('a typed array of UInt is a BigUint64Array', r.unsignedTypedClass === 'BigUint64Array', r.unsignedTypedClass);
}
await browser.close();
console.log(failures ? `${failures} check(s) failed` : 'all checks passed');
process.exit(failures ? 1 : 0);
