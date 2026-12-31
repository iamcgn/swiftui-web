// The comparison as a page, so any browser runs it with nothing installed: each scene opens in a
// frame, is stepped by hand and timed, and the two devices' pictures of one moment are compared.
// With a server that takes /report (serve.mjs) the numbers are posted there too.
//   bench.html?report=<name>&quick
(() => {
  const ask = new URLSearchParams(location.search), $ = (s) => document.querySelector(s), say = (t, bad) => { $('#say').textContent = t; $('#say').className = bad ? 'bad' : ''; };
  const post = (o) => ask.get('report') && fetch('/report', { method: 'POST', body: JSON.stringify({ name: ask.get('report'), ...o }) }).catch(() => {});
  const wait = (ms) => new Promise(r => setTimeout(r, ms)), middle = (a) => a.sort((x, y) => x - y)[a.length >> 1];
  addEventListener('error', (e) => { say('Something went wrong: ' + e.message, true); post({ failed: e.message }); });
  addEventListener('unhandledrejection', (e) => { say('Something went wrong: ' + (e.reason?.message || e.reason), true); post({ failed: String(e.reason) }); });
  const open = async (query) => {
    const f = document.createElement('iframe'), errors = []; $('#stage').replaceChildren(f);
    f.src = `index.html?bare&${query}`;
    for (let n = 0; n < 400; n++) {
      await wait(50); const w = f.contentWindow;
      if (w && !w.__watched && w.location.href !== 'about:blank') { w.__watched = true; w.addEventListener('error', (e) => errors.push(String(e.message))); w.addEventListener('unhandledrejection', (e) => errors.push(String(e.reason?.stack || e.reason).slice(0, 500))); }
      if (errors.length) throw new Error(`${query}: ${errors[0]}`);
      const gpu = w?.__swiftuiwebGPU; if (gpu && gpu.reason && !query.includes('gpu=webgl')) throw new Error(gpu.reason);
      if (w?.__swiftuiwebMetalView?.frames >= 3) return { w, v: w.__swiftuiwebMetalView, errors };
    }
    throw new Error(`${query}: nothing was drawn in 20 seconds`);
  };
  const picture = ({ w, v }) => {
    v.stopped = true; w.cancelAnimationFrame(v.request); while (v.frames < 29) v.step(v.frames * 16);
    v.step(480);   // the scenes go by the frame's number; read in the task that drew it, before the browser takes the canvas
    const c = document.createElement('canvas'), W = c.width = Math.min(1000, v.canvas.width), H = c.height = Math.round(W * v.canvas.height / v.canvas.width), g = c.getContext('2d', { willReadFrequently: true });
    g.fillStyle = '#fff'; g.fillRect(0, 0, W, H); g.drawImage(v.canvas, 0, 0, W, H);
    return { data: g.getImageData(0, 0, W, H).data, url: c.toDataURL('image/png') };
  };
  const time = async ({ w, v }) => {
    const one = new Uint8Array(4), settle = () => v.gl ? v.gl.readPixels(0, 0, 1, 1, v.gl.RGBA, v.gl.UNSIGNED_BYTE, one) : w.__swiftuiwebGPU.device.queue.onSubmittedWorkDone();
    const real = v.ask, swift = [], script = [], total = []; v.ask = (...a) => { const s = performance.now(), r = real(...a); swift.push(performance.now() - s); return r; };
    v.step(0); await settle(); let s = performance.now(); v.step(16); await settle();
    const each = Math.max(1, Math.min(12, Math.ceil(150 / Math.max(1, performance.now() - s)))), start = performance.now();
    while (total.length < 5 || total.length < 25 && performance.now() - start < 1500) {
      await wait(4); const a = performance.now();
      for (let i = 0; i < each; i++) { s = performance.now(); v.step(s); script.push(performance.now() - s); }
      await settle(); total.push((performance.now() - a) / each);
    }
    v.ask = real; const n = (a) => +middle(a).toFixed(2);
    return { total: n(total), script: n(script), app: n(swift), frames: script.length, batch: each, size: [v.canvas.width, v.canvas.height] };
  };
  const cases = [['200 draw calls', 'scene=swarm&kind=draws&count=200', 1], ['1,000 draw calls', 'scene=swarm&kind=draws&count=1000', 1], ['4,000 draw calls', 'scene=swarm&kind=draws&count=4000', 1],
    ['1,000 instances, one draw', 'scene=swarm&kind=instances&count=1000', 1], ['10,000 instances, one draw', 'scene=swarm&kind=instances&count=10000', 1], ['50,000 instances, one draw', 'scene=swarm&kind=instances&count=50000', 1],
    ['Lit cubes', 'scene=cubes'], ['100,000 particles (compute)', 'scene=particles'], ['Fractal', 'scene=fractal'], ['Blurred glow (compute)', 'scene=glow']].filter((c, i) => !ask.has('quick') || i % 3 === 1);
  (async () => {
    if (!navigator.gpu) { say(isSecureContext ? 'This browser has no WebGPU, so Metal can\u2019t draw here.' : 'WebGPU needs a secure page.', true); post({ failed: 'no navigator.gpu' }); return; }
    const rows = []; $('table').hidden = false;
    for (const [name, query, both] of cases) {
      const row = { scene: name }, seen = {}; say(`Running: ${name}`);
      for (const gpu of both ? ['webgpu', 'webgl'] : ['webgpu']) try {
        const o = await open(query + (gpu === 'webgl' ? '&gpu=webgl' : '')); seen[gpu] = picture(o); row[gpu] = await time(o);
        if (o.w.__swiftuiwebMetal?.errors.length) row[gpu].errors = o.w.__swiftuiwebMetal.errors.slice(0, 3);
        row.gpu ??= o.w.__swiftuiwebGPU?.name;
      } catch (e) { row[gpu] = { failed: e.message }; if (!rows.length && gpu === 'webgpu') { say('WebGPU didn\u2019t start: ' + e.message, true); } }
      if (seen.webgpu && seen.webgl) { const a = seen.webgpu.data, b = seen.webgl.data; let off = 0; for (let i = 0; i < a.length; i += 4) if (Math.abs(a[i] - b[i]) + Math.abs(a[i + 1] - b[i + 1]) + Math.abs(a[i + 2] - b[i + 2]) > 48) off++; row.match = +(100 - off * 400 / a.length).toFixed(2); }
      rows.push(row); const cell = (r) => !r ? '' : r.failed ? 'failed' : `${r.total} ms`, tr = document.createElement('tr');
      for (const t of [name, cell(row.webgpu), both ? cell(row.webgl) : 'can\u2019t', row.match ? `${row.match}%` : '']) tr.append(Object.assign(document.createElement('td'), { textContent: t }));
      $('tbody').append(tr); post({ row, pictures: ask.has('pictures') && /^(1,000 draw|10,000|Lit|100,000|Fractal|Blurred)/.test(name) ? { webgpu: seen.webgpu?.url, webgl: seen.webgl?.url } : undefined });
    }
    $('#stage').replaceChildren(); const bad = rows.some(r => r.webgpu.failed);
    say(bad ? 'Done, and some scenes failed.' : 'Done. Times are for one frame, app and GPU together; lower is better.', bad); post({ done: true, agent: navigator.userAgent, dpr: devicePixelRatio, rows });
    globalThis.benchRows = rows;
  })();
})();
