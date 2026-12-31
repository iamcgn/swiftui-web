// For browsers no script drives (Safari in a simulator): with ?report=<name>, the page says after
// a few seconds what it drew with and what went wrong.
(() => {
  const name = new URLSearchParams(location.search).get('report'); if (!name) return;
  const errors = []; addEventListener('error', e => errors.push(String(e.message))); addEventListener('unhandledrejection', e => errors.push('rejected: ' + String(e.reason && e.reason.message || e.reason)));
  const old = console.error; console.error = (...a) => { errors.push(a.join(' ').slice(0, 600)); old(...a); };
  const say = (when) => { const g = globalThis.__swiftuiwebGPU, M = globalThis.__swiftuiwebMetal, v = M && [...M.views][0];
    fetch('/report', { method: 'POST', body: JSON.stringify({ name, when, agent: navigator.userAgent, secure: isSecureContext, gpu: g && { name: g.name, reason: g.reason, device: !!g.device, features: g.device && [...g.device.features] }, frames: v && v.frames, ms: v && +(v.spent / Math.max(1, v.frames)).toFixed(2), presents: M && M.presents, stats: M && M.stats, errors: errors.concat(M ? M.errors : []), size: v && [v.canvas.width, v.canvas.height] }) }).catch(() => {}); };
  for (const s of [5, 12, 25]) setTimeout(() => say(s), s * 1000);
})();
