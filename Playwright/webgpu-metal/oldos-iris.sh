#!/bin/bash
# OldOS's camera iris, the corpus's one MTKView, as the app wrote it: its two classes are cut from
# the app's Camera.swift at a fixed commit into a small app in a work folder, over a camera's
# picture. Nothing of the app is kept here (it has no licence).
#   oldos-iris.sh <work dir> <site dir>
set -e; root=$(cd "$(dirname "$0")/../.." && pwd); commit=7792e45f2c2bf12d9b2112b68b526072794627e2
# The iris sets a display link's targetTimestamp against CACurrentMediaTime(), one clock on iOS and
# two in UIKitWeb, so it would never move. Mended in this checkout only, until UIKitWeb has it.
sed -i.bak 's/link.tick(elapsed: elapsed, now: frameClock)/link.tick(elapsed: elapsed, now: layerMediaTime())/' "$root/Packages/UIKitWeb/Sources/UIKitWebCore/App/UIKitScene.swift" && rm "$root/Packages/UIKitWeb/Sources/UIKitWebCore/App/UIKitScene.swift.bak"
mkdir -p "$1/app/Sources/Iris" "$2"; site=$(cd "$2" && pwd); cd "$1"
[ -d oldos/.git ] || git init -q oldos
git -C oldos fetch -q --depth 1 --filter=blob:none https://github.com/zzanehip/The-OldOS-Project $commit
git -C oldos show "$commit:OldOS/OldOS/Camera.swift" > Camera.swift
images="OldOS/OldOS/Assets.xcassets/Camera Icons/PLCameraClosedIrisSmall-Portrait-Original.imageset"
git -C oldos archive $commit "$images" | tar x -C .
mkdir -p app/Sources/Iris/Assets.xcassets; cp -R "$images" app/Sources/Iris/Assets.xcassets/
python3 -I - <<'P'
import re
text = open('Camera.swift').read().split('\n')
def cut(start):   # a declaration at the file's top level: to the brace that closes it, in the first column
    i = next(n for n, line in enumerate(text) if line.startswith(start)); j = next(n for n in range(i, len(text)) if text[n] == '}')
    return '\n'.join(text[i:j + 1])
app = '''import SwiftUI
import UIKit
import AVFoundation
import MetalKit

final class PreviewView: UIView {
    let session = AVCaptureSession()
    lazy var preview = AVCaptureVideoPreviewLayer(session: session)
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .systemTeal
        preview.videoGravity = .resizeAspectFill
        layer.addSublayer(preview)
        if let camera = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: camera), session.canAddInput(input) { session.addInput(input); session.startRunning() }
    }
    required init?(coder: NSCoder) { super.init(coder: coder) }
    override func layoutSubviews() { super.layoutSubviews(); preview.frame = bounds }
}
struct Preview: UIViewRepresentable {
    func makeUIView(context: Context) -> PreviewView { PreviewView(frame: .zero) }
    func updateUIView(_ view: PreviewView, context: Context) {}
}

@main struct IrisApp: App { var body: some Scene { WindowGroup { Content() } } }
struct Content: View {
    @State private var close = 0
    @State private var open = 0
    @State private var said = "open"
    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Preview()
                OldOSCameraIrisOverlay(closeRequest: close, openRequest: open, startsClosed: false, closeCompletion: { _ in said = "closed" }, openCompletion: { _ in said = "open" })
            }
            HStack { Button("Close") { close += 1 }; Text(said); Button("Open") { open += 1 } }.frame(height: 60)
        }
        .task { while !Task.isCancelled { try? await Task.sleep(nanoseconds: 1_500_000_000); close += 1; try? await Task.sleep(nanoseconds: 1_500_000_000); open += 1 } }
    }
}

'''
iris = cut('private struct OldOSCameraIrisOverlay') + '\n\n' + cut('private final class OldOSCameraIrisUIView') + '\n'
import os
if not os.environ.get('SWIFTUIWEB_WASM_SDK'):   # selectors need the Objective-C runtime's SDK, which exists on a Mac only
    link = 'CADisplayLink(target: self, selector: #selector(displayLinkDidFire(_:)))'
    assert link in iris; iris = iris.replace(link, 'CADisplayLink(target: self) { [unowned self] in displayLinkDidFire($0) }').replace('@objc ', '')
open('app/Sources/Iris/App.swift', 'w').write(app + iris)
P
cat > app/Package.swift <<P
// swift-tools-version: 6.2
import PackageDescription
let package = Package(name: "Iris", platforms: [.macOS(.v14)], dependencies: [
    .package(name: "SwiftUIWeb", path: "$root"), .package(path: "$root/Packages/UIKitWeb"), .package(name: "Shadows", path: "$root/Packages/Shadows"),
    .package(url: "https://github.com/swiftwasm/JavaScriptKit.git", from: "0.49.0"),
], targets: [
    .executableTarget(name: "Iris", dependencies: [.product(name: "MetalKit", package: "Shadows"), .product(name: "SwiftUI", package: "SwiftUIWeb"), .product(name: "SwiftUIWebCanvas", package: "SwiftUIWeb"), .product(name: "AVFoundation", package: "SwiftUIWeb"), .product(name: "UIKit", package: "UIKitWeb")],
        exclude: ["Assets.xcassets"], swiftSettings: [.swiftLanguageMode(.v5)],
        linkerSettings: [.unsafeFlags(["-Xlinker", "-z", "-Xlinker", "stack-size=4194304"], .when(platforms: [.wasi]))]),
])
P
"$root/scripts/build-wasm.sh" "$PWD/app"
SITE_PACKAGE="$PWD/app/.build/wasm/plugins/PackageToJS/outputs/Package" bash "$root/Playwright/webgpu-metal/pack.sh" "$site"
