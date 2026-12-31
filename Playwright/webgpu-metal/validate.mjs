// Hands every module of mslc's JSON to Chromium's WebGPU and says which it refuses.
//   node validate.mjs <mslc.json> [--quiet-source]
import { chromium } from 'playwright'; import { readFileSync } from 'node:fs';
const files = JSON.parse(readFileSync(process.argv[2])), quiet = process.argv.includes('--quiet-source');
const browser = await chromium.launch({ args: ['--enable-unsafe-webgpu', '--enable-unsafe-swiftshader', '--use-webgpu-adapter=swiftshader', '--enable-features=Vulkan'] });
const page = await browser.newPage(); await page.route('**/*', r => r.fulfill({ contentType: 'text/html', body: '<p>' })); await page.goto('http://127.0.0.1:1/');
const all = files.flatMap(f => f.functions.map(g => ({ file: f.file, name: g.name, stage: g.stage, code: g.wgsl.replace(/FORMAT_\d+/g, 'rgba8unorm') })));
const said = await page.evaluate(async list => { const d = await (await navigator.gpu.requestAdapter()).requestDevice(); const out = []; for (const m of list) { d.pushErrorScope('validation'); const i = await d.createShaderModule({ code: m.code }).getCompilationInfo(); await d.popErrorScope(); out.push(i.messages.filter(x => x.type === 'error').map(x => [x.lineNum, x.message])); } return out; }, all);
let ok = 0, left = 0; const reasons = {};
for (const f of files) for (const e of f.errors) { left++; console.log(`LEFT OUT ${f.file} ${e}`); }
all.forEach((m, i) => { if (!said[i].length) { ok++; return; } const lines = m.code.split('\n'); console.log(`REFUSED ${m.file} ${m.name}: ` + said[i].slice(0, 3).map(([l, t]) => `${l}: ${t}${quiet ? '' : `\n     ${lines[l - 1]}`}`).join('\n   ')); });
console.log(`${files.length} files: ${ok} functions run, ${all.length - ok} refused by the browser, ${left} left out by the compiler`);
await browser.close();
