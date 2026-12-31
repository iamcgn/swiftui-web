// The corpus's Metal render shaders on WebGL2 (decision 0031): what MetalShadersGen --render made
// of each library (an app's `.metal` file, or the source a Swift file compiles at run time) is
// compiled and linked in Chromium's WebGL2. Every vertex and fragment function must translate and
// compile, and every fragment function must link with one of its library's vertex functions.
// The sources stay where the scan reads them; nothing of the apps is kept here.
//   node metal-corpus-probe.mjs <render.json> [--expect name,name,...]
import { chromium } from 'playwright';
import { webglLaunch } from './webgl-launch.mjs';
import { readFileSync } from 'node:fs';
const args = process.argv.slice(2);
const libraries = JSON.parse(readFileSync(args[0], 'utf8'));
const opt = (n, d) => { const i = args.indexOf(n); return i >= 0 ? args[i + 1] : d; };
const expected = (opt('--expect', '') || '').split(',').filter(Boolean);
const launch = await webglLaunch();
console.log(`Metal corpus probe launches Chromium as: ${launch.name} (${launch.renderer})`);
let failures = 0;
const check = (name, ok, detail = '') => { console.log((ok ? 'PASS ' : 'FAIL ') + name + (detail ? `  ${detail}` : '')); if (!ok) failures++; };

const browser = await chromium.launch({ headless: launch.headless, args: launch.args });
const page = await browser.newPage();
await page.setContent('<canvas width="8" height="8"></canvas>');
const names = libraries.flatMap(l => l.functions.map(f => f.name));
for (const name of expected) check(`${name} is translated`, names.includes(name));
for (const library of libraries) {
  for (const s of library.skipped) check(`${library.file}: ${s.name} translates`, false, s.reason);
  const result = await page.evaluate((functions) => {
    const gl = document.querySelector('canvas').getContext('webgl2');
    if (!gl) return { error: 'no WebGL2' };
    const compiled = {};
    for (const f of functions) {
      const sh = gl.createShader(f.stage === 'vertex' ? gl.VERTEX_SHADER : gl.FRAGMENT_SHADER);
      gl.shaderSource(sh, f.glsl); gl.compileShader(sh);
      compiled[f.name] = { stage: f.stage, shader: sh, ok: gl.getShaderParameter(sh, gl.COMPILE_STATUS), log: gl.getShaderInfoLog(sh) };
    }
    const out = { shaders: {}, links: {} };
    // A failure names its line: show that line of the GLSL beside the message.
    const line = (f, log) => { const m = /0:(\d+):/.exec(log || ''); if (!m) return ''; const lines = f.glsl.split('\n'); const n = Number(m[1]); return ' | lines: ' + lines.slice(Math.max(0, n - 2), n + 1).map(l => l.trim().slice(0, 300)).join(' / '); };
    for (const [name, c] of Object.entries(compiled)) out.shaders[name] = { stage: c.stage, ok: c.ok, log: c.ok ? '' : String(c.log).replace(/[\u0000-\u001f]+/g, ' ').trim().slice(0, 400) + line(functions.find(f => f.name === name), c.log) };
    for (const [fname, f] of Object.entries(compiled)) {
      if (f.stage !== 'fragment' || !f.ok) continue;
      let linked = null, log = '';
      for (const [vname, v] of Object.entries(compiled)) {
        if (v.stage !== 'vertex' || !v.ok) continue;
        const p = gl.createProgram(); gl.attachShader(p, v.shader); gl.attachShader(p, f.shader); gl.linkProgram(p);
        if (gl.getProgramParameter(p, gl.LINK_STATUS)) { linked = vname; break; }
        log = String(gl.getProgramInfoLog(p)).slice(0, 400);
      }
      out.links[fname] = { linked, log };
    }
    return out;
  }, library.functions);
  if (result.error) { check(`${library.file}: WebGL2`, false, result.error); continue; }
  for (const [name, s] of Object.entries(result.shaders)) check(`${library.file}: ${name} (${s.stage}) compiles`, s.ok, s.log);
  for (const [name, l] of Object.entries(result.links)) check(`${library.file}: ${name} links${l.linked ? ` with ${l.linked}` : ''}`, !!l.linked, l.linked ? '' : l.log);
}
await browser.close();
console.log(failures === 0 ? 'metal corpus probe: all passed' : `metal corpus probe: ${failures} failed`);
process.exit(failures === 0 ? 0 : 1);
