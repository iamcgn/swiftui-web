// A static server for the packed demo that also writes down what pages post to /report.
//   node serve.mjs <dir> <port> <reports file>
import { createServer } from 'node:http'; import { readFile, appendFile } from 'node:fs/promises'; import { join, extname, normalize } from 'node:path';
const [dir, port, reports] = process.argv.slice(2), types = { '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.wasm': 'application/wasm', '.json': 'application/json', '.txt': 'text/plain' };
const answer = async (q, s) => {
  if (q.method === 'POST') { let b = ''; for await (const c of q) b += c; await appendFile(reports, b + '\n'); s.end('ok'); return; }
  const path = normalize(decodeURIComponent(new URL(q.url, 'http://x').pathname)); 
  try { const data = await readFile(join(dir, path.endsWith('/') ? path + 'index.html' : path)); s.writeHead(200, { 'content-type': types[extname(path)] || (path.endsWith('/') ? 'text/html' : 'application/octet-stream') }); s.end(data); } catch { s.writeHead(404); s.end(); }
};
for (const host of ['127.0.0.1', '::1']) createServer(answer).on('error', () => {}).listen(+port, host);   // a simulator asks for localhost by either
