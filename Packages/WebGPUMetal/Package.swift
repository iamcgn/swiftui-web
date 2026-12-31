// swift-tools-version: 6.2
// Metal on WebGPU for wasm (Docs/decisions/0032-metal-on-webgpu.md): a device behind WebMetal's
// protocols that draws with the page's GPU, and `Metal` and `MetalKit` modules that hand it to
// apps. An app takes these in place of Shadows' `Metal` and `MetalKit`, which have no device; the
// two sets can't both be in one app.
import PackageDescription

let web: [SwiftSetting] = [.unsafeFlags(["-disable-cross-import-overlays"], .when(platforms: [.wasi]))]

let package = Package(
    name: "WebGPUMetal",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "Metal", targets: ["Metal"]),
        .library(name: "MetalKit", targets: ["MetalKit"]),
    ],
    dependencies: [
        .package(name: "SwiftUIWeb", path: "../.."),
        .package(path: "../UIKitWeb"),
        .package(path: "../WebGraphics"),
        .package(path: "../MSLCompiler"),
        .package(url: "https://github.com/swiftwasm/JavaScriptKit.git", from: "0.49.0"),
    ],
    targets: [
        .target(name: "WebGPUMetal", dependencies: ["MSLCompiler", .product(name: "WebMetal", package: "SwiftUIWeb"), .product(name: "JavaScriptKit", package: "JavaScriptKit"), .product(name: "WebFoundation", package: "WebGraphics")]),
        .target(name: "Metal", dependencies: ["WebGPUMetal", .product(name: "UIKit", package: "UIKitWeb")]),
        .target(name: "MetalKit", dependencies: ["Metal", .product(name: "UIKit", package: "UIKitWeb")]),
    ]
)
