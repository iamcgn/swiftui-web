# WebGPU painter: results so far (Dec 30-31, 2026)

Real speed on a real GPU is still open: it comes from `page.html` on Corey's Mac and iPhone.

## Pictures
Chromium 161, hosted Linux, software GPU: 1,322 recorded renders (56 screens of the apps, 1,266 of the
gallery). Against today's WebGL painter the WebGPU one is within 3% of pixels (Tier B's tolerance) on all
1,322, worst 1.5%; against Canvas2D on all that Canvas2D drew in the replay (4 mesh-gradient fixtures
failed there because of how the replay passed their bitmaps, not in the app). No recorded render holds a
SwiftUI shader effect or a SceneKit mesh: those are untested, and shader effects need WGSL.

## Where a frame's time goes
JavaScript time of the painters with every GL call a no-op (one server CPU: compare columns, not devices):

| screen | today's WebGL | new design on WebGL | of it before any GL call | GL calls today / new |
|---|---|---|---|---|
| Swift Charts page | 6.2 ms | 4.3 | 4.0 | 47,465 / 23,587 |
| Ember onboarding | 3.0 | 2.9 | 2.7 | 14,426 / 4,384 |
| Ember feed | 1.9 | 2.6 | 1.4 | 5,657 / 2,913 |
| Buttoncraft | 0.6 | 0.4 | 0.3 | 1,662 / 938 |

No graphics API removes the third column. Around the painter, a scrolled Ember frame spent about 12.5 ms in
layout, the display list and its encoding (median, hosted Linux), which no painter touches either.

## Gaps
| WebGL2 can't, WebGPU can | Needed by a sweep app today |
|---|---|
| Compute kernels (`kernel` functions, `MTLComputeCommandEncoder`) | No |
| Writable storage buffers, atomics in shaders | No |
| Indirect draws | No |
| Reading a multisampled texture's samples in a shader | No |

Two apps draw with Metal: OscarWeather (radar and wind layers in MapLibre) and OldOS (the camera's iris,
an `MTKView`). Both use render pipelines only, which WebGL2 can draw; draft PR 1532 does the MapLibre one.
WebGPU does not close: drawing inside MapLibre's own WebGL2 context, reading the destination for blend
modes and backdrop blur without a copy, and text, still rasterised by Canvas2D.

## Browser support
Safari 26+ (Mac, iPhone, iPad); Chrome and Edge 113+ on Mac, Windows, ChromeOS, 121+ on Android 12+, on
Linux only for some GPUs (144, 147); Firefox 141+ on Windows and 147+ on Apple silicon, not on Linux,
Intel Macs or Android. caniuse: about 87% of use worldwide. WebGL2 would have to stay as the fallback.

## A first hint of speed (not the answer)
Chrome 161 on a GitHub-hosted Mac, whose GPU is virtual ("Apple Paravirtual device"); two runs, same
page. "In a row": 12 frames sent, then waited for once, per frame. "One frame": to finished pixels.

| screen | in a row, ms: WebGL today / new on WebGL / WebGPU | one frame, ms: Canvas2D / WebGL today / WebGPU |
|---|---|---|
| Swift Charts page | 21.1-25.5 / 13.9-15.0 / 8.0-8.8 | 5.0-5.3 / 29.9-30.1 / 27.5-29.2 |
| Ember onboarding | 34.9-36.9 / 34.7-39.5 / 17.2-17.6 | 39.8-48.4 / 36.9-39.8 / 30.8-31.8 |
| Buttoncraft | 10.7-12.7 / 11.4-12.2 / 5.7-5.8 | 15.0-16.2 / 16.2-22.0 / 12.3-12.4 |
| Simple list | 5.9-6.5 / 6.4-6.8 / 3.4 | 5.1-5.2 / 9.6-12.6 / 10.4-11.6 |
| Ember feed | 8.6-10.0 / 10.9-16.5 / 11.0-11.2 | 29.3-29.6 / 16.4-16.7 / 18.3-22.2 |
| Landing page | 5.4-6.2 / 7.2-7.6 / 7.5-7.6 | 15.4-15.6 / 11.1-15.5 / 15.9-19.5 |
| 2048 | 2.4-2.5 / 2.4-2.5 / 2.6-3.0 | 2.8-3.0 / 5.8-6.5 / 8.0-8.3 |

In a row WebGPU is 1.4 times as fast as today's WebGL (geometric mean), up to about 3 times on Charts and
slower on the Ember feed and the landing page. For one frame the two are level. The new design on WebGL is
no faster than today's, so where WebGPU wins it is the API, not the redesign.
In that run WebGPU's end was the queue's own signal and WebGL's a pixel read back; the page now reads a
pixel for both. Real Safari on that Mac offered no WebGPU adapter (a virtual machine), so Safari is untested.

## Recommendation, until the real numbers are in
Don't build a third painter yet. Use WebGPU for Metal compute when an app needs it; none does today.
What would change that: on Corey's Mac and iPhone, WebGPU at least 1.5 times as fast as today's WebGL on
the busy screens, or scrolls that miss refreshes with WebGL and not with WebGPU. Decision 0020 asks for the
same kind of proof. The cost would be a second shading language in the Metal translator (WGSL), about
25 KB more compressed script (its WebGL twin counted), and WebGL kept beside it for the browsers without WebGPU.
