// swift-tools-version: 6.2
import PackageDescription

// WebGraphics: the graphics substrate SwiftUIWeb and UIKitWeb share (decision 0014): geometry
// (CoreGraphics types on wasm), paths, the display list and its encoder, text measuring and the
// measured font tables, asset catalogs, the value types hosts exchange with a scene (semantics,
// text input, keys), and the hosts themselves over the `HostedScene` protocol. No runtime.
//
// Module layout:
//   WebFoundation        Foundation for the substrate: Foundation itself, or FoundationEssentials
//                        plus the wasm stand-ins for its heaviest value types (decision 0017)
//   WebDecimalDivision   FoundationEssentials' `Decimal /` for WebFoundation's operator
//   WebFoundationFormats list, duration and date-components formatting; `import Foundation` only
//   WebDecimalFormats    `Decimal`'s formatting; `import Foundation` with the DecimalFormatting trait
//   WebGraphics          geometry, display list, paths, text engine protocol, HostedScene
//   WebGraphicsCanvas    wasm-only Canvas2D painter, canvas host, semantics overlay, text input
//   WebGraphicsNative    macOS CoreText engine, CoreGraphics painter, AppKit host
//   WebGraphicsHeadless  recorded text metrics and the asset manifest reader for tests
//   WebGraphicsCairo     the Cairo painter for Linux (and anywhere cairo is installed; pf-linux)
//   WebSIMD              simd's vector names and functions; the `simd` shadow re-exports it on wasm
let package = Package(
    name: "WebGraphics",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "WebFoundation", targets: ["WebFoundation"]),
        .library(name: "WebFoundationFormats", targets: ["WebFoundationFormats"]),
        .library(name: "WebPNG", targets: ["WebPNG"]),
        .library(name: "WebDecimalFormats", targets: ["WebDecimalFormats"]),
        .library(name: "WebCombine", targets: ["WebCombine"]),
        .library(name: "WebGraphics", targets: ["WebGraphics"]),
        .library(name: "WebCGFloat", targets: ["WebCGFloat"]),
        .library(name: "WebImageIO", targets: ["WebImageIO"]),
        .library(name: "WebImageDestination", targets: ["WebImageDestination"]),
        .library(name: "WebCoreImage", targets: ["WebCoreImage"]),
        .library(name: "WebSIMD", targets: ["WebSIMD"]),
        .library(name: "WebXCTest", targets: ["WebXCTest"]),
        .library(name: "WebGraphicsCanvas", targets: ["WebGraphicsCanvas"]),
        .library(name: "WebGraphicsNative", targets: ["WebGraphicsNative"]),
        .library(name: "WebGraphicsHeadless", targets: ["WebGraphicsHeadless"]),
        .library(name: "WebGraphicsCairo", targets: ["WebGraphicsCairo"]),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftwasm/JavaScriptKit.git", from: "0.49.0"),
    ],
    targets: [
        .target(
            name: "WebFoundation",
            dependencies: ["WebDecimalDivision", "WebNSRange", .target(name: "WebObjCBlocks", condition: .when(platforms: [.wasi])),
                           .target(name: "SwiftFoundation", condition: .when(platforms: [.wasi]))],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // `NSObject`, `NSObjectProtocol`, `Selector` and `NSKeyValueChangeKey` on wasm without the
        // Objective-C runtime, which WebFoundation re-exports. The module's name is one the compiler
        // takes an `NSObject` from as the superclass of a `Sendable` class (decision 0017).
        .target(
            name: "SwiftFoundation",
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // The trampolines of `imp_implementationWithBlock` with the Objective-C runtime on wasm
        // (WebFoundation's BlockImplementations.swift); C, as a trampoline's type is a C function's.
        .target(name: "WebObjCBlocks"),
        // FoundationEssentials' `Decimal /` under a name WebFoundation's own `Decimal /` calls,
        // emitted into the app that divides (decision 0006, 2026-11-15).
        .target(
            name: "WebDecimalDivision",
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // PNG pixels and raw DEFLATE, with no dependencies: UIKitWebCore draws PNGs into caller
        // memory with them, and linking WebFoundationFormats for that added 0.8 MB (brotli) to
        // every app (Counter, #1568).
        .target(
            name: "WebPNG",
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // Code 128's code sets and modules, with no dependencies: Core Image's barcode generator
        // draws them, and linking WebFoundationFormats for that put 0.85 MB (brotli) back into
        // every app (Counter, #1577).
        .target(
            name: "WebBarcodes",
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // Foundation's less used formatting, calendar search and XMLParser on wasm, re-exported by
        // `import Foundation` only (Packages/Shadows), so an app that never uses them does not ship them.
        .target(
            name: "WebFoundationFormats",
            dependencies: ["WebFoundation", "WebPNG", "WebBarcodes"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // `Decimal.FormatStyle` on wasm. Naming `Decimal` links Foundation's Decimal (3.4 MB), so
        // `import Foundation` re-exports this only for an app that enables Shadows' DecimalFormatting
        // trait, which Tools/Traits/traits.py asks of an app that names Decimal (decision 0024).
        .target(
            name: "WebDecimalFormats",
            dependencies: ["WebFoundation"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // Combine without Combine (decision 0021): the ObservableObject family, the publishers
        // and operators SwiftUI and `import Combine` on wasm are built on.
        .target(
            name: "WebCombine",
            dependencies: ["WebFoundation"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // CGFloat as its own type on wasm (decision 0027), in a module of its own with nothing
        // below it, so the Objective-C runtime SDK's compiler can find it by name (patch 0010)
        // for SE-0307's Double conversions and for importing C's `CGFloat`.
        .target(
            name: "WebCGFloat",
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "WebGraphics",
            dependencies: ["WebFoundation", "WebCGFloat", "WebCGGeometry"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // ImageIO's image sources on wasm (the `ImageIO` shadow re-exports it, Packages/Shadows):
        // a module of its own, so the shadow brings its names and none of WebGraphics's.
        .target(
            name: "WebImageIO",
            dependencies: ["WebFoundation", "WebGraphics"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // ImageIO's image destinations on wasm, which the `ImageIO` shadow re-exports (AVFoundation
        // only with SwiftUIWeb's ImageWriting trait, to keep its apps small). Apart from WebImageIO, which every
        // app links, because a destination writes into Foundation's NSMutableData
        // (WebFoundationFormats).
        .target(
            name: "WebImageDestination",
            dependencies: ["WebFoundation", "WebFoundationFormats", "WebGraphics", "WebImageIO"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // Core Image on the web (Docs/elements/CoreImage.md), which the `CoreImage` shadow
        // re-exports, and UIKit too, as Apple's does (UIKitWeb's CoreImageBridges.swift holds
        // UIKit's side). Here, below UIKit, so UIKit can bring it.
        .target(
            name: "WebCoreImage",
            dependencies: ["WebFoundation", "WebBarcodes", "WebGraphics", .target(name: "WebImageIO", condition: .when(platforms: [.wasi]))],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "WebGraphicsCanvas",
            dependencies: [
                "WebFoundation",
                "WebGraphics",
                .product(name: "JavaScriptKit", package: "JavaScriptKit", condition: .when(platforms: [.wasi])),
            ],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // Sources are `#if canImport(AppKit)`, so the target is empty elsewhere.
        .target(
            name: "WebGraphicsNative",
            dependencies: ["WebGraphics", "WebGraphicsHeadless"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // Apple's `simd` module over the standard library's SIMD types (vectors, 3x3 and 4x4 float
        // matrices, quaternions), which the `simd` shadow re-exports on wasm and SceneKit on Linux;
        // WebSIMDTests hold the vector functions to Apple's on macOS.
        .target(name: "WebSIMD", dependencies: ["WebGraphics"], swiftSettings: [.treatAllWarnings(as: .error)]),
        // XCTest for code in a page (cases, suites, assertions, expectations, observers), which the
        // `XCTest` shadow re-exports on wasm; WebXCTestTests hold its descriptions to XCTest's.
        .target(name: "WebXCTest", swiftSettings: [.treatAllWarnings(as: .error)]),
        .testTarget(
            name: "WebXCTestTests",
            dependencies: ["WebXCTest"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .testTarget(
            name: "WebSIMDTests",
            dependencies: ["WebSIMD"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .testTarget(
            name: "WebCombineTests",
            dependencies: ["WebCombine", "WebFoundation"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .testTarget(
            name: "WebFoundationTests",
            dependencies: ["WebFoundation"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .testTarget(
            name: "WebFoundationFormatsTests",
            dependencies: ["WebFoundationFormats", "WebPNG", "WebBarcodes"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .target(
            name: "WebGraphicsHeadless",
            dependencies: ["WebFoundation", "WebGraphics"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        // CGPoint, CGSize and CGRect as C structs, imported only on wasm with the Objective-C
        // runtime (Geometry/CGTypes.swift), so `@objc` methods and blocks can take them.
        .systemLibrary(name: "WebCGGeometry"),
        // NSRange as a C struct, imported only on wasm with the Objective-C runtime
        // (WebFoundation's NSString.swift), so `@objc` methods and protocols can take it.
        .systemLibrary(name: "WebNSRange"),
        // Cairo through pkg-config (libcairo2-dev on Debian and Ubuntu, `brew install cairo`);
        // the painter paints the display list into an image surface or any cairo context.
        .systemLibrary(
            name: "CCairo",
            pkgConfig: "cairo",
            providers: [.apt(["libcairo2-dev"]), .brew(["cairo"])]
        ),
        .target(
            name: "WebGraphicsCairo",
            dependencies: ["WebFoundation", "WebGraphics", "CCairo"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
        .testTarget(
            name: "WebGraphicsCairoTests",
            dependencies: ["WebGraphicsCairo", "WebGraphicsHeadless"],
            swiftSettings: [.treatAllWarnings(as: .error)]
        ),
    ],
    swiftLanguageModes: [.v6]
)
