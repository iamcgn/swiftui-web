// swift-tools-version: 6.2
// swift-nio-ssl's web version (decision 0029), in a package of its own: it is built on swift-nio's
// NIOCore, and a swift-nio dependency in SwiftUIWeb's own manifest would sit beside the copy the
// coverage sweep builds from an app's sources (two packages declaring NIOCore). An app links this
// package's NIOSSL product in place of swift-nio-ssl; the sweep builds its sources in swift-nio-ssl's
// target's place (SOURCE_PORTS in Tools/Coverage/sweep.py).
import PackageDescription

let package = Package(
    name: "NIOSSLWeb",
    products: [
        .library(name: "NIOSSL", targets: ["NIOSSL"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-nio.git", from: "2.65.0"),
    ],
    targets: [
        .target(name: "NIOSSL", dependencies: [.product(name: "NIOCore", package: "swift-nio")],
                swiftSettings: [.treatAllWarnings(as: .error)]),
        .testTarget(name: "NIOSSLTests",
                    dependencies: ["NIOSSL", .product(name: "NIOEmbedded", package: "swift-nio"), .product(name: "NIOPosix", package: "swift-nio")],
                    swiftSettings: [.treatAllWarnings(as: .error)]),
    ]
)
