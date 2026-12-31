// The comparison as a page, so any browser runs it with nothing installed: each scene opens in a
// frame, is stepped by hand and timed, and the two devices' pictures of one moment are compared.
// With a server that takes /report (serve.mjs) the numbers are posted there too.
//   bench.html?report=<name>[&quick][&timer][&only=<words of a scene's name>]
(() => {
  const ask = new URLSearchParams(location.search), $ = (s) => document.querySelector(s), say = (t, bad) => { $('#say').textContent = t; $('#say').className = bad ? 'bad' : ''; };
  const post = (o) => ask.get('report') && fetch('/report', { method: 'POST', body: JSON.stringify({ name: ask.get('report'), ...o }) }).catch(() => {});
  const wait = (ms) => new Promise(r => setTimeout(r, ms)), middle = (a) => a.sort((x, y) => x - y)[a.length >> 1];
  addEventListener('error', (e) => { say('Something went wrong: ' + e.message, true); post({ failed: e.message }); });
  addEventListener('unhandledrejection', (e) => { say('Something went wrong: ' + (e.reason?.message || e.reason), true); post({ failed: String(e.reason) }); });
  const open = async (query) => {
    const f = document.createElement('iframe'), errors = []; $('#stage').replaceChildren(f);
    f.src = `index.html?bare&${query}${ask.has('timer') ? '&timer' : ''}`;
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
  // The same scene written straight in WebGL2, with no Metal and no Swift: what that API could do
  // at best, to tell the API's cost from the cost of decision 0031's device.
  const byHand = async (kind, count, [w, h]) => {
    const c = document.createElement('canvas'); c.width = w; c.height = h; c.style.width = '100%'; $('#stage').replaceChildren(c);
    const gl = c.getContext('webgl2', { antialias: false, alpha: false }), program = gl.createProgram(), each = kind === 'draws';
    const shader = (type, text) => { const o = gl.createShader(type); gl.shaderSource(o, '#version 300 es\nprecision highp float;\n' + text); gl.compileShader(o); gl.attachShader(program, o); };
    shader(gl.VERTEX_SHADER, (each ? 'uniform vec4 place, color;' : 'layout(location=0) in vec4 one; uniform vec2 size;') + 'out vec2 at; out vec3 tint; void main() { vec2 k = vec2(gl_VertexID & 1, gl_VertexID >> 1) * 2.0 - 1.0; at = k; ' +
      (each ? 'tint = color.rgb; gl_Position = vec4(place.xy + k * place.zw, 0.0, 1.0); }' : 'tint = vec3(0.5 + 0.5 * cos(one.z), 0.4, 0.5 + 0.5 * sin(one.z)); gl_Position = vec4(one.xy + k * size, 0.0, 1.0); }'));
    shader(gl.FRAGMENT_SHADER, 'in vec2 at; in vec3 tint; out vec4 c; void main() { float a = 1.0 - smoothstep(0.7, 1.0, dot(at, at)); c = vec4(tint, 1.0) * a; }');
    gl.linkProgram(program); gl.useProgram(program); gl.viewport(0, 0, w, h); gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA); gl.clearColor(1, 1, 1, 1);
    const at = (n) => gl.getUniformLocation(program, n), place = at('place'), color = at('color'), ratio = w / h, side = 0.6 / Math.sqrt(count), all = new Float32Array(count * 4), one = new Uint8Array(4);
    if (!each) { gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer()); gl.enableVertexAttribArray(0); gl.vertexAttribPointer(0, 4, gl.FLOAT, false, 0, 0); gl.vertexAttribDivisor(0, 1); gl.uniform2f(at('size'), side / ratio, side); }
    let f = 0; const frame = () => {
      const time = ++f / 60; gl.clear(gl.COLOR_BUFFER_BIT);
      for (let n = 0; n < count; n++) {
        const turn = n * 2.39996 + time * 0.3, out = Math.sqrt(n / count) * 0.92, x = Math.cos(turn) * out / ratio, y = Math.sin(turn) * out;
        if (each) { gl.uniform4f(place, x, y, side / ratio, side); gl.uniform4f(color, 0.5 + 0.5 * Math.cos(n * 0.01), 0.4, 0.5 + 0.5 * Math.sin(n * 0.01), 1); gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4); } else { all[n * 4] = x; all[n * 4 + 1] = y; all[n * 4 + 2] = n * 0.01; }
      }
      if (!each) { gl.bufferData(gl.ARRAY_BUFFER, all, gl.DYNAMIC_DRAW); gl.drawArraysInstanced(gl.TRIANGLE_STRIP, 0, 4, count); }
    };
    const settle = () => gl.readPixels(0, 0, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, one), total = []; frame(); settle(); const start = performance.now();
    while (total.length < 5 || total.length < 25 && performance.now() - start < 1000) { await wait(4); const a = performance.now(); for (let i = 0; i < 12; i++) frame(); settle(); total.push((performance.now() - a) / 12); }
    return { total: +middle(total).toFixed(2), gl: gl.getError() };
  };
  const cases = [['200 draw calls', 'scene=swarm&kind=draws&count=200', 1], ['1,000 draw calls', 'scene=swarm&kind=draws&count=1000', 1], ['4,000 draw calls', 'scene=swarm&kind=draws&count=4000', 1],
    ['1,000 instances, one draw', 'scene=swarm&kind=instances&count=1000', 1], ['10,000 instances, one draw', 'scene=swarm&kind=instances&count=10000', 1], ['50,000 instances, one draw', 'scene=swarm&kind=instances&count=50000', 1],
    ['Lit cubes', 'scene=cubes'], ['100,000 particles (compute)', 'scene=particles'], ['Fractal', 'scene=fractal'], ['Blurred glow (compute)', 'scene=glow']].filter((c, i) => (!ask.has('quick') || i % 3 === 1) && (!ask.get('only') || new RegExp(ask.get('only')).test(c[0])));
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
      if (both && row.webgpu.size) row.byHand = await byHand(/kind=(\w+)/.exec(query)[1], +/count=(\d+)/.exec(query)[1], row.webgpu.size).catch(e => ({ failed: e.message }));
      rows.push(row); const cell = (r) => !r ? '' : r.failed ? 'failed' : `${r.total} ms`, tr = document.createElement('tr');
      for (const t of [name, cell(row.webgpu), both ? cell(row.webgl) : 'can\u2019t', row.match ? `${row.match}%` : '']) tr.append(Object.assign(document.createElement('td'), { textContent: t }));
      $('tbody').append(tr); post({ row, pictures: ask.has('pictures') && /^(1,000 draw|10,000|Lit|100,000|Fractal|Blurred)/.test(name) ? { webgpu: seen.webgpu?.url, webgl: seen.webgl?.url } : undefined });
    }
    $('#stage').replaceChildren(); const bad = rows.some(r => r.webgpu.failed);
    say(bad ? 'Done, and some scenes failed.' : 'Done. Times are for one frame, app and GPU together; lower is better.', bad); post({ done: true, agent: navigator.userAgent, dpr: devicePixelRatio, rows });
    globalThis.benchRows = rows;
  })();
})();
