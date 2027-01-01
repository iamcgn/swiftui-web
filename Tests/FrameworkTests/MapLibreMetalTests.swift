// Metal on WebGL2 (decision 0031), as MapLibre's custom style layers draw with it: the map's
// backend resource names the WebGL2 device, and a frame records each draw with what it reads
// resolved for the page — the programs, textures with their sampler settings, uniforms read out of
// the bytes — sending a context only what it hasn't had at its current revision. The shaders here
// are written for these tests. simd's matrices still come through Metal, as Apple's re-exports simd.
#if os(WASI)
import Testing
import MapLibre
import WebMetal

private let source = """
struct Paint { float4 colour; float2 centre; float radius; };
struct Out { float4 position [[position]]; float2 uv; };
vertex Out spot_vertex(uint vid [[vertex_id]], constant float4* corners [[buffer(0)]]) {
    Out out;
    out.position = corners[vid];
    out.uv = float2(vid & 1, vid >> 1);
    return out;
}
fragment half4 spot_fragment(Out in [[stage_in]], constant Paint& paint [[buffer(0)]], texture2d<float> mask [[texture(0)]]) {
    constexpr sampler exact(filter::nearest);
    float m = mask.sample(exact, in.uv).r;
    return half4(paint.colour * m * step(distance(in.uv, paint.centre), paint.radius));
}
kernel void blur(uint2 gid [[thread_position_in_grid]]) {}
"""

private func json(_ text: String) -> [String: Any] {
    guard let data = text.data(using: .utf8), let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return [:] }
    return object
}

private func number(_ value: Any?) -> Double? { (value as? Double) ?? (value as? Int).map(Double.init) }

@Suite @MainActor struct MapLibreMetalTests {
    @Test func theBackendResourceNamesTheWebGLDevice() {
        let mapView = MLNMapView(frame: CGRect(x: 0, y: 0, width: 300, height: 200))
        let resource = mapView.backendResource()
        #expect(resource.device === _WebGLDevice.shared)
        #expect(resource.mtkView.colorPixelFormat == .bgra8Unorm && resource.mtkView.sampleCount == 1)
        #expect(MLNCustomStyleLayer(identifier: "radar").renderEncoder == nil)
        let planeToClip = simd_double3x3(columns: (SIMD3(1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, 0, 1)))
        #expect(planeToClip.columns.0.x == 1)
    }

    @Test func aLibraryFromSourceHasItsRenderFunctionsAndNoKernels() throws {
        let device = _WebGLDevice()
        let library = try device.makeLibrary(source: source, options: nil)
        #expect(library.functionNames == ["spot_vertex", "spot_fragment"])
        #expect(library.makeFunction(name: "spot_vertex")?.functionType == .vertex)
        #expect(library.makeFunction(name: "blur") == nil)
        #expect(throws: (any Error).self) { try device.makeLibrary(source: "kernel void k() {}", options: nil) }
    }

    @Test func aFrameRecordsDrawsWithWhatTheyReadResolved() throws {
        let device = _WebGLDevice()
        let library = try device.makeLibrary(source: source, options: nil)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "spot_vertex")
        descriptor.fragmentFunction = library.makeFunction(name: "spot_fragment")
        descriptor.colorAttachments[0].isBlendingEnabled = true
        descriptor.colorAttachments[0].destinationRGBBlendFactor = .oneMinusSourceAlpha
        let pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        let mask = try #require(device.makeTexture(descriptor: .texture2DDescriptor(pixelFormat: .r8Unorm, width: 2, height: 2, mipmapped: false)))
        let pixels: [UInt8] = [255, 0, 0, 255]
        pixels.withUnsafeBytes { mask.replace(region: MTLRegionMake2D(0, 0, 2, 2), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: 2) }

