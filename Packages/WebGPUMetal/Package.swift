// swift-tools-version: 6.2
// Metal on WebGPU for wasm (Docs/decisions/0032-metal-on-webgpu.md): a device behind WebMetal's
// protocols that draws with the page's GPU, with the layer and the MetalKit view that show it.
// Modules named `Metal` and `MetalKit` hand these to apps (Examples/MetalDemo has a pair).
import PackageDescription

let web: [SwiftSetting] = [.unsafeFlags(["-disable-cross-import-overlays"], .when(platforms: [.wasi]))]

let package = Package(
    name: "WebGPUMetal",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "WebGPUMetal", targets: ["WebGPUMetal"]),
        .library(name: "WebGPUMetalKit", targets: ["WebGPUMetalKit"]),
    ],
    dependencies: [
        .package(name: "SwiftUIWeb", path: "../.."),
        .package(path: "../UIKitWeb"),
        .package(path: "../WebGraphics"),
        .package(path: "../MSLCompiler"),
        .package(url: "https://github.com/swiftwasm/JavaScriptKit.git", from: "0.49.0"),
    ],
    targets: [
        .target(name: "WebGPUMetal", dependencies: ["MSLCompiler", .product(name: "WebMetal", package: "SwiftUIWeb"), .product(name: "JavaScriptKit", package: "JavaScriptKit"), .product(name: "WebFoundation", package: "WebGraphics"), .product(name: "UIKit", package: "UIKitWeb")]),
        .target(name: "WebGPUMetalKit", dependencies: ["WebGPUMetal", .product(name: "UIKit", package: "UIKitWeb")]),
    ]
)
