// The pictures in a reports file as files, and the numbers as a table: pictures.mjs <out>
import { readFileSync, writeFileSync } from 'node:fs'; const dir = process.argv[2];
const lines = readFileSync(`${dir}/reports.jsonl`, 'utf8').trim().split('\n').map(l => JSON.parse(l)), kept = [];
for (const l of lines) {
  for (const [gpu, url] of Object.entries(l.pictures || {})) if (url) writeFileSync(`${dir}/${l.name}-${l.row.scene.replace(/\W+/g, '-')}-${gpu}.png`, Buffer.from(url.split(',')[1], 'base64'));
  delete l.pictures; kept.push(l);
  if (l.failed) console.log(`${l.name}: ${l.failed}`);
  if (l.done) { console.log(`\n${l.name}  dpr ${l.dpr}  ${l.agent}`); const f = (r) => !r ? '-' : r.failed ? 'FAILED ' + r.failed.slice(0, 200) : `${r.total} ms (script ${r.script}, app ${r.app}, ${r.frames} frames, ${r.size})` + (r.errors ? ' ERRORS ' + r.errors[0] : ''); for (const r of l.rows) console.log(`${r.scene} [${r.gpu}] | WebGPU ${f(r.webgpu)} | WebGL ${f(r.webgl)} | WebGL2 by hand ${r.byHand?.total ?? r.byHand?.failed ?? '-'} | match ${r.match ?? '-'}`); }
}
writeFileSync(`${dir}/reports.jsonl`, kept.map(l => JSON.stringify(l)).join('\n') + '\n');
