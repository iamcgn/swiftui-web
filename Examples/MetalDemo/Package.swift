// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MetalDemo",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(name: "SwiftUIWeb", path: "../.."),
        .package(path: "../../Packages/WebGPUMetal"),
        // Direct dependency so the PackageToJS command plugin (`swift package js`) is available here.
        .package(url: "https://github.com/swiftwasm/JavaScriptKit.git", from: "0.49.0"),
    ],
    targets: [
        // Apple's module names over the WebGPU device, as Shadows would give them to an app.
        .target(name: "Metal", dependencies: [.product(name: "WebGPUMetal", package: "WebGPUMetal")]),
        .target(name: "MetalKit", dependencies: ["Metal", .product(name: "WebGPUMetalKit", package: "WebGPUMetal")]),
        .executableTarget(
            name: "MetalDemo",
            dependencies: [
                .product(name: "SwiftUI", package: "SwiftUIWeb"),
                .product(name: "SwiftUIWebCanvas", package: "SwiftUIWeb"),
                "MetalKit",
                .product(name: "JavaScriptKit", package: "JavaScriptKit"),
            ],
            // SwiftPM builds .metal files only on Apple's platforms; the web build copies them beside
            // the assets, where makeDefaultLibrary() finds them.
            exclude: ["Cubes.metal"],
            // wasm-ld's default 64 KB shadow stack overflows on deep view trees; give the app 4 MB.
            linkerSettings: [.unsafeFlags(["-Xlinker", "-z", "-Xlinker", "stack-size=4194304"], .when(platforms: [.wasi]))]
        ),
    ]
)
