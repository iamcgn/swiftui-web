// The built page in real Safari through safaridriver (GitHub's hosted Mac): runs the test, keeps
// the results and pictures.   node check-safari.mjs <page dir> <out dir>
import { spawn } from 'node:child_process';
import { createServer } from 'node:http';
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
const [dir, out] = process.argv.slice(2); mkdirSync(out, { recursive: true });
const server = createServer((q, r) => { try { const f = q.url === '/' ? 'index.html' : q.url.slice(1); r.setHeader('content-type', f.endsWith('html') ? 'text/html' : 'application/json'); r.end(readFileSync(join(dir, f))); } catch { r.statusCode = 404; r.end(); } }).listen(8790, '127.0.0.1');
const driver = spawn('safaridriver', ['-p', '4456'], { stdio: 'inherit' });
const wait = ms => new Promise(r => setTimeout(r, ms)); await wait(2500);
const call = async (method, path, body) => { const r = await fetch('http://127.0.0.1:4456' + path, { method, body: body && JSON.stringify(body), headers: { 'content-type': 'application/json' } }); const j = await r.json(); if (j.value && j.value.error) throw new Error(j.value.error + ': ' + j.value.message); return j.value; };
let session;
try {
  session = (await call('POST', '/session', { capabilities: { alwaysMatch: { browserName: 'safari' } } }));
  console.log(JSON.stringify(session.capabilities));
  const s = '/session/' + session.sessionId, js = script => call('POST', s + '/execute/sync', { script, args: [] });
  await call('POST', s + '/window/rect', { width: 1200, height: 900 }).catch(() => {});
  await call('POST', s + '/url', { url: 'http://127.0.0.1:8790/' });
  await js(`window.__errs = []; addEventListener('error', e => __errs.push(String(e.message))); addEventListener('unhandledrejection', e => __errs.push(String(e.reason)));`);
  for (let k = 0; k < 60 && await js(`return document.getElementById('start').disabled`); k++) await wait(500);
  console.log('env: ' + await js(`return document.getElementById('env').textContent`));
  await js(`document.getElementById('start').click()`);
  const shot = async n => writeFileSync(join(out, n), Buffer.from(await call('GET', s + '/screenshot'), 'base64'));
  await wait(9000); await shot('safari-during.png');
  for (let k = 0; k < 420 && await js(`return document.getElementById('result').hidden`); k++) await wait(1000);
  await shot('safari-after.png');
  writeFileSync(join(out, 'safari.json'), await js(`return document.getElementById('text').value`));
  console.log(await js(`return document.getElementById('verdict').textContent + ' | ' + document.getElementById('more').textContent + ' | ' + JSON.stringify(__errs)`));
} catch (e) { console.log('safari: ' + e.stack); }
if (session) await call('DELETE', '/session/' + session.sessionId).catch(() => {});
driver.kill(); server.close();
