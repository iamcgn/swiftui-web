// Metal's commands on the page's WebGPU device (Docs/decisions/0032-metal-on-webgpu.md). Swift
// records a command buffer as numbers, with the bytes it needs beside them, and hands both over
// at `commit()`; this replays them. Resources go by the ids Swift gave them. A pipeline is made
// at its first draw, since WebGPU's fixes what Metal leaves to the encoder (the primitive, cull
// mode, depth state) and the attachments' formats.
//
// globalThis.__swiftuiwebGPU is the device, asked for before the app starts (boot.js), because
// `MTLCreateSystemDefaultDevice()` can't wait for one.
(() => {
  if (globalThis.__swiftuiwebMetal) return;
  const boot = globalThis.__swiftuiwebGPU;
  if (!boot || !boot.device) return;
  const dev = boot.device, queue = dev.queue, limits = dev.limits, has = f => dev.features.has(f);
  const V = GPUShaderStage.VERTEX, F = GPUShaderStage.FRAGMENT, C = GPUShaderStage.COMPUTE;
  const align = (n, a) => Math.ceil(n / a) * a;
  const storageAlign = limits.minStorageBufferOffsetAlignment, uniformAlign = limits.minUniformBufferOffsetAlignment, ringAlign = Math.max(storageAlign, uniformAlign);
  const everyUse = GPUBufferUsage.STORAGE | GPUBufferUsage.UNIFORM | GPUBufferUsage.VERTEX | GPUBufferUsage.INDEX | GPUBufferUsage.INDIRECT | GPUBufferUsage.COPY_SRC | GPUBufferUsage.COPY_DST;
  const M = { errors: [], frames: 0, submits: 0, inflight: 0, stats: { draws: 0, passes: 0, pipelines: 0, bindGroups: 0, uploaded: 0, scratch: 0 }, views: new Set() };
  const buffers = new Map(), textures = new Map(), samplers = new Map(), pipelines = new Map(), depthStates = new Map();
  const say = (text) => { if (M.errors.length < 40) { M.errors.push(text); console.error('Metal on WebGPU: ' + text); } };
  dev.addEventListener('uncapturederror', e => say(String(e.error && e.error.message).slice(0, 1200)));
  dev.lost.then(i => { M.lost = i.message || i.reason || 'lost'; say('the GPU device was lost: ' + M.lost); for (const v of M.views) v.failed(M.lost); });

  // Pixel formats by Metal's numbers.
  const formats = { 1: ['r8unorm', 1], 10: ['r8unorm', 1], 12: ['r8snorm', 1], 13: ['r8uint', 1], 14: ['r8sint', 1], 20: ['r16unorm', 2], 22: ['r16snorm', 2], 23: ['r16uint', 2], 24: ['r16sint', 2], 25: ['r16float', 2],
    30: ['rg8unorm', 2], 32: ['rg8snorm', 2], 33: ['rg8uint', 2], 34: ['rg8sint', 2], 53: ['r32uint', 4], 54: ['r32sint', 4], 55: ['r32float', 4], 60: ['rg16unorm', 4], 62: ['rg16snorm', 4], 63: ['rg16uint', 4], 64: ['rg16sint', 4], 65: ['rg16float', 4],
    70: ['rgba8unorm', 4], 71: ['rgba8unorm-srgb', 4], 72: ['rgba8snorm', 4], 73: ['rgba8uint', 4], 74: ['rgba8sint', 4], 80: ['bgra8unorm', 4], 81: ['bgra8unorm-srgb', 4], 90: ['rgb10a2unorm', 4], 91: ['rgb10a2uint', 4], 92: ['rg11b10ufloat', 4], 93: ['rgb9e5ufloat', 4],
    103: ['rg32uint', 8], 104: ['rg32sint', 8], 105: ['rg32float', 8], 110: ['rgba16unorm', 8], 112: ['rgba16snorm', 8], 113: ['rgba16uint', 8], 114: ['rgba16sint', 8], 115: ['rgba16float', 8], 123: ['rgba32uint', 16], 124: ['rgba32sint', 16], 125: ['rgba32float', 16],
    250: ['depth16unorm', 2], 252: ['depth32float', 4], 253: ['stencil8', 1], 255: ['depth24plus-stencil8', 4], 260: ['depth32float-stencil8', 5] };
  const plain = f => f.replace('-srgb', '');
  const isDepth = f => f.startsWith('depth') || f === 'stencil8', hasStencil = f => f.endsWith('stencil8');
  const unfilterable = f => f.includes('32float') && !isDepth(f) && !has('float32-filterable');

  // MARK: Resources

  M.supportsFormat = (n) => { const f = formats[n]; if (!f) return false; if (/16(u|s)norm/.test(f[0])) return has('texture-formats-tier1'); if (f[0] === 'depth32float-stencil8') return has('depth32float-stencil8'); return true; };
  M.texture = (id, text) => {
    const d = JSON.parse(text), format = formats[d.format][0], depth = isDepth(format);
    let usage = GPUTextureUsage.TEXTURE_BINDING;
    if (d.samples === 1) usage |= GPUTextureUsage.COPY_DST | GPUTextureUsage.COPY_SRC;
    const colours = !depth && format !== 'rgb9e5ufloat' && !/snorm/.test(format) && (format !== 'rg11b10ufloat' || has('rg11b10ufloat-renderable'));
    if (d.target || d.samples > 1 || (d.levels > 1 && colours)) usage |= GPUTextureUsage.RENDER_ATTACHMENT;
    if (d.write) usage |= GPUTextureUsage.STORAGE_BINDING;
    const srgb = format.endsWith('-srgb') || (d.views && /^(rgba|bgra)8unorm$/.test(format));
    const texture = dev.createTexture({ label: d.label || `texture ${id}`, size: [d.width, d.height, d.type === '3d' ? d.depth : d.layers], format, dimension: d.type === '3d' ? '3d' : d.type === '1d' ? '1d' : '2d',
      mipLevelCount: d.levels, sampleCount: d.samples, usage, viewFormats: srgb ? [plain(format), plain(format) + '-srgb'] : [] });
    textures.set(id, { id, texture, format, type: d.type, views: new Map(), levels: d.levels, layers: d.layers, samples: d.samples, width: d.width, height: d.height });
  };
  M.picture = (id, bytes, x, y) => createImageBitmap(new Blob([bytes]), { premultiplyAlpha: 'premultiply' }).then(image => {
    const t = textures.get(id); if (!t) return;
    queue.copyExternalImageToTexture({ source: image, origin: [x, y] }, { texture: t.texture, premultipliedAlpha: true }, [Math.min(t.width, image.width - x), Math.min(t.height, image.height - y)]);
    if (t.levels > 1) { const e = dev.createCommandEncoder(); mipmaps(e, t); queue.submit([e.finish()]); }
  }, e => say('a picture did not decode: ' + e));
  M.sampler = (id, text) => {
    const d = JSON.parse(text);
    samplers.set(id, { id, linear: d.magFilter === 'linear' || d.minFilter === 'linear' || d.mipmapFilter === 'linear', sampler: dev.createSampler(d) });
  };
  M.depthState = (id, text) => { depthStates.set(id, JSON.parse(text)); };
  M.pipeline = (id, text) => { pipelines.set(id, Object.assign(JSON.parse(text), { id, variants: new Map() })); };
  M.release = (kind, id) => {
    if (kind === 0) { const b = buffers.get(id); if (b) { b.gpu.destroy(); buffers.delete(id); groups.clear(); } }
    else if (kind === 1) { const t = textures.get(id); if (t && t.texture) t.texture.destroy(); textures.delete(id); groups.clear(); }
    else if (kind === 2) samplers.delete(id); else if (kind === 3) pipelines.delete(id); else depthStates.delete(id);
  };
  const samplerOptions = d => ({ magFilter: d.mag, minFilter: d.min, mipmapFilter: d.mip || 'nearest', addressModeU: d.s, addressModeV: d.t, addressModeW: d.r, lodMaxClamp: d.mip ? 32 : 0, maxAnisotropy: d.mag === 'linear' && d.min === 'linear' && d.mip === 'linear' ? d.aniso || 1 : 1, ...(d.compare ? { compare: d.compare } : {}) });
  const constants = new Map();
  const constantSampler = (d) => {
    const key = JSON.stringify(d); let s = constants.get(key);
    if (!s) constants.set(key, s = { id: 'c' + constants.size, linear: d.mag === 'linear' || d.min === 'linear' || d.mip === 'linear', sampler: dev.createSampler(samplerOptions(d)) });
    return s;
  };

  const viewOf = (t, dimension, format, level, layer) => {
    if (t.canvas) return t.current().createView({ format: format || t.format });
    const key = `${dimension}|${format || ''}|${level ?? ''}|${layer ?? ''}`;
    let v = t.views.get(key);
    if (!v) t.views.set(key, v = t.texture.createView({ dimension, ...(format ? { format } : {}), ...(level !== undefined ? { baseMipLevel: level, mipLevelCount: 1 } : {}), ...(layer !== undefined ? { baseArrayLayer: layer, arrayLayerCount: 1 } : {}),
      ...(dimension === '2d' && layer === undefined && t.layers > 1 ? { arrayLayerCount: 1 } : {}), ...(hasStencil(t.format) && level === undefined ? { aspect: 'depth-only' } : {}) }));
    return v;
  };

  // What stands in for a resource the app left unset: WebGPU wants every binding filled.
  const empties = new Map();
  const empty = (dimension, sample, multisampled) => {
    const key = dimension + sample + multisampled; let v = empties.get(key);
    if (!v) {
      const format = { float: 'rgba8unorm', depth: 'depth32float', sint: 'rgba8sint', uint: 'rgba8uint' }[sample];
      const layers = dimension.startsWith('cube') ? 6 : 1;
      const t = dev.createTexture({ size: [1, 1, layers], format, dimension: dimension === '3d' ? '3d' : dimension === '1d' ? '1d' : '2d', sampleCount: multisampled ? 4 : 1, usage: GPUTextureUsage.TEXTURE_BINDING | (multisampled ? GPUTextureUsage.RENDER_ATTACHMENT : 0) });
      empties.set(key, v = t.createView({ dimension }));
    }
    return v;
  };

  // MARK: Bytes set inline, and scratch copies

  const chunkSize = 1 << 20, chunks = []; let chunkAt = 0, chunkUsed = 0;
  const ring = (length) => {
    const need = align(Math.max(length, 16), ringAlign);
    while (chunkAt < chunks.length && chunkUsed + need > chunks[chunkAt].cpu.length) { chunks[chunkAt].used = chunkUsed; chunkAt++; chunkUsed = 0; }
    if (chunkAt === chunks.length) { const size = Math.max(chunkSize, need); chunks.push({ id: 'r' + chunks.length, gpu: dev.createBuffer({ label: 'inline bytes', size, usage: everyUse }), cpu: new Uint8Array(size), used: 0 }); }
    const c = chunks[chunkAt], offset = chunkUsed; chunkUsed += need; c.used = chunkUsed;
    return { chunk: c, offset };
  };
  const flushRing = () => {
    for (let i = 0; i <= chunkAt && i < chunks.length; i++) { const c = chunks[i]; if (c.used) { queue.writeBuffer(c.gpu, 0, c.cpu, 0, align(c.used, 4)); c.used = 0; } }
    chunkAt = 0; chunkUsed = 0;
  };
  const scratches = []; let scratchAt = 0;
  const scratch = (size) => {
    const n = align(size, 256); let i = scratchAt;
    while (i < scratches.length && scratches[i].size < n) i++;
    if (i === scratches.length) scratches.push(Object.assign(dev.createBuffer({ label: 'scratch', size: n, usage: everyUse }), { sid: 's' + scratches.length }));
    const b = scratches[i]; [scratches[i], scratches[scratchAt]] = [scratches[scratchAt], scratches[i]]; scratchAt++; M.stats.scratch++;
    return b;
  };

  // MARK: Pipelines

  const modules = new Map();
  const moduleOf = (code) => { let m = modules.get(code); if (!m) { modules.set(code, m = dev.createShaderModule({ code })); m.getCompilationInfo().then(i => { for (const e of i.messages) if (e.type === 'error') say(`shader line ${e.lineNum}: ${e.message}\n${code.split('\n')[e.lineNum - 1]}`); }); } return m; };
  const textureUse = (st, i) => st.textures[i];
  /// A stage's bind group layout: what its shader reads, by what is bound now where that decides.
  const layoutOf = (stage, st, visibility) => {
    let key = '';
    const loose = new Set();
    for (const b of stage.bindings) if (b.kind === 'texture' && b.sample === 'float' && !b.access) { const t = textureUse(st, b.index); if (t && unfilterable(t.format)) { loose.add(b.index); key += 'u' + b.index; } }
    for (const b of stage.bindings) {
      if (b.kind === 'texture' && b.access) { const t = textureUse(st, b.index); b.format = t ? plain(t.format) : 'rgba8unorm'; key += `f${b.index}${b.format}`; }
      if (loose.size && b.kind === 'sampler') { const s = st.samplers[b.index]; key += s && s.linear ? 'l' : 'n'; }
    }
    stage.layouts ??= new Map();
    let l = stage.layouts.get(key);
    if (!l) {
      const entries = stage.bindings.map(b => {
        const e = { binding: b.binding, visibility };
        if (b.kind === 'buffer') e.buffer = { type: b.uniform ? 'uniform' : b.written ? 'storage' : 'read-only-storage' };
        else if (b.kind === 'texture' && b.access) e.storageTexture = { access: b.access === 'write' ? 'write-only' : 'read-write', format: b.format, viewDimension: b.dimension };
        else if (b.kind === 'texture') e.texture = { sampleType: b.sample === 'float' && (loose.has(b.index) || b.multisampled) ? 'unfilterable-float' : b.sample, viewDimension: b.dimension, multisampled: !!b.multisampled };
        else { const s = b.kind === 'constantSampler' ? constantSampler(b.sampler) : st.samplers[b.index]; e.sampler = { type: b.comparison ? 'comparison' : loose.size && !(s && s.linear) ? 'non-filtering' : 'filtering' }; }
        return e;
      });
      if (stage.usesSystem) entries.push({ binding: 200, visibility, buffer: { type: 'uniform' } });
      let code = stage.wgsl;
      for (const b of stage.bindings) if (b.access) code = code.replaceAll(`FORMAT_${b.index},`, b.format + ',');
      stage.layouts.set(key, l = { key, id: ++layoutCount, layout: dev.createBindGroupLayout({ entries }), code });
    }
    return l;
  };
  let layoutCount = 0;
  const topologies = ['point-list', 'line-list', 'line-strip', 'triangle-list', 'triangle-strip'];

  const renderPipeline = (p, enc, primitive, indexType) => {
    const v = layoutOf(p.vertex, enc.v, V), f = p.fragment ? layoutOf(p.fragment, enc.f, F) : null;
    const points = primitive === 0 && p.vertex.pointEntry && indexType < 0;
    const ds = enc.depthFormat ? depthStates.get(enc.depthState) : null;
    const key = `${primitive}|${primitive === 2 || primitive === 4 ? indexType : ''}|${enc.cull}|${enc.front}|${enc.depthState}|${enc.bias}|${enc.formats}|${v.key}|${f ? f.key : ''}|${points && enc.instances > 1}`;
    let made = p.variants.get(key);
    if (made) return made;
    M.stats.pipelines++;
    const strip = !points && (primitive === 2 || primitive === 4);
    const faces = (s) => s ? { compare: s.compare, failOp: s.fail, depthFailOp: s.depthFail, passOp: s.pass } : {};
    const bias = enc.bias.split(',').map(Number);
    const d = {
      label: p.label || undefined,
      layout: dev.createPipelineLayout({ bindGroupLayouts: f ? [v.layout, f.layout] : [v.layout] }),
      vertex: { module: moduleOf(v.code), entryPoint: points ? p.vertex.pointEntry : p.vertex.entry,
        buffers: p.vertexBuffers.map(b => ({ arrayStride: b.stride, stepMode: points || b.step === 2 ? 'instance' : 'vertex', attributes: b.attributes })) },
      primitive: { topology: points ? 'triangle-strip' : topologies[primitive], cullMode: points ? 'none' : ['none', 'front', 'back'][enc.cull], frontFace: enc.front ? 'ccw' : 'cw', ...(strip && indexType >= 0 ? { stripIndexFormat: indexType ? 'uint32' : 'uint16' } : {}) },
      multisample: { count: enc.samples, alphaToCoverageEnabled: !!p.alphaToCoverage },
    };
    if (f) d.fragment = { module: moduleOf(f.code), entryPoint: p.fragment.entry, targets: enc.colors.map((format, i) => {
      if (!format) return null;
      const c = p.colors[i] || {}, writes = p.fragment.colors.includes(i);
      return { format, writeMask: writes ? c.mask ?? 15 : 0, ...(writes && c.blend ? { blend: c.blend } : {}) };
    }) };
    if (enc.depthFormat) d.depthStencil = { format: enc.depthFormat, ...(enc.depthFormat !== 'stencil8' ? { depthCompare: ds ? ds.compare : 'always', depthWriteEnabled: !!(ds && ds.write) } : {}),
      ...(hasStencil(enc.depthFormat) && ds && ds.front ? { stencilFront: faces(ds.front), stencilBack: faces(ds.back || ds.front), stencilReadMask: ds.readMask, stencilWriteMask: ds.writeMask } : {}),
      ...(primitive >= 3 && !points ? { depthBias: bias[0], depthBiasSlopeScale: bias[1], depthBiasClamp: bias[2] } : {}) };
    made = { pipeline: dev.createRenderPipeline(d), v, f, points };
    p.variants.set(key, made);
    return made;
  };
  const computePipeline = (p, st, group) => {
    const l = layoutOf(p.kernel, st, C), memory = {};
    for (const m of p.kernel.threadgroupMemory || []) memory['group_memory_' + m.index] = Math.max(1, Math.ceil((st.memory?.[m.index] || 0) / m.stride));
    const key = `${l.key}|${group}|${Object.values(memory)}`;
    let made = p.variants.get(key);
    if (!made) {
      M.stats.pipelines++;
      p.variants.set(key, made = { l, pipeline: dev.createComputePipeline({ label: p.label || undefined, layout: dev.createPipelineLayout({ bindGroupLayouts: [l.layout] }),
        compute: { module: moduleOf(l.code), entryPoint: p.kernel.entry, constants: { group_x: group[0], group_y: group[1], group_z: group[2], ...memory } } }) });
    }
    return made;
  };

  // MARK: Bind groups

  const groups = new Map();
  /// The buffer range a binding reads, moved to where WebGPU can bind it if it isn't there.
  const range = (enc, bound, b, blob) => {
    const least = b.size;
    if (!bound) { const r = ring(least); r.chunk.cpu.fill(0, r.offset, r.offset + align(least, 16)); return [r.chunk.id, r.chunk.gpu, r.offset, align(least, 16)]; }
    if (bound.bytes) {
      if (bound.placed && bound.room >= least) return [bound.placed.chunk.id, bound.placed.chunk.gpu, bound.placed.offset, bound.room];
      const room = align(Math.max(least, bound.length), 16), r = ring(room);
      r.chunk.cpu.set(blob.subarray(bound.at, bound.at + bound.length), r.offset);
      if (bound.length < room) r.chunk.cpu.fill(0, r.offset + bound.length, r.offset + room);
      bound.placed = r; bound.room = room;
      return [r.chunk.id, r.chunk.gpu, r.offset, room];
    }
    const buffer = bound.buffer, left = buffer.size - bound.offset, unit = b.uniform ? uniformAlign : storageAlign;
    const shared = enc.compute && !b.written && enc.writes && enc.writes.has(buffer);
    if (bound.offset % unit === 0 && left >= least && !shared) return [buffer.id, buffer.gpu, bound.offset, b.uniform ? align(least, 16) : Math.min(left, limits.maxStorageBufferBindingSize)];
    // A copy, made before the pass (and put back after it when the shader writes).
    const size = Math.max(least, b.uniform ? Math.min(left, least) : left), s = scratch(size), length = Math.min(left, size) & ~3;
    if (bound.offset % 4) say(`a buffer is bound at ${bound.offset}, between two words`);
    enc.before ??= dev.createCommandEncoder();
    if (length > 0) enc.before.copyBufferToBuffer(buffer.gpu, bound.offset & ~3, s, 0, length);
    if (b.written && length > 0) (enc.after ??= []).push([s, buffer.gpu, bound.offset & ~3, length]);
    return [s.sid, s, 0, align(size, 16)];
  };
  const bindGroup = (enc, stage, l, st, blob, system) => {
    let key = l.id + ':'; const entries = [];
    for (const b of stage.bindings) {
      if (b.kind === 'buffer') {
        const [id, buffer, offset, size] = range(enc, st.buffers[b.index], b, blob);
        key += `${id},${offset},${size};`;
        entries.push({ binding: b.binding, resource: { buffer, offset, size } });
      } else if (b.kind === 'texture') {
        const t = st.textures[b.index];
        if (!t || (b.dimension.startsWith('cube') !== t.type?.startsWith('cube') && !t.canvas)) {
          if (b.access) { say(`no texture at ${b.index} for a shader to write`); return null; }
          key += 'e;'; entries.push({ binding: b.binding, resource: empty(b.dimension, b.sample, !!b.multisampled) });
        } else {
          key += t.canvas ? `${t.id}@${t.turn()};` : `${t.id};`;
          entries.push({ binding: b.binding, resource: viewOf(t, b.dimension, b.access && t.format.endsWith('-srgb') ? plain(t.format) : undefined, b.access ? 0 : undefined) });
        }
      } else {
        const s = b.kind === 'constantSampler' ? constantSampler(b.sampler) : st.samplers[b.index] || constantSampler({ mag: 'nearest', min: 'nearest', s: 'clamp-to-edge', t: 'clamp-to-edge', r: 'clamp-to-edge' });
        key += `${s.id};`; entries.push({ binding: b.binding, resource: s.sampler });
      }
    }
    if (stage.usesSystem) {
      const r = ring(32); const view = new DataView(r.chunk.cpu.buffer, r.offset, 32);
      view.setFloat32(0, system.w, true); view.setFloat32(4, system.h, true); view.setUint32(8, system.count, true); view.setUint32(12, system.first, true);
      view.setUint32(16, system.grid[0], true); view.setUint32(20, system.grid[1], true); view.setUint32(24, system.grid[2], true);
      key += `sys${r.chunk.id},${r.offset}`; entries.push({ binding: 200, resource: { buffer: r.chunk.gpu, offset: r.offset, size: 32 } });
    }
    let g = groups.get(key);
    if (!g) {
      if (groups.size > 4000) groups.clear();
      M.stats.bindGroups++;
      groups.set(key, g = dev.createBindGroup({ layout: l.layout, entries }));
    }
    return g;
  };

  // MARK: Mipmaps

  let mipModule; const mipPipelines = new Map(); let mipSampler;
  const mipmaps = (encoder, t) => {
    if (!t || t.levels < 2 || isDepth(t.format)) return;
    mipModule ??= dev.createShaderModule({ code: `@group(0) @binding(0) var t: texture_2d<f32>; @group(0) @binding(1) var s: sampler;
      struct O { @builtin(position) p: vec4f, @location(0) uv: vec2f }
      @vertex fn v(@builtin(vertex_index) i: u32) -> O { let c = vec2f(f32((i << 1u) & 2u), f32(i & 2u)); return O(vec4f(c * vec2f(2, -2) + vec2f(-1, 1), 0, 1), c); }
      @fragment fn f(i: O) -> @location(0) vec4f { return textureSample(t, s, i.uv); }` });
    mipSampler ??= dev.createSampler({ minFilter: 'linear', magFilter: 'linear' });
    let p = mipPipelines.get(t.format);
    if (!p) mipPipelines.set(t.format, p = dev.createRenderPipeline({ layout: 'auto', vertex: { module: mipModule }, fragment: { module: mipModule, targets: [{ format: t.format }] } }));
    for (let layer = 0; layer < t.layers; layer++) for (let level = 1; level < t.levels; level++) {
      const pass = encoder.beginRenderPass({ colorAttachments: [{ view: viewOf(t, '2d', undefined, level, layer), loadOp: 'clear', storeOp: 'store' }] });
      pass.setPipeline(p); pass.setBindGroup(0, dev.createBindGroup({ layout: p.getBindGroupLayout(0), entries: [{ binding: 0, resource: viewOf(t, '2d', undefined, level - 1, layer) }, { binding: 1, resource: mipSampler }] }));
      pass.draw(3); pass.end();
    }
  };

  // MARK: Replaying a command buffer

  const table = () => ({ buffers: [], textures: [], samplers: [] });
  const loads = ['clear', 'load', 'clear'], stores = ['discard', 'store', 'discard', 'store', 'store', 'store'];
  const newBuffer = (id, size) => { const n = align(Math.max(size, 4), 16); const b = { id, size: n, gpu: dev.createBuffer({ label: `buffer ${id}`, size: n, usage: everyUse }) }; buffers.set(id, b); return b; };

  /// `c` holds the operations, `blob` the bytes they name. Returns what to read back.
  M.submit = (c, blob, token) => {
    const work = [], put = (e) => { if (e) work.push(e.finish()); };
    let i = 0, enc = null, pass = null, encoder = null, presented = false, blit = null;
    const end = c.length;
    const finishBlit = () => { if (blit) { put(blit); blit = null; } };
    const state = () => ({ v: table(), f: table(), k: table() });
    const target = (s) => s === 0 ? enc.v : s === 1 ? enc.f : enc.k;
    const finishPass = () => {
      pass.end(); put(enc.before); put(encoder);
      if (enc.after) { const e = dev.createCommandEncoder(); for (const [s, g, o, n] of enc.after) e.copyBufferToBuffer(s, 0, g, o, n); put(e); }
      pass = enc = encoder = null;
    };
    const prepare = (primitive, count, instances, first, base, indexType) => {
      enc.instances = instances;
      const p = pipelines.get(enc.pipeline); if (!p || !p.vertex) return null;
      const made = renderPipeline(p, enc, primitive, indexType);
      const system = { w: enc.viewport[2], h: enc.viewport[3], count: made.points && instances > 1 ? count : 0xffffffff, first: made.points && instances > 1 ? first : 0, grid: [0, 0, 0] };
      const g0 = bindGroup(enc, p.vertex, made.v, enc.v, blob, system), g1 = made.f ? bindGroup(enc, p.fragment, made.f, enc.f, blob, system) : null;
      if (!g0 || (made.f && !g1)) return null;
      if (enc.set !== made.pipeline) { pass.setPipeline(made.pipeline); enc.set = made.pipeline; }
      if (enc.g0 !== g0) { pass.setBindGroup(0, g0); enc.g0 = g0; }
      if (g1 && enc.g1 !== g1) { pass.setBindGroup(1, g1); enc.g1 = g1; }
      p.vertexBuffers.forEach((b, n) => {
        const bound = enc.v.buffers[b.index];
        if (!bound) { const r = ring(256); r.chunk.cpu.fill(0, r.offset, r.offset + 256); pass.setVertexBuffer(n, r.chunk.gpu, r.offset); return; }
        if (bound.bytes) { const [, buffer, offset, size] = range(enc, bound, { size: 16 }, blob); pass.setVertexBuffer(n, buffer, offset, size); } else pass.setVertexBuffer(n, bound.buffer.gpu, bound.offset);
      });
      M.stats.draws++;
      return made;
    };
    while (i < end) {
      switch (c[i++]) {
        case 1: {   // a buffer's bytes: id, whole size, where, blob offset, count
          const id = c[i++], size = c[i++], at = c[i++], from = c[i++], count = c[i++];
          const b = buffers.get(id) || newBuffer(id, size);
          if (count) { queue.writeBuffer(b.gpu, at, blob, from, count); M.stats.uploaded += count; }
          break;
        }
        case 2: {   // a texture's pixels: id, level, slice, x, y, z, w, h, d, bytes a row, blob offset, count
          const t = textures.get(c[i]), level = c[i + 1], slice = c[i + 2], w = c[i + 6], h = c[i + 7], row = c[i + 9], from = c[i + 10], count = c[i + 11];
          if (t) { queue.writeTexture({ texture: t.texture, mipLevel: level, origin: [c[i + 3], c[i + 4], c[i + 5] + slice] }, blob, { offset: from, bytesPerRow: row, rowsPerImage: h }, [w, h, c[i + 8]]); M.stats.uploaded += count; }
          i += 12; break;
        }
        case 10: {   // a render pass
          finishBlit();
          enc = Object.assign(state(), { pipeline: 0, depthState: 0, cull: 0, front: 0, bias: '0,0,0', blend: null, colors: [], samples: 1 });
          const colors = [], n = c[i++];
          let width = 0, height = 0;
          for (let k = 0; k < n; k++) {
            const t = textures.get(c[i]), level = c[i + 1], slice = c[i + 2], load = c[i + 3], store = c[i + 4], clear = { r: c[i + 5], g: c[i + 6], b: c[i + 7], a: c[i + 8] }, r = textures.get(c[i + 9]), rl = c[i + 10], rs = c[i + 11];
            i += 12;
            if (!t) { colors.push(null); enc.colors.push(null); continue; }
            if (t.canvas) presented = true;
            if (r && r.canvas) presented = true;
            const a = { view: t.canvas ? viewOf(t) : viewOf(t, '2d', undefined, level, t.type === '3d' ? undefined : slice), loadOp: loads[load], storeOp: stores[store], clearValue: clear };
            if (t.type === '3d') a.depthSlice = slice;
            if (r) a.resolveTarget = r.canvas ? viewOf(r) : viewOf(r, '2d', undefined, rl, rs);
            colors.push(a); enc.colors.push(t.format); enc.samples = t.samples; width = Math.max(1, t.width >> level); height = Math.max(1, t.height >> level);
          }
          const d = textures.get(c[i]), dl = c[i + 1], ds = c[i + 2], dload = c[i + 3], dstore = c[i + 4], dclear = c[i + 5], sload = c[i + 6], sstore = c[i + 7], sclear = c[i + 8]; i += 9;
          const descriptor = { colorAttachments: colors };
          if (d) {
            enc.depthFormat = d.format; enc.samples = d.samples; if (!width) { width = Math.max(1, d.width >> dl); height = Math.max(1, d.height >> dl); }
            const a = { view: t2d(d, dl, ds) };
            if (d.format !== 'stencil8') Object.assign(a, { depthLoadOp: loads[dload], depthStoreOp: stores[dstore], depthClearValue: Math.min(1, Math.max(0, dclear)) });
            if (hasStencil(d.format)) Object.assign(a, { stencilLoadOp: loads[sload], stencilStoreOp: stores[sstore], stencilClearValue: sclear });
            descriptor.depthStencilAttachment = a;
          }
          enc.formats = enc.colors.join() + '/' + (enc.depthFormat || '') + '/' + enc.samples;
          enc.size = [width, height]; enc.viewport = [0, 0, width, height];
          encoder = dev.createCommandEncoder(); pass = encoder.beginRenderPass(descriptor); M.stats.passes++;
          break;
        }
        case 11: finishBlit(); enc = Object.assign(state(), { pipeline: 0, compute: true }); encoder = dev.createCommandEncoder(); pass = encoder.beginComputePass(); M.stats.passes++; break;
        case 12: if (pass) finishPass(); break;
        case 20: enc.pipeline = c[i++]; break;
        case 21: enc.depthState = c[i++]; break;
        case 22: enc.cull = c[i++]; break;
        case 23: enc.front = c[i++]; break;
        case 24: enc.viewport = [c[i], c[i + 1], c[i + 2], c[i + 3]]; pass.setViewport(c[i], c[i + 1], c[i + 2], c[i + 3], Math.max(0, c[i + 4]), Math.min(1, c[i + 5])); i += 6; break;
        case 25: { const x = Math.min(c[i], enc.size[0]), y = Math.min(c[i + 1], enc.size[1]); pass.setScissorRect(x, y, Math.min(c[i + 2], enc.size[0] - x), Math.min(c[i + 3], enc.size[1] - y)); i += 4; break; }
        case 26: pass.setBlendConstant([c[i], c[i + 1], c[i + 2], c[i + 3]]); i += 4; break;
        case 27: pass.setStencilReference(c[i++]); break;
        case 28: enc.bias = `${Math.round(c[i])},${c[i + 1]},${c[i + 2]}`; i += 3; break;
        case 30: { const s = target(c[i]), at = c[i + 1], b = buffers.get(c[i + 2]); s.buffers[at] = b ? { buffer: b, offset: c[i + 3] } : null; i += 4; break; }
        case 31: { target(c[i]).buffers[c[i + 1]] = { bytes: true, at: c[i + 2], length: c[i + 3] }; i += 4; break; }
        case 32: { target(c[i]).textures[c[i + 1]] = textures.get(c[i + 2]) || null; i += 3; break; }
        case 33: { target(c[i]).samplers[c[i + 1]] = samplers.get(c[i + 2]) || null; i += 3; break; }
        case 34: { (enc.k.memory ??= {})[c[i]] = c[i + 1]; i += 2; break; }   // threadgroup memory
        case 40: {   // draw: primitive, first, count, instances, first instance
          const primitive = c[i], first = c[i + 1], count = c[i + 2], instances = c[i + 3], base = c[i + 4]; i += 5;
          const made = prepare(primitive, count, instances, first, base, -1); if (!made) break;
          if (made.points) { if (instances > 1) pass.draw(4, count * instances, 0, 0); else pass.draw(4, count, 0, first); } else pass.draw(count, instances, first, base);
          break;
        }
        case 41: {   // indexed: primitive, count, type, buffer, offset, instances, base vertex, first instance
          const primitive = c[i], count = c[i + 1], type = c[i + 2], b = buffers.get(c[i + 3]), offset = c[i + 4], instances = c[i + 5], vertex = c[i + 6], base = c[i + 7]; i += 8;
          if (!b || !prepare(primitive, count, instances, 0, base, type)) break;
          pass.setIndexBuffer(b.gpu, type ? 'uint32' : 'uint16', offset); pass.drawIndexed(count, instances, 0, vertex, base);
          break;
        }
        case 42: {   // drawn as a buffer says: primitive, buffer, offset, index type (or -1), index buffer, its offset
          const primitive = c[i], b = buffers.get(c[i + 1]), offset = c[i + 2], type = c[i + 3], ib = buffers.get(c[i + 4]), io = c[i + 5]; i += 6;
          if (!b || !prepare(primitive, 0, 1, 0, 0, type)) break;
          if (type >= 0) { pass.setIndexBuffer(ib.gpu, type ? 'uint32' : 'uint16', io); pass.drawIndexedIndirect(b.gpu, offset); } else pass.drawIndirect(b.gpu, offset);
          break;
        }
        case 50: {   // dispatch: whether it counts threads, the grid, a threadgroup
          const threads = c[i], grid = [c[i + 1], c[i + 2], c[i + 3]], group = [c[i + 4], c[i + 5], c[i + 6]]; i += 7;
          const p = pipelines.get(enc.pipeline); if (!p || !p.kernel) break;
          enc.writes = new Set(); for (const b of p.kernel.bindings) if (b.written && enc.k.buffers[b.index]?.buffer) enc.writes.add(enc.k.buffers[b.index].buffer);
          const made = computePipeline(p, enc.k, group), counts = threads ? grid.map((n, a) => Math.ceil(n / group[a])) : grid;
          const g = bindGroup(enc, p.kernel, made.l, enc.k, blob, { w: 0, h: 0, count: 0, first: 0, grid: threads ? grid : grid.map((n, a) => n * group[a]) });
          if (!g) break;
          for (const t of p.kernel.bindings) if (t.access && enc.k.textures[t.index]?.canvas) presented = true;
          pass.setPipeline(made.pipeline); pass.setBindGroup(0, g); pass.dispatchWorkgroups(...counts); M.stats.draws++;
          break;
        }
        case 60: { const a = buffers.get(c[i]), ao = c[i + 1], b = buffers.get(c[i + 2]), bo = c[i + 3], n = c[i + 4]; i += 5; blit ??= dev.createCommandEncoder(); if (a && b) blit.copyBufferToBuffer(a.gpu, ao, b.gpu, bo, align(n, 4)); break; }
        case 61: blit ??= dev.createCommandEncoder(); mipmaps(blit, textures.get(c[i++])); break;
        case 62: {   // texture to texture: from, slice, level, x, y, z, w, h, d, to, slice, level, x, y, z
          const a = textures.get(c[i]), b = textures.get(c[i + 9]); blit ??= dev.createCommandEncoder();
          if (b && b.canvas) presented = true;
          if (a && b) blit.copyTextureToTexture({ texture: a.canvas ? a.current() : a.texture, mipLevel: c[i + 2], origin: [c[i + 3], c[i + 4], c[i + 5] + c[i + 1]] }, { texture: b.canvas ? b.current() : b.texture, mipLevel: c[i + 11], origin: [c[i + 12], c[i + 13], c[i + 14] + c[i + 10]] }, [c[i + 6], c[i + 7], c[i + 8]]);
          i += 15; break;
        }
        case 63: { const b = buffers.get(c[i]), at = c[i + 1], n = c[i + 2], value = c[i + 3]; i += 4; blit ??= dev.createCommandEncoder();
          if (b) { if (value === 0) blit.clearBuffer(b.gpu, at, align(n, 4)); else { const s = scratch(n); queue.writeBuffer(s, 0, new Uint8Array(align(n, 4)).fill(value)); blit.copyBufferToBuffer(s, 0, b.gpu, at, align(n, 4)); } } break; }
        default: say(`a command it doesn't know (${c[i - 1]} at ${i - 1})`); i = end;
      }
    }
    if (pass) finishPass();
    finishBlit(); flushRing(); scratchAt = 0;
    queue.submit(work); M.submits++;
    if (presented) { M.inflight++; queue.onSubmittedWorkDone().then(() => { M.inflight--; M.presents = (M.presents || 0) + 1; }, () => { M.inflight--; }); }
    if (token) queue.onSubmittedWorkDone().then(() => M.done && M.done(token, true), () => M.done && M.done(token, false));
  };
  const t2d = (d, level, layer) => { const key = `ds${level}|${layer}`; let v = d.views.get(key); if (!v) d.views.set(key, v = d.texture.createView({ dimension: '2d', baseMipLevel: level, mipLevelCount: 1, baseArrayLayer: layer, arrayLayerCount: 1 })); return v; };

  /// Copies a buffer (or a texture's level) back, and hands its bytes to `then`.
  M.read = (kind, id, at, length, level, x, y, w, h, bytes, then) => {
    const encoder = dev.createCommandEncoder(); let out, row = 0;
    if (kind === 0) {
      const b = buffers.get(id); if (!b) return then(new Uint8Array(0));
      const n = Math.min(align(length, 4), b.size - at);
      out = dev.createBuffer({ size: n, usage: GPUBufferUsage.MAP_READ | GPUBufferUsage.COPY_DST }); encoder.copyBufferToBuffer(b.gpu, at, out, 0, n);
    } else {
      const t = textures.get(id); if (!t || !t.texture) return then(new Uint8Array(0));
      row = align(w * bytes, 256);
      out = dev.createBuffer({ size: row * h, usage: GPUBufferUsage.MAP_READ | GPUBufferUsage.COPY_DST });
      encoder.copyTextureToBuffer({ texture: t.texture, mipLevel: level, origin: [x, y, 0] }, { buffer: out, bytesPerRow: row }, [w, h, 1]);
    }
    queue.submit([encoder.finish()]);
    out.mapAsync(GPUMapMode.READ).then(() => {
      const all = new Uint8Array(out.getMappedRange()); let result = all;
      if (kind === 1) { result = new Uint8Array(w * h * bytes); for (let r = 0; r < h; r++) result.set(all.subarray(r * row, r * row + w * bytes), r * w * bytes); } else result = all.slice(0, length);
      out.unmap(); out.destroy(); then(result);
    }, e => { say('reading back: ' + e); then(new Uint8Array(0)); });
  };

  // MARK: Views

  /// A canvas an app draws into, as a texture whose id Swift knows.
  M.canvas = (id, canvas, format, opaque, readable) => {
    const name = formats[format][0], context = canvas.getContext('webgpu'), base = plain(name);
    let usage = GPUTextureUsage.RENDER_ATTACHMENT;
    if (readable) { usage |= GPUTextureUsage.TEXTURE_BINDING | GPUTextureUsage.COPY_SRC | GPUTextureUsage.COPY_DST; if (base !== 'bgra8unorm' || has('bgra8unorm-storage')) usage |= GPUTextureUsage.STORAGE_BINDING; }
    context.configure({ device: dev, format: base, viewFormats: name === base ? [] : [name], usage, alphaMode: opaque ? 'opaque' : 'premultiplied' });
    const t = { id, canvas, context, format: name, type: '2d', samples: 1, layers: 1, levels: 1, width: canvas.width, height: canvas.height, views: new Map(), current: () => context.getCurrentTexture(), turn: () => M.submits };
    textures.set(id, t);
    return t;
  };
  M.message = (el, text) => { el.textContent = ''; const p = document.createElement('p'); p.textContent = text; p.style.cssText = 'margin:0;position:absolute;inset:0;display:grid;place-content:center;padding:16px;text-align:center;font:15px -apple-system,system-ui,sans-serif;color:#8a8a8e'; el.append(p); };
  globalThis.__swiftuiwebMetal = M;
})();
