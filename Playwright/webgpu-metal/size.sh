#!/bin/bash
# What Metal on WebGPU adds to an app: five small apps, built as the site's are, in brotli bytes.
#   size.sh <work dir> <out.txt>
# base: a UIKit view in SwiftUI. nil: it also asks for a Metal device, and gets WebMetal's nil.
# import: it imports the WebGPU modules and never asks. check: the same question to the WebGPU modules. view: it clears an MTKView through WebGPU.
set -e; root=$(cd "$(dirname "$0")/../.." && pwd); mkdir -p "$1"; cd "$1"
app() {   # name, import, the view's body
  mkdir -p "Sources/$1"; cat > "Sources/$1/App.swift" <<A
import SwiftUI
import UIKit
$2
struct Box: UIViewRepresentable {
$3
    func updateUIView(_ view: UIView, context: Context) {}
}
@main struct SizeApp: App { var body: some Scene { WindowGroup { Box().frame(width: 200, height: 200) } } }
A
}
plain='let view = UIView(); view.backgroundColor = .red; return view'
app SizeBase "" "    func makeUIView(context: Context) -> UIView { $plain }"
check='        guard let device = DEVICE, let queue = device.makeCommandQueue() else { let view = UIView(); view.backgroundColor = .red; return view }
        let label = UILabel(); label.text = "\(device.name) \(queue.label ?? "")"; return label'
app SizeNil "import WebMetal" "    func makeUIView(context: Context) -> UIView {
${check/DEVICE/MTLCreateSystemDefaultDevice()}
    }"
app SizeCheck "import WebGPUMetal" "    func makeUIView(context: Context) -> UIView {
${check/DEVICE/_WebGPUDevice.shared}
    }"
app SizeImport "import WebGPUMetalKit" "    func makeUIView(context: Context) -> UIView { $plain }"
app SizeView "import WebGPUMetalKit" "    final class Painter: NSObject, MTKViewDelegate {
        let queue = _WebGPUDevice.shared?.makeCommandQueue()
        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
        func draw(in view: MTKView) {
            guard let buffer = queue?.makeCommandBuffer(), let pass = view.currentRenderPassDescriptor, let drawable = view.currentDrawable else { return }
            buffer.makeRenderCommandEncoder(descriptor: pass)?.endEncoding(); buffer.present(drawable); buffer.commit()
        }
    }
    func makeCoordinator() -> Painter { Painter() }
    func makeUIView(context: Context) -> UIView { let view = MTKView(frame: .zero, device: _WebGPUDevice.shared); view.delegate = context.coordinator; return view }"
{ cat <<P
// swift-tools-version: 6.2
import PackageDescription
let stack: [LinkerSetting] = [.unsafeFlags(["-Xlinker", "-z", "-Xlinker", "stack-size=4194304"], .when(platforms: [.wasi]))]
func app(_ name: String, _ more: [Target.Dependency]) -> Target {
    .executableTarget(name: name, dependencies: [.product(name: "SwiftUI", package: "SwiftUIWeb"), .product(name: "SwiftUIWebCanvas", package: "SwiftUIWeb"), .product(name: "UIKit", package: "UIKitWeb")] + more, linkerSettings: stack)
}
let package = Package(name: "Size", platforms: [.macOS(.v14)], dependencies: [
    .package(name: "SwiftUIWeb", path: "$root"), .package(path: "$root/Packages/UIKitWeb"), .package(path: "$root/Packages/WebGPUMetal"),
    .package(url: "https://github.com/swiftwasm/JavaScriptKit.git", from: "0.49.0"),
], targets: [
    app("SizeBase", []), app("SizeNil", [.product(name: "WebMetal", package: "SwiftUIWeb")]),
    app("SizeImport", [.product(name: "WebGPUMetalKit", package: "WebGPUMetal")]), app("SizeCheck", [.product(name: "WebGPUMetal", package: "WebGPUMetal")]), app("SizeView", [.product(name: "WebGPUMetalKit", package: "WebGPUMetal")]),
])
P
} > Package.swift
: > "$2"
for p in ${SIZE_APPS:-SizeBase SizeNil SizeImport SizeCheck SizeView}; do
  "$root/scripts/build-wasm.sh" "$PWD" --product $p > "$2.$p.log" 2>&1 || { grep "error:" "$2.$p.log" | sort -u | head; continue; }
  node -e 'const z=require("zlib"),f=require("fs"),b=f.readFileSync(process.argv[1]);console.log(process.argv[2],b.length,z.brotliCompressSync(b,{params:{[z.constants.BROTLI_PARAM_QUALITY]:11,[z.constants.BROTLI_PARAM_LGWIN]:24}}).length)' .build/wasm/plugins/PackageToJS/outputs/Package/*.wasm $p | tee -a "$2"
done
