// swift-tools-version: 6.2
// Metal shaders to WGSL (Docs/decisions/0032-metal-on-webgpu.md): the Metal Shading Language's
// vertex, fragment and kernel functions as WebGPU shader modules, with what each reads. A typed
// front end of its own, with no dependencies, so it runs in the page (`makeLibrary(source:)`), at
// build time and in plain `swift test`. `mslc` prints what it makes of a file, for the checks.
import PackageDescription

let package = Package(
    name: "MSLCompiler",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "MSLCompiler", targets: ["MSLCompiler"]),
        .executable(name: "mslc", targets: ["mslc"]),
    ],
    targets: [
        .target(name: "MSLCompiler", swiftSettings: [.treatAllWarnings(as: .error)]),
        .executableTarget(name: "mslc", dependencies: ["MSLCompiler"]),
        .testTarget(name: "MSLCompilerTests", dependencies: ["MSLCompiler"]),
    ]
)
