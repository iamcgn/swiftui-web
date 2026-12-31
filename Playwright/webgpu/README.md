# WebGPU painter experiment

Does a WebGPU painter make SwiftUIWeb faster, and which gaps does it close? Nothing here ships: no
file of the shipped painters is changed, and the workflows run only on `claude/webgpu-painter-spike`,
on GitHub's hosted machines.

| File | What it is |
|---|---|
| `painter-gpu.js` | One frontend (display list → frame graph) with a WebGPU and a WebGL2 backend |
| `recorder-page.js`, `record-*.mjs`, `record-preload.mjs` | Record display lists from the published site: every screenshot of the apps' probes, scrolls, every gallery fixture and step |
| `bench.js` | The four painters over recorded frames: pictures and times |
| `compare.mjs` | Runs that in Chromium: `--pixels`, `--bench` |
| `page.html`, `build-page.mjs`, `check-page.mjs` | The speed-test page to open on a real device |
| `node-replay.mjs` | Without a browser: Dawn's node bindings against Skia; `--cpu` for the JavaScript's share |

The same graph runs on both APIs on purpose: today's WebGL painter against the new WebGPU one mixes
two changes (a new API and a deferred design). The new design on WebGL2 separates them.
