// swift-tools-version: 6.2
// An app that calls the page-only stubs of Packages/Shadows (Network's connections and listeners,
// dnssd, LocalAuthentication, Vision, the keychain's user-presence access control), with the
// product lines an app adds for those imports. It builds, runs, and shows each stub's answer
// beside whether the stub wrote its one console warning (Playwright/shadow-stubs-probe.mjs).
import PackageDescription

let package = Package(
    name: "ShadowStubs",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(name: "SwiftUIWeb", path: "../.."),
        .package(name: "Shadows", path: "../../Packages/Shadows"),
        // Direct dependency so the PackageToJS command plugin (`swift package js`) is available here.
        .package(url: "https://github.com/swiftwasm/JavaScriptKit.git", from: "0.49.0"),
    ],
    targets: [
        .executableTarget(
            name: "ShadowStubs",
            dependencies: [
                .product(name: "SwiftUI", package: "SwiftUIWeb"),
                .product(name: "SwiftUIWebCanvas", package: "SwiftUIWeb"),
                .product(name: "Foundation", package: "Shadows", condition: .when(platforms: [.wasi])),
                .product(name: "Network", package: "Shadows", condition: .when(platforms: [.wasi])),
                .product(name: "dnssd", package: "Shadows", condition: .when(platforms: [.wasi])),
                .product(name: "LocalAuthentication", package: "Shadows", condition: .when(platforms: [.wasi])),
                .product(name: "Vision", package: "Shadows", condition: .when(platforms: [.wasi])),
                .product(name: "Security", package: "Shadows", condition: .when(platforms: [.wasi])),
            ],
            // wasm-ld's default 64 KB shadow stack overflows on deep view trees; give the app 4 MB.
            linkerSettings: [.unsafeFlags(["-Xlinker", "-z", "-Xlinker", "stack-size=4194304"], .when(platforms: [.wasi]))]
        ),
    ]
)
