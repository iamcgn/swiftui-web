// Metal drawing on a MapLibre map in the browser (decision 0031), for Playwright/metal-map-probe.mjs.
// A plain blue map at zoom 2 over 0°, 0° carries a custom style layer that draws with Metal, as
// OscarWeather's radar and wind layers do, with shaders written for this demo:
//   - a 128-point square around the map's centre, its corners projected on the CPU with the
//     frame's projection matrix and read by vertex from bytes; its fragment samples a 2 × 2 mask
//     texture with a sampler declared in the shader and colours it from a uniform struct, so the
//     square is red at the top left and bottom right and green at the other two corners;
//   - two white 16-point squares 100 points left and right of the centre, drawn as two instances
//     whose centres come from a buffer bound at an offset.
import SwiftUI
import MapLibre
import WebMetal

@main
struct MetalMapDemoApp: App {
    var body: some Scene {
        WindowGroup { MetalMap().ignoresSafeArea() }
    }
}

struct MetalMap: UIViewRepresentable {
    /// A plain blue style with no sources, as a data URL, so the demo needs no tile server.
    static let styleURL = URL(string: "data:application/json;base64," + Data(#"""
    {"version": 8, "name": "Plain", "sources": {}, "layers": [{"id": "background", "type": "background", "paint": {"background-color": "#0000ff"}}]}
    """#.utf8).base64EncodedString())

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MLNMapView {
        let map = MLNMapView(frame: CGRect(x: 0, y: 0, width: 600, height: 400), styleURL: Self.styleURL)
        map.delegate = context.coordinator
        map.setCenter(CLLocationCoordinate2D(latitude: 0, longitude: 0), zoomLevel: 2, animated: false)
        return map
    }

    func updateUIView(_ uiView: MLNMapView, context: Context) {}

    final class Coordinator: NSObject, MLNMapViewDelegate {
        func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {
            style.addLayer(SquareLayer(identifier: "metal-square"))
        }
    }
}

final class SquareLayer: MLNCustomStyleLayer, @unchecked Sendable {
    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct Paint { float4 marked; float4 unmarked; };
    struct Corner { float4 position [[position]]; float2 uv; };

    vertex Corner square_vertex(uint vid [[vertex_id]], constant float4* corners [[buffer(0)]]) {
        Corner out;
        out.position = corners[vid];
        out.uv = float2(vid & 1, vid >> 1);
        return out;
    }

    fragment half4 square_fragment(Corner in [[stage_in]], constant Paint& paint [[buffer(0)]],
                                   texture2d<float> mask [[texture(0)]]) {
        constexpr sampler exact(filter::nearest, address::clamp_to_edge);
        float marked = mask.sample(exact, in.uv).r;
        return half4(mix(paint.unmarked, paint.marked, marked));
    }

    struct Dots { float2 halfSize; float4 colour; };
    struct Dot { float4 position [[position]]; half4 colour; };

    vertex Dot dot_vertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                          const device float2* centres [[buffer(0)]], constant Dots& dots [[buffer(1)]]) {
        float2 corner = float2(vid & 1, vid >> 1) * 2.0 - 1.0;
        Dot out;
        out.position = float4(centres[iid] + corner * dots.halfSize, 0.5, 1);
        out.colour = half4(dots.colour);
        return out;
    }

    fragment half4 dot_fragment(Dot in [[stage_in]]) { return in.colour; }
    """

    private var square: (any MTLRenderPipelineState)?
    private var dots: (any MTLRenderPipelineState)?
    private var mask: (any MTLTexture)?
    private var centres: (any MTLBuffer)?

    override func didMove(to mapView: MLNMapView) {
        let resource = mapView.backendResource()
        guard let device = resource.device, let view = resource.mtkView,
              let library = try? device.makeLibrary(source: Self.source, options: nil) else { return }
        func pipeline(_ vertex: String, _ fragment: String) -> (any MTLRenderPipelineState)? {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: vertex)
            descriptor.fragmentFunction = library.makeFunction(name: fragment)
            let colour = descriptor.colorAttachments[0]!
            colour.pixelFormat = view.colorPixelFormat
            colour.isBlendingEnabled = true
            colour.sourceRGBBlendFactor = .one
            colour.sourceAlphaBlendFactor = .one
            colour.destinationRGBBlendFactor = .oneMinusSourceAlpha
            colour.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            return try? device.makeRenderPipelineState(descriptor: descriptor)
        }
        square = pipeline("square_vertex", "square_fragment")
        dots = pipeline("dot_vertex", "dot_fragment")
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: 2, height: 2, mipmapped: false)
        mask = device.makeTexture(descriptor: descriptor)
        let pixels: [UInt8] = [255, 0, 0, 255]
        pixels.withUnsafeBytes { mask?.replace(region: MTLRegionMake2D(0, 0, 2, 2), mipmapLevel: 0, withBytes: $0.baseAddress!, bytesPerRow: 2) }
        centres = device.makeBuffer(length: MemoryLayout<SIMD2<Float>>.stride * 3, options: .storageModeShared)
        if square == nil || dots == nil { print("Metal demo: a pipeline didn't build") }
    }

    override func draw(in mapView: MLNMapView, with context: MLNStyleLayerDrawingContext) {
        guard let renderEncoder, let square, let dots, let mask, let centres else { return }
        let worldSize = 512 * pow(2, context.zoomLevel)
        let m = context.projectionMatrix
        func clip(_ x: Double, _ y: Double) -> SIMD4<Float> {
            SIMD4(Float(m.m00 * x + m.m10 * y + m.m30), Float(m.m01 * x + m.m11 * y + m.m31),
                  Float(m.m02 * x + m.m12 * y + m.m32), Float(m.m03 * x + m.m13 * y + m.m33))
        }
        let centre = worldSize / 2
        var corners = [clip(centre - 64, centre - 64), clip(centre + 64, centre - 64), clip(centre - 64, centre + 64), clip(centre + 64, centre + 64)]
        var paint = [SIMD4<Float>(1, 0, 0, 1), SIMD4<Float>(0, 1, 0, 1)]
        renderEncoder.setRenderPipelineState(square)
        renderEncoder.setVertexBytes(&corners, length: MemoryLayout<SIMD4<Float>>.stride * corners.count, index: 0)
        renderEncoder.setFragmentBytes(&paint, length: MemoryLayout<SIMD4<Float>>.stride * paint.count, index: 0)
        renderEncoder.setFragmentTexture(mask, index: 0)
        renderEncoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)

        // The dots' centres in clip space, after a leading entry the buffer is bound past.
        let left = clip(centre - 100, centre), right = clip(centre + 100, centre)
        let points = centres.contents().bindMemory(to: SIMD2<Float>.self, capacity: 3)
        points[0] = SIMD2(9, 9)
        points[1] = SIMD2(left.x / left.w, left.y / left.w)
        points[2] = SIMD2(right.x / right.w, right.y / right.w)
        var dotsParams = (SIMD2<Float>(Float(8 / context.size.width * 2), Float(8 / context.size.height * 2)), SIMD4<Float>(1, 1, 1, 1))
        renderEncoder.setRenderPipelineState(dots)
        renderEncoder.setVertexBuffer(centres, offset: MemoryLayout<SIMD2<Float>>.stride, index: 0)
        renderEncoder.setVertexBytes(&dotsParams, length: 32, index: 1)
        renderEncoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: 2)
    }
}
