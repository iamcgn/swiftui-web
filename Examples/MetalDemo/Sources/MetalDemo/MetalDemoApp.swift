// Metal drawing in MTKViews in the browser (decision 0032): ordinary MetalKit code and shaders,
// written for this demo. The page's address picks what opens: `?scene=cubes`, `particles`,
// `fractal`, `glow` or `swarm`; `count=` how many; `gpu=webgl` draws `swarm` with the WebGL2
// device instead, for comparing the two. `over` draws the scene see-through over orange.
import SwiftUI
import MetalKit
import JavaScriptKit

@main
struct MetalDemoApp: App {
    // Light only: the controls sit on a white panel over every scene.
    var body: some Scene { WindowGroup { ContentView().preferredColorScheme(.light) } }
}

enum Options {
    static func value(_ name: String) -> String? {
        guard let search = JSObject.global.location.object?.search.string else { return nil }
        for pair in search.dropFirst().split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1)
            if parts.first.map(String.init) == name { return parts.count > 1 ? String(parts[1]) : "" }
        }
        return nil
    }
    static var count: Int? { value("count").flatMap { Int($0) } }
    static var isSeeThrough: Bool { value("over") != nil }
    static var usesWebGL: Bool { value("gpu") == "webgl" }
}

enum Demo: String, CaseIterable, Identifiable {
    case cubes, particles, fractal, glow, swarm
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var detail: String {
        switch self {
        case .cubes: return "512 lit, textured cubes with a depth buffer and 4x multisampling"
        case .particles: return "A compute shader moves \((Options.count ?? 100_000).formatted()) particles, drawn as points"
        case .fractal: return "A compute shader writes the view's own texture"
        case .glow: return "Drawn to a texture, blurred by two compute passes, then put together"
        case .swarm: return "\((Options.count ?? 2000).formatted()) draw calls, each with its own bytes"
        }
    }
}

struct ContentView: View {
    @State private var demo = Demo(rawValue: Options.value("scene") ?? "") ?? .cubes
    var body: some View {
        ZStack(alignment: .bottom) {
            if let device = Self.device {
                if Options.isSeeThrough { Color.orange.ignoresSafeArea() }
                MetalView(demo: demo, device: device).id(demo).ignoresSafeArea()
            } else {
                VStack(spacing: 8) {
                    Text("Metal can't draw here").font(.headline)
                    Text(_metalUnavailableReason).font(.subheadline).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if Options.value("bare") == nil {
                VStack(spacing: 10) {
                    Text(demo.detail).font(.footnote).multilineTextAlignment(.center)
                    Picker("Scene", selection: $demo) {
                        ForEach(Demo.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
                .padding(10)
                .background(.white.opacity(0.85), in: RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal, 8)
                .padding(.bottom, 12)
            }
        }
    }

    static let device: (any MTLDevice)? = Options.usesWebGL ? _WebGLDevice.shared : MTLCreateSystemDefaultDevice()
}

struct MetalView: UIViewRepresentable {
    let demo: Demo
    let device: any MTLDevice

    func makeCoordinator() -> Renderer {
        do {
            switch demo {
            case .cubes: return try Cubes(device)
            case .particles: return try Particles(device)
            case .fractal: return try Fractal(device)
            case .glow: return try Glow(device)
            case .swarm: return try Swarm(device)
            }
        } catch {
            print("Metal demo: \(demo) didn't start: \(error)")
            JSObject.global.__metalDemoTrouble = .string("\(demo.title) didn't start: \(error)")   // index.html shows it
            return Renderer(device)
        }
    }

    func makeUIView(context: Context) -> MTKView {
        if Options.value("check") == "completion" { CompletionCheck.offer(device) }
        let view = MTKView(frame: .zero, device: device)
        context.coordinator.prepare(view)
        if Options.isSeeThrough {
            view.isOpaque = false
            view.clearColor.alpha = 0
        }
        view.delegate = context.coordinator
        return view
    }
    func updateUIView(_ uiView: MTKView, context: Context) {}
}
