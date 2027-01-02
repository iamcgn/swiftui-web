// swift-tools-version: 6.2
// swiftui-web: int64
// Integers above 32 bits crossing between Swift and JavaScript in an app built with a 64-bit Int
// (decision 0033), in a debug build, where JavaScriptKit's own checks run. Playwright/wide-int-probe.mjs.
import PackageDescription

let package = Package(
    name: "WideInt",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/swiftwasm/JavaScriptKit.git", from: "0.49.0"),
    ],
    targets: [
        .executableTarget(
            name: "WideInt",
            dependencies: [.product(name: "JavaScriptKit", package: "JavaScriptKit")]
        ),
    ]
)
