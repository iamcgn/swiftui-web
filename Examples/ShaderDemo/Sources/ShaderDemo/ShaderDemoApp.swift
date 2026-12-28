// SwiftUI's shader effects in the browser (decision 0030), for Playwright/shader-probe.mjs: four
// tiles, each red, or red and green, under one effect. The WebGL painter runs the shaders; with
// ?webgl=2d the tiles draw as they are.
//   Tile 1  colorEffect: recolored blue
//   Tile 2  distortionEffect: mirrored, so green on the left
//   Tile 3  layerEffect: shifted half a tile, so green on the left and clear on the right
//   Tile 4  colorEffect with a function that samples an image: drawn as it is
import SwiftUI

@main
struct ShaderDemoApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

struct ContentView: View {
    var body: some View {
        HStack(spacing: 20) {
            tile("Tile 1") { Color.red }
                .colorEffect(ShaderLibrary.recolor(.color(.blue)))
            tile("Tile 2") { halves }
                .distortionEffect(ShaderLibrary.mirror(.boundingRect), maxSampleOffset: CGSize(width: 120, height: 0))
            tile("Tile 3") { halves }
                .layerEffect(ShaderLibrary.shifted(.float(60)), maxSampleOffset: CGSize(width: 60, height: 0))
            tile("Tile 4") { Color.red }
                .colorEffect(ShaderLibrary.sticker(.image(Image(systemName: "star"))))
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.white)
    }

    private var halves: some View {
        HStack(spacing: 0) { Color.red; Color.green }
    }

    /// A 120-point square the probe finds by its label.
    private func tile(_ label: String, @ViewBuilder content: () -> some View) -> some View {
        Button(action: {}) { content().frame(width: 120, height: 120) }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
    }
}
