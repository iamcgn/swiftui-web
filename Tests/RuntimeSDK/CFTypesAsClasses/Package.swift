// swift-tools-version: 6.2
// Core Foundation's string and dictionary types as classes on the Objective-C runtime wasm SDK
// (Packages/WebGraphics/Sources/WebFoundation/CoreFoundation.swift): a `kSec…` constant goes
// where an `AnyObject` is asked for, a dictionary of any key type bridges `as CFDictionary`, and
// the keychain, tag and error functions read them back, as SwiftKeychainWrapper and EhPanda use
// them. The runtime SDK ships no XCTest or swift-testing, so the checks are an executable that
// stops with the failures; scripts/objc-sdk/runtime-checks.sh builds it with the SDK and runs it
// on WasmKit.
import PackageDescription

let package = Package(
    name: "CFTypesAsClasses",
    dependencies: [.package(name: "Shadows", path: "../../../Packages/Shadows")],
    targets: [
        .executableTarget(
            name: "CFTypesAsClasses",
            dependencies: [
                .product(name: "Foundation", package: "Shadows"),
                .product(name: "Security", package: "Shadows"),
                .product(name: "MobileCoreServices", package: "Shadows"),
            ],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-z", "-Xlinker", "stack-size=4194304"], .when(platforms: [.wasi]))]
        ),
    ]
)
