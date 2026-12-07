// Finds Chromium launch options that give the page WebGL2 on this machine, for the WebGL probes.
// CI's hosted Mac VMs have no GPU of their own, and which mode gives WebGL there (old headless,
// new headless, a window, SwiftShader) differs between Chromium builds, so try each in turn and
// log what each gave. Returns { headless, args, renderer }, or throws with the table.
import { chromium } from 'playwright';

// Tells ci-software-gl.mjs (CI's preload on the laptop-sweep Mac) to leave these launches as
// they are: the WebGL probes need whatever WebGL this machine has, not forced SwiftShader.
globalThis.__swiftuiwebOwnGL = true;

const SWIFTSHADER = ['--enable-unsafe-swiftshader', '--use-angle=swiftshader'];
const NO_VSYNC = ['--ignore-gpu-blocklist', '--disable-gpu-vsync', '--disable-frame-rate-limit'];
const CANDIDATES = [
  { name: 'headless, SwiftShader', headless: true, args: SWIFTSHADER },
  { name: 'headless, ANGLE SwiftShader WebGL', headless: true, args: ['--use-gl=angle', '--use-angle=swiftshader-webgl', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] },
  { name: 'new headless, SwiftShader', headless: false, args: ['--headless=new', ...SWIFTSHADER] },
  { name: 'new headless, GPU', headless: false, args: ['--headless=new', '--ignore-gpu-blocklist'] },
  // A runner under a macOS user with no login session (the Mac's laptop-ci runner, a LaunchDaemon)
  // gets a GPU WebGL2 context, but compositing on the GPU there never hands back a frame, so
  // every screenshot times out: composite in software and keep WebGL on the GPU.
  { name: 'new headless, GPU, software compositing', headless: false, args: ['--headless=new', '--ignore-gpu-blocklist', '--disable-gpu-compositing'] },
  { name: 'window, GPU', headless: false, args: ['--ignore-gpu-blocklist'] },
  { name: 'window, SwiftShader', headless: false, args: SWIFTSHADER },
  // A login session that fast user switching has put in the background (the laptop-ci runner's
  // ghci) gets no display refresh, and Chrome waits on it for every frame: draw without vsync
  // and without a frame-rate limit, so frames come on demand. Last, so no machine that already
  // gets frames picks a different mode.
  { name: 'new headless, GPU, no vsync', headless: false, args: ['--headless=new', ...NO_VSYNC] },
  { name: 'headless shell, GPU, no vsync', headless: true, args: ['--use-angle=metal', ...NO_VSYNC] },
  { name: 'window, GPU, no vsync', headless: false, args: [...NO_VSYNC, '--disable-backgrounding-occluded-windows', '--disable-renderer-backgrounding'] },
];

async function tryOne(c) {
  let browser;
  try {
    browser = await chromium.launch({ headless: c.headless, args: c.args, timeout: 30000 });
    const page = await browser.newPage();
    await page.setContent('<canvas width="64" height="64"></canvas>');
    const r = await page.evaluate(() => {
      const gl = document.querySelector('canvas').getContext('webgl2');
      if (!gl) return { ok: false, why: 'no WebGL2 context' };
      gl.clearColor(1, 0, 0, 1);
      gl.clear(gl.COLOR_BUFFER_BIT);
      const info = gl.getExtension('WEBGL_debug_renderer_info');
      return { ok: true, renderer: String(info ? gl.getParameter(info.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER)) };
    });
    // The probes screenshot every page: a mode whose frames never come back is no use to them.
    if (r.ok) {
      try { await page.screenshot({ timeout: 15000 }); }
      catch (e) { return { ok: false, why: `WebGL2 (${r.renderer}), but a screenshot timed out` }; }
    }
    return r;
  } catch (e) {
    return { ok: false, why: String(e).split('\n')[0].slice(0, 200) };
  } finally {
    if (browser) await browser.close().catch(() => {});
  }
}

export async function webglLaunch() {
  const rows = [];
  for (const c of CANDIDATES) {
    const r = await tryOne(c);
    rows.push(`  ${r.ok ? 'WebGL2' : 'none  '}  ${c.name}: ${r.ok ? r.renderer : r.why}`);
    if (r.ok) {
      console.log('WebGL launch options tried:\n' + rows.join('\n'));
      return { headless: c.headless, args: c.args, renderer: r.renderer, name: c.name };
    }
  }
  throw new Error('no launch mode gives WebGL2 here:\n' + rows.join('\n'));
}