        func frame() throws -> [String: Any] {
            device._beginFrame(context: "map", width: 600, height: 400)
            let buffer = try #require(device.makeCommandQueue()?.makeCommandBuffer())
            let encoder = try #require(buffer.makeRenderCommandEncoder(descriptor: MTLRenderPassDescriptor()))
            var corners: [SIMD4<Float>] = [SIMD4(-1, 1, 0, 1), SIMD4(1, 1, 0, 1), SIMD4(-1, -1, 0, 1), SIMD4(1, -1, 0, 1)]
            // float4 colour, float2 centre at 16, float radius at 24, as Metal lays the struct out.
            var paint: (SIMD4<Float>, SIMD2<Float>, Float, Float) = (SIMD4(1, 0.5, 0, 1), SIMD2(0.5, 0.5), 0.25, 0)
            encoder.setRenderPipelineState(pipeline)
            encoder.setVertexBytes(&corners, length: 64, index: 0)
            encoder.setFragmentBytes(&paint, length: 32, index: 0)
            encoder.setFragmentTexture(mask, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            encoder.endEncoding()
            buffer.commit()
            return json(device._endFrame())
        }

        let first = try frame()
        let programs = try #require(first["programs"] as? [[String: Any]])
        #expect(programs.count == 1)
        #expect((programs.first?["vs"] as? String)?.contains("gl_VertexID") == true)
        let textures = try #require(first["textures"] as? [[String: Any]])
        #expect(textures.count == 1 && textures.first?["f"] as? String == "r8" && number(textures.first?["w"]) == 2)
        let draws = try #require(first["draws"] as? [[String: Any]])
        let draw = try #require(draws.first)
        #expect(number(draw["prim"]) == 5 && number(draw["count"]) == 4 && number(draw["inst"]) == 1)
        #expect((draw["mask"] as? [Any])?.count == 4, "\(String(describing: draw["mask"]))")
        #expect(number(draw["cull"]) == 0 && number(draw["front"]) == 0x0900, "\(String(describing: draw["cull"])) \(String(describing: draw["front"]))")
        // One-minus-source-alpha (0x0303) as the colour's destination factor.
        #expect((draw["blend"] as? [Any])?.compactMap(number) == [1, 0x0303, 1, 0, 0x8006, 0x8006])
        let uniforms = try #require(draw["uni"] as? [[String: Any]])
        let radius = uniforms.first { $0["n"] as? String == "_mtl_fu0.radius" }
        #expect((radius?["v"] as? [Any])?.compactMap(number) == [0.25])
        let colour = uniforms.first { $0["n"] as? String == "_mtl_fu0.colour" }
        #expect((colour?["v"] as? [Any])?.compactMap(number) == [1, 0.5, 0, 1])
        let data = try #require(draw["data"] as? [[String: Any]])
        #expect(data.first?["u"] as? String == "_mtl_vb0" && (data.first?["d"] as? String)?.isEmpty == false)
        let texture = try #require((draw["tex"] as? [[String: Any]])?.first)
        // Nearest filtering, clamped to the edge, in WebGL's numbers.
        #expect((texture["p"] as? [Any])?.compactMap(number) == [0x2600, 0x2600, 0x812F, 0x812F])

        // The context has the program and texture now: the next frame sends only draws.
        let second = try frame()
        #expect((second["programs"] as? [Any])?.isEmpty == true && (second["textures"] as? [Any])?.isEmpty == true)
        #expect((second["draws"] as? [Any])?.count == 1)
        // A changed texture goes again; a fresh context gets everything.
        pixels.withUnsafeBytes { mask.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: 1) }
        #expect((try frame()["textures"] as? [Any])?.count == 1)
        device._resetContext("map")
        let fresh = try frame()
        #expect((fresh["programs"] as? [Any])?.count == 1 && (fresh["textures"] as? [Any])?.count == 1)
    }

    // #1535: a blit's generateMipmaps averages float formats too, as Metal does (native Metal on
    // macOS gives 5 for the level below 2, 4, 6 and 8 in r16Float).
    @Test func mipmapsAverageEveryFormat() throws {
      for format in [MTLPixelFormat.r8Unorm, .r16Float, .r32Float] {
        let device = _WebGLDevice()
        let texture = try #require(device.makeTexture(descriptor: .texture2DDescriptor(pixelFormat: format, width: 2, height: 2, mipmapped: true)))
        #expect(texture.mipmapLevelCount == 2)
        let values: [Float] = [2, 4, 6, 8]
        func bytes(_ value: Float) -> [UInt8] {
            switch format {
            case .r16Float: let bits = Float16(value).bitPattern; return [UInt8(bits & 0xff), UInt8(bits >> 8)]
            case .r32Float: let bits = value.bitPattern; return (0..<4).map { UInt8(truncatingIfNeeded: bits >> (8 * UInt32($0))) }
            default: return [UInt8(value)]
            }
        }
        let level0 = values.flatMap(bytes)
        let row = level0.count / 2
        level0.withUnsafeBytes { texture.replace(region: MTLRegionMake2D(0, 0, 2, 2), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: row) }
        let buffer = try #require(device.makeCommandQueue()?.makeCommandBuffer())
        let blit = try #require(buffer.makeBlitCommandEncoder())
        blit.generateMipmaps(for: texture)
        blit.endEncoding()
        buffer.commit()
        buffer.waitUntilCompleted()
        var level1 = [UInt8](repeating: 0, count: row / 2)
        level1.withUnsafeMutableBytes { texture.getBytes($0.baseAddress!, bytesPerRow: row / 2, from: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 1) }
        #expect(level1 == bytes(5), "\(format)")
      }
    }

    // The frame's JSON is written straight from the recorded values: every kind they hold reads
    // back, strings keep their escapes, and a number JSON can't hold goes as null.
    @Test func theFrameTextReadsBackAsJSON() throws {
        let value: [String: Any] = ["s": "a \"quoted\" line\n\tand \\ \u{1}", "i": 7, "d": 0.25, "big": 1e20, "nan": Double.nan,
                                    "b": true, "ints": [1, 2, 3], "doubles": [0.5, -1.0], "nested": [["k": "v"], ["k": [Double.infinity]]]]
        let text = _WebGLJSON.text(value)
        let back = json(text)
        #expect(back["s"] as? String == "a \"quoted\" line\n\tand \\ \u{1}")
        func number(_ value: Any?) -> Double? { (value as? Int).map(Double.init) ?? value as? Double }
        #expect(number(back["i"]) == 7 && number(back["d"]) == 0.25 && number(back["big"]) == 1e20)
        #expect(back["nan"] is NSNull && (back["b"] as? Bool) == true)
        #expect((back["ints"] as? [Any])?.compactMap(number) == [1, 2, 3])
        #expect((back["doubles"] as? [Any])?.compactMap(number) == [0.5, -1.0])
        let nested = try #require(back["nested"] as? [[String: Any]])
        #expect(nested.first?["k"] as? String == "v" && (nested.last?["k"] as? [Any])?.first is NSNull)
    }

    // A busy map's frame: a thousand draws, each with its own bytes and uniforms, read back whole
    // and in order. Each draw is written as JSON text as it's encoded, with no dictionaries.
    @Test func aThousandDrawsMakeOneFrame() throws {
        let device = _WebGLDevice()
        let library = try device.makeLibrary(source: source, options: nil)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "spot_vertex")
        descriptor.fragmentFunction = library.makeFunction(name: "spot_fragment")
        let pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        let mask = try #require(device.makeTexture(descriptor: .texture2DDescriptor(pixelFormat: .r8Unorm, width: 1, height: 1, mipmapped: false)))
        let started = ContinuousClock.now
        device._beginFrame(context: "busy", width: 600, height: 400)
        let buffer = try #require(device.makeCommandQueue()?.makeCommandBuffer())
        let encoder = try #require(buffer.makeRenderCommandEncoder(descriptor: MTLRenderPassDescriptor()))
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentTexture(mask, index: 0)
        for i in 0..<1000 {
            var corners: [SIMD4<Float>] = [SIMD4(-1, 1, 0, 1), SIMD4(1, 1, 0, 1), SIMD4(-1, -1, 0, 1), SIMD4(1, -1, 0, 1)]
            var paint: (SIMD4<Float>, SIMD2<Float>, Float, Float) = (SIMD4(1, 0.5, 0, 1), SIMD2(0.5, 0.5), Float(i) / 1000, 0)
            encoder.setVertexBytes(&corners, length: 64, index: 0)
            encoder.setFragmentBytes(&paint, length: 32, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
        }
        encoder.endEncoding()
        buffer.commit()
        let text = device._endFrame()
        let elapsed = ContinuousClock.now - started
        print("a thousand draws: \(elapsed), \(text.utf8.count) bytes")
        let draws = try #require(json(text)["draws"] as? [[String: Any]])
        #expect(draws.count == 1000)
        let radii: [Double] = draws.compactMap { draw in
            let uniforms = draw["uni"] as? [[String: Any]] ?? []
            guard let radius = uniforms.first(where: { $0["n"] as? String == "_mtl_fu0.radius" }), let values = radius["v"] as? [Any] else { return nil }
            return values.first.flatMap(number)
        }
        #expect(radii.count == 1000, "\(String(describing: draws.first?["uni"]))")
        #expect(radii.first == 0 && abs((radii.last ?? 0) - 0.999) < 1e-6, "\(radii.prefix(3)) \(radii.suffix(3))")
    }

    // A frame's buffers go as base64 written through pointers: the same text as Foundation's,
    // for every length's padding, and the comparison that says a buffer changed.
    @Test func buffersGoAsFoundationsBase64() {
        for count in [0, 1, 2, 3, 4, 5, 63, 64, 1000] {
            let bytes = (0..<count).map { UInt8(truncatingIfNeeded: $0 &* 37 &+ 11) }
            let ours = bytes.withUnsafeBytes { _WebGLBase64.encode($0) }
            #expect(ours == Data(bytes).base64EncodedString(), "\(count) bytes")
            var other = bytes
            #expect(bytes.withUnsafeBytes { a in other.withUnsafeBytes { b in _WebGLBase64.equal(a, b) } })
            if count > 0 {
                other[count - 1] ^= 1
                #expect(!bytes.withUnsafeBytes { a in other.withUnsafeBytes { b in _WebGLBase64.equal(a, b) } }, "\(count) bytes")
            }
        }
    }

    // A buffer the app rewrites goes again, and one it left alone doesn't.
    @Test func aRewrittenBufferGoesAgain() throws {
        let device = _WebGLDevice()
        let library = try device.makeLibrary(source: source, options: nil)
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.vertexFunction = library.makeFunction(name: "spot_vertex")
        descriptor.fragmentFunction = library.makeFunction(name: "spot_fragment")
        let pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        let corners = try #require(device.makeBuffer(length: 64, options: []))
        func frame() throws -> [String: Any] {
            device._beginFrame(context: "buffers", width: 10, height: 10)
            let buffer = try #require(device.makeCommandQueue()?.makeCommandBuffer())
            let encoder = try #require(buffer.makeRenderCommandEncoder(descriptor: MTLRenderPassDescriptor()))
            encoder.setRenderPipelineState(pipeline)
            encoder.setVertexBuffer(corners, offset: 0, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            encoder.endEncoding()
            buffer.commit()
            return json(device._endFrame())
        }
        let first = try #require(try frame()["buffers"] as? [[String: Any]])
        #expect(first.count == 1 && first.first?["d"] as? String == Data(count: 64).base64EncodedString())
        #expect((try frame()["buffers"] as? [Any])?.isEmpty == true)
        corners.contents().storeBytes(of: 1, toByteOffset: 60, as: UInt8.self)
        let third = try #require(try frame()["buffers"] as? [[String: Any]])
        var expected = [UInt8](repeating: 0, count: 64); expected[60] = 1
        #expect(third.first?["d"] as? String == Data(expected).base64EncodedString())
    }

    @Test func drawsOutsideAFrameAreDropped() throws {
        let device = _WebGLDevice()
        let buffer = try #require(device.makeCommandQueue()?.makeCommandBuffer())
        let encoder = try #require(buffer.makeRenderCommandEncoder(descriptor: MTLRenderPassDescriptor()))
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        #expect(device._endFrame() == "")
    }
}
#endif
