// Asks for the page's GPU device before the app starts, for `MTLCreateSystemDefaultDevice()`,
// which can't wait for one. Without WebGPU the app gets nil, as on a device without Metal, and
// `__swiftuiwebGPU.reason` says why.
globalThis.__swiftuiwebGPUReady = (async () => {
  const out = globalThis.__swiftuiwebGPU = { device: null, reason: '' };
  try {
    if (!globalThis.isSecureContext) { out.reason = 'WebGPU needs a secure page (https)'; return out; }
    if (!navigator.gpu) { out.reason = 'this browser has no WebGPU'; return out; }
    const wait = (p, what) => Promise.race([p, new Promise((_, no) => setTimeout(() => no(new Error(what + ' took over 4 seconds')), 4000))]);
    const adapter = await wait(navigator.gpu.requestAdapter({ powerPreference: 'high-performance' }), 'finding a GPU');
    if (!adapter) { out.reason = 'WebGPU found no GPU it can use'; return out; }
    const wanted = ['float32-filterable', 'float32-blendable', 'bgra8unorm-storage', 'depth32float-stencil8', 'rg11b10ufloat-renderable', 'texture-formats-tier1', 'texture-formats-tier2'];
    const raised = ['maxTextureDimension2D', 'maxTextureDimension3D', 'maxBufferSize', 'maxStorageBufferBindingSize', 'maxStorageBuffersPerShaderStage', 'maxStorageTexturesPerShaderStage', 'maxSampledTexturesPerShaderStage', 'maxSamplersPerShaderStage',
      'maxUniformBuffersPerShaderStage', 'maxInterStageShaderVariables', 'maxColorAttachments', 'maxColorAttachmentBytesPerSample', 'maxComputeWorkgroupStorageSize', 'maxComputeInvocationsPerWorkgroup', 'maxComputeWorkgroupSizeX', 'maxComputeWorkgroupSizeY',
      'maxComputeWorkgroupSizeZ', 'minStorageBufferOffsetAlignment', 'minUniformBufferOffsetAlignment', 'maxVertexBuffers', 'maxVertexAttributes'];
    const requiredLimits = {};
    for (const n of raised) if (adapter.limits[n] !== undefined) requiredLimits[n] = adapter.limits[n];
    out.device = await wait(adapter.requestDevice({ requiredFeatures: wanted.filter(f => adapter.features.has(f)), requiredLimits }), 'opening the GPU');
    out.name = [adapter.info?.vendor, adapter.info?.architecture, adapter.info?.description].filter(Boolean).join(' ') || 'WebGPU';
  } catch (e) { out.reason = 'WebGPU did not start: ' + (e && e.message || e); }
  return out;
})();
await globalThis.__swiftuiwebGPUReady;
// @ts-check
import { instantiate } from './instantiate.js';
import { defaultBrowserSetup } from './platforms/browser.js';


/** @type {import('./index.d').init} */
async function initBrowser(_options) {
    /** @type {import('./index.d').Options} */
    const options = _options || {
    };
    let module = options.module;
    if (!module) {
        module = fetch(new URL("MetalDemo.wasm", import.meta.url))
    }
    const instantiateOptions = await defaultBrowserSetup({
        module,
    })
    return await instantiate(instantiateOptions);
}


/** @type {import('./index.d').init} */
export async function init(options) {
        return initBrowser(options);
    }