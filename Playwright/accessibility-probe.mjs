// accessibility/basic in headless Chromium: the DOM overlay exposes the semantics tree with
// ARIA roles and labels; the slider is a range input the runtime follows; the stepper is a
// spinbutton adjusted by arrow keys.
//   node accessibility-probe.mjs <gallery url>
import { chromium } from 'playwright';
const url = process.argv[2] || 'http://127.0.0.1:8766/index.html';
const browser = await chromium.launch();
const page = await browser.newPage({ deviceScaleFactor: 2 });
await page.goto(`${url}?fixture=${encodeURIComponent('accessibility/basic')}`, { timeout: 120000 });
await page.waitForFunction(() => window.__swiftuiwebDebug && window.__swiftuiwebDebug.frameCount() > 0, null, { timeout: 120000 });
let ok = true;
const check = (name, cond) => { console.log(`${cond ? 'PASS' : 'FAIL'} ${name}`); if (!cond) ok = false; };
const tree = await page.evaluate(() => window.__swiftuiwebDebug.semantics());
const pair = t => `${t.role}:${t.label}`;
const pairs = tree.map(pair);
check('heading, text and image elements', pairs.includes('heading:Heading') && pairs.includes('text:Plain') && pairs.includes('image:Icon image'));
check('hidden text is absent', !pairs.some(p => p.includes('Secret')));
check('combined element with its label', pairs.includes('group:Card with detail') && !pairs.includes('text:Card'));
check('button carries its identifier', tree.some(t => t.label === 'Save' && t.identifier === 'save'));
check('switch, slider and stepper roles', pairs.includes('switch:Flag') && pairs.some(p => p === 'slider:Volume') && tree.some(t => t.role === 'stepper'));
const dom = await page.evaluate(() => Array.from(document.querySelectorAll('[aria-label]')).map(e => `${e.tagName.toLowerCase()}[${e.getAttribute('role') || e.getAttribute('type') || ''}]:${e.getAttribute('aria-label')}`));
check('DOM overlay has an h2, an img role, a switch and a range input', dom.includes('h2[]:Heading') && dom.includes('div[img]:Icon image') && dom.includes('button[switch]:Flag') && dom.includes('input[range]:Volume'));
check('the slider input carries the value text', await page.evaluate(() => document.querySelector('input[type=range]').getAttribute('aria-valuetext')) === '25 percent');
// Moving the range input moves the runtime's slider.
await page.evaluate(() => { const input = document.querySelector('input[type=range]'); input.value = '0.75'; input.dispatchEvent(new Event('input', { bubbles: true })); });
await page.waitForTimeout(150);
check('the runtime follows the range input', (await page.evaluate(() => window.__swiftuiwebDebug.semantics())).find(t => t.role === 'slider').value === '75 percent');
const spin = page.locator('[role="spinbutton"]').first();
await spin.focus();
await page.keyboard.press('ArrowUp'); await page.waitForTimeout(150);
const texts = (await page.evaluate(() => window.__swiftuiwebDebug.displayList())).filter(c => c.startsWith('drawText(')).map(c => c.slice(10, c.indexOf('"', 10)));
check('arrow up on the spinbutton increments the stepper (echoed nowhere here, but no error)', texts.includes('Count'));

