// The WebGL2 device's replay (decision 0031), cut from Sources/MapLibre/WebDrawing.swift, as a
// script that gives it to Runtime/view.js, so one demo runs on both devices.
import { readFileSync, writeFileSync } from 'node:fs'; import { fileURLToPath } from 'node:url';
const text = readFileSync(fileURLToPath(new URL('../../Sources/MapLibre/WebDrawing.swift', import.meta.url)), 'utf8').replaceAll('\\\\', '\\');
const from = text.lastIndexOf('\n', text.indexOf('const typed = (gl, a, type)')), to = text.indexOf('const custom = (el, id)');
let body = text.slice(from, to);
for (const helper of ['bytes']) if (!body.includes(`const ${helper} =`)) { const at = text.indexOf(`const ${helper} =`); body = text.slice(at, text.indexOf('\n', at)) + body; }
writeFileSync(process.argv[2], `(() => {\n${body}\nglobalThis.__swiftuiwebMetalGL = replay;\n})();\n`);
