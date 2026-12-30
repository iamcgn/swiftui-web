// swift-tools-version: 6.2
// Core Data on the Objective-C runtime wasm SDK (decision 0023): an app's own entity classes
// with `@NSManaged` properties (Sources/WebCoreData/ManagedAccessors.swift), whose accessors
// only that runtime can add. The runtime SDK ships no XCTest or swift-testing, so the checks
// are an executable that stops with the failures; scripts/objc-sdk/runtime-checks.sh builds it
// with the SDK and runs it on WasmKit, as swift-objc-wasm runs its end-to-end packages.
import PackageDescription

let package = Package(
    name: "CoreDataAccessors",
    dependencies: [.package(path: "../../.."), .package(path: "../../../Packages/WebGraphics")],
    targets: [
        .executableTarget(
            name: "CoreDataAccessors",
            dependencies: [.product(name: "WebCoreData", package: "swiftui-web"), .product(name: "WebCombine", package: "WebGraphics")],
            exclude: ["People.xcdatamodeld"],
            swiftSettings: [
                // `@NSManaged` is `@objc`, which the compiler otherwise refuses in a file that does
                // not import Foundation (as swift-objc-wasm's end-to-end packages build).
                .unsafeFlags(["-Xfrontend", "-disable-objc-attr-requires-foundation-module"]),
            ],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-z", "-Xlinker", "stack-size=4194304"], .when(platforms: [.wasi]))],
            plugins: [.plugin(name: "CoreDataModel", package: "swiftui-web")]
        ),
    ]
)