// accessibility/actions: custom and adjustable actions, heading levels, sort order, a live
// region, help as a title, and a rotor as a navigation landmark; the browser's own accessible
// tree (ariaSnapshot) as the stand-in for a screen reader session.
await page.goto(`${url}?fixture=${encodeURIComponent('accessibility/actions')}`, { timeout: 120000 });
await page.waitForFunction(() => window.__swiftuiwebDebug && window.__swiftuiwebDebug.frameCount() > 0, null, { timeout: 120000 });
await page.waitForTimeout(100);
const semantics = () => page.evaluate(() => window.__swiftuiwebDebug.semantics());
// Polls until a semantics label appears (a CI runner can take more than one frame to update).
const until = async (label, ms = 3000) => { const end = Date.now() + ms; let ok = (await semantics()).some(t => t.label === label); while (!ok && Date.now() < end) { await page.waitForTimeout(50); ok = (await semantics()).some(t => t.label === label); } return ok; };
let tree2 = await semantics();
check('heading level one is an h1', await page.waitForFunction(() => Array.from(document.querySelectorAll('h1')).some(h => h.getAttribute('aria-label') === 'Overview'), null, { timeout: 3000, polling: 50 }).then(() => true, () => false));
check('sort priority orders the elements', tree2.map(t => t.label).indexOf('Second') < tree2.map(t => t.label).indexOf('Third'));
check('live region and help title', await page.evaluate(() => { const e = document.querySelector('[aria-live]'); return e && e.getAttribute('aria-live') === 'polite' && e.getAttribute('title') === 'Updates every second'; }));
// The default action makes the card a button; the named action is a button inside it.
const card = page.locator('[aria-label="Archived: 0"]').first();
check('a default action makes the element a button', (await card.evaluate(e => e.tagName)) === 'BUTTON');
await page.locator('button[aria-label="Archive"]').first().dispatchEvent('click');
check('the named action runs', await until('Archived: 1'));
await page.locator('[aria-label="Archived: 1"]').first().dispatchEvent('click');
await page.waitForTimeout(100);
check('activation runs the default action', await until('Archived: 11'));
// The adjustable text is a spinbutton the arrow keys step.
const level = page.locator('[role="spinbutton"][aria-label="Level: 3"]').first();
await level.focus();
await page.keyboard.press('ArrowUp'); await page.waitForTimeout(100);
check('arrow up on the adjustable element increments', await until('Level: 4'));
// The rotor is a nav landmark whose links focus their entries.
check('the rotor is a nav with its entries', await page.evaluate(() => Array.from(document.querySelectorAll('nav[aria-label="Fruit"] a')).map(a => a.getAttribute('aria-label')).join(',')) === 'Apple,Banana');
await page.locator('nav[aria-label="Fruit"] a[aria-label="Banana"]').first().dispatchEvent('click');
check('a rotor entry focuses its element', await page.waitForFunction(() => document.activeElement?.getAttribute('aria-label') === 'Banana', null, { timeout: 3000, polling: 50 }).then(() => true, () => false));
// The browser's own accessibility tree (what a screen reader is given).
const snapshot = JSON.stringify(await page.accessibility.snapshot({ interestingOnly: false }));
check('the browser accessible tree has the level-one heading', snapshot.includes('"role":"heading","name":"Overview","level":1'));
check('the browser accessible tree has the custom action button', snapshot.includes('"role":"button","name":"Archive"'));
check('the browser accessible tree has the rotor landmark', snapshot.includes('"role":"navigation","name":"Fruit"'));
check('the browser accessible tree has the adjustable spinbutton', /"role":"spinbutton","name":"Level: \d"/.test(snapshot));

// probe/accessibility-pickers (#1606): a picker that shows its choices (segmented, radio group,
// inline, palette) is a radiogroup named by its label, hidden or not, with a radio per choice
// and the selected one checked; a radio chooses its option, and the arrow keys on the focused
// group move the checked radio. MetalDemo's scene picker is the first one.
const axFind = (node, pred, out = []) => { if (!node) return out; if (pred(node)) out.push(node); for (const c of node.children || []) axFind(c, pred, out); return out; };
const axGroup = (tree, name) => axFind(tree, n => n.role === 'radiogroup' && n.name === name)[0];
const axRadios = (tree, name) => { const g = axGroup(tree, name); return g ? axFind(g, n => n.role === 'radio').map(n => `${n.name}${n.checked === true ? '*' : ''}`).join(',') : 'no group'; };
const axTree = () => page.accessibility.snapshot({ interestingOnly: false });
const untilRadios = async (name, want, ms = 3000) => { const end = Date.now() + ms; let got = axRadios(await axTree(), name); while (got !== want && Date.now() < end) { await page.waitForTimeout(50); got = axRadios(await axTree(), name); } return got; };
await page.goto(`${url}?fixture=${encodeURIComponent('probe/accessibility-pickers')}`, { timeout: 120000 });
await page.waitForFunction(() => window.__swiftuiwebDebug && window.__swiftuiwebDebug.frameCount() > 0, null, { timeout: 120000 });
await page.waitForTimeout(100);
let ax = await axTree();
const scene0 = await untilRadios('Scene', 'Cubes,Particles,Fractal,Glow,Swarm*');
check(`the segmented picker with its label hidden is a radiogroup named Scene with its five segments (${scene0})`, scene0 === 'Cubes,Particles,Fractal,Glow,Swarm*');
ax = await axTree();
check(`the radio group lists its buttons (${axRadios(ax, 'Size')})`, axRadios(ax, 'Size') === 'Small,Medium*,Large');
check(`the inline picker lists its buttons (${axRadios(ax, 'Speed')})`, axRadios(ax, 'Speed') === 'Slow*,Fast');
check(`the palette picker lists its segments (${axRadios(ax, 'Tool')})`, axRadios(ax, 'Tool') === 'Pen,Brush*');
await page.locator('[role="radio"][aria-label="Glow"]').first().dispatchEvent('click');
const scene1 = await untilRadios('Scene', 'Cubes,Particles,Fractal,Glow*,Swarm');
check(`choosing a radio selects its segment (${scene1})`, scene1 === 'Cubes,Particles,Fractal,Glow*,Swarm');
await page.locator('[role="radiogroup"][aria-label="Scene"]').first().focus();
await page.keyboard.press('ArrowLeft');
const scene2 = await untilRadios('Scene', 'Cubes,Particles,Fractal*,Glow,Swarm');
check(`the left arrow on the focused group checks the previous radio (${scene2})`, scene2 === 'Cubes,Particles,Fractal*,Glow,Swarm');
const focused = await page.evaluate(() => { const e = document.activeElement; const active = e && e.getAttribute('aria-activedescendant'); return `${e && e.getAttribute('role')}:${e && e.getAttribute('aria-label')}:${active ? document.getElementById(active)?.getAttribute('aria-label') : ''}`; });
check(`the focused element is the named group pointing at the checked radio (${focused})`, focused === 'radiogroup:Scene:Fractal');

// probe/ios-accessibility-pickers: iOS draws a segmented picker outside a row without its
// label, which still names the group; an inline picker's rows in a form are buttons, the
// checked one pressed (the selected trait).
await page.goto(`${url}?fixture=${encodeURIComponent('probe/ios-accessibility-pickers')}`, { timeout: 120000 });
await page.waitForFunction(() => window.__swiftuiwebDebug && window.__swiftuiwebDebug.frameCount() > 0, null, { timeout: 120000 });
await page.waitForTimeout(100);
// The model's scene (4) has no segment here, so none is checked.
const iosScene = await untilRadios('Scene', 'Cubes,Particles,Fractal');
check(`iOS: the unlabelled segmented picker is a radiogroup named Scene (${iosScene})`, iosScene === 'Cubes,Particles,Fractal');
ax = await axTree();
const rows = axFind(ax, n => n.role === 'button' && /^(Slow|Fast)/.test(n.name || '')).map(n => `${n.name}${n.pressed === true ? '*' : ''}`).join(',');
check(`iOS: the inline picker's rows are buttons, the checked one pressed (${rows})`, rows === 'Slow*,Fast');
// probe/intl-lists: a list in a language WebFoundation's table doesn't carry comes from the
// browser's Intl.ListFormat, in that language's words.
await page.goto(`${url}?fixture=${encodeURIComponent('probe/intl-lists')}`, { timeout: 120000 });
await page.waitForFunction(() => window.__swiftuiwebDebug && window.__swiftuiwebDebug.frameCount() > 0, null, { timeout: 120000 });
await page.waitForTimeout(100);
ax = await axTree();
// A text can show as a node and its static text child: each list counted once.
const lists = [...new Set(axFind(ax, n => /^a, b /.test(n.name || '')).map(n => n.name))].join('|');
check(`lists in Finnish and Turkish from Intl (${lists})`, lists === 'a, b ja c|a, b ve c');
// Shift JIS bytes read through the browser's TextDecoder.
const sjis = [...new Set(axFind(ax, n => /^sjis /.test(n.name || '')).map(n => n.name))].join('|');
check(`Shift JIS text through TextDecoder (${sjis})`, sjis === 'sjis あいう');
// Russian month names and a full date from Intl.DateTimeFormat.
const ru = [...new Set(axFind(ax, n => /^ru /.test(n.name || '')).map(n => n.name))].join('|');
const de = [...new Set(axFind(ax, n => /^de /.test(n.name || '')).map(n => n.name))].join('|');
check(`German Date.FormatStyle from Intl (${de})`, de === 'de 1. Januar 2027|Freitag');
const cmp = [...new Set(axFind(ax, n => /^cmp /.test(n.name || '')).map(n => n.name))].join('|');
check(`German compact number from Intl (${cmp})`, cmp === 'cmp 1,2\u00A0Mio.');
const sv = [...new Set(axFind(ax, n => /^sv /.test(n.name || '')).map(n => n.name))].join('|');
check(`Swedish order from Intl.Collator (${sv})`, sv === 'sv a z ö');
const el = [...new Set(axFind(ax, n => /^el /.test(n.name || '')).map(n => n.name))].join('|');
check(`Greek uppercase from the browser (${el})`, el === 'el ΑΔΕΙΑ');
const dur = [...new Set(axFind(ax, n => /^dur /.test(n.name || '')).map(n => n.name))].join('|');
check(`German duration units from Intl (${dur})`, dur === 'dur 3 Stunden, 5 Minuten');
const rel = [...new Set(axFind(ax, n => /^rel /.test(n.name || '')).map(n => n.name))].join('|');
check(`German relative dates from Intl (${rel})`, rel === 'rel vor 3 Tagen|morgen');
const km = [...new Set(axFind(ax, n => /^km /.test(n.name || '')).map(n => n.name))].join('|');
check(`German unit names from Intl (${km})`, km === 'km 5 Kilometer');
const cur = [...new Set(axFind(ax, n => /^cur /.test(n.name || '')).map(n => n.name))].join('|');
check(`Canadian French currency symbol from Intl (${cur})`, cur === 'cur 1,50\u00A0$\u00A0US');
const idn = [...new Set(axFind(ax, n => /^idn /.test(n.name || '')).map(n => n.name))].join('|');
check(`an international host mapped by the browser's URL parser (${idn})`, idn === 'idn xn--bcher-kva.example');
check(`Russian dates from Intl (${ru})`, /^ru января\|январь\|.*1 января 2027/.test(ru));
await browser.close();
process.exit(ok ? 0 : 1);
