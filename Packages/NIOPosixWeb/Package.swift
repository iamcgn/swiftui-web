// swift-tools-version: 6.2
// What swift-nio's NIOPosix leaves out on WASI (decision 0029): every one of its files is
// `#if !os(WASI)`, so an app's `MultiThreadedEventLoopGroup` and `ClientBootstrap` are missing in a
// web build (Thunderbird's IMAP client). These sources are added to NIOPosix there: the coverage
// sweep copies them into swift-nio's NIOPosix target (SOURCE_ADDITIONS in Tools/Coverage/sweep.py).
// Here they build as a module of their own, with SWIFTUIWEB_NIOPOSIX_WEB, so they can be tested on
// Linux beside no real NIOPosix.
import PackageDescription

let package = Package(
    name: "NIOPosixWeb",
    dependencies: [
        .package(url: "https://github.com/apple/swift-nio.git", from: "2.65.0"),
    ],
    targets: [
        .target(name: "NIOPosixWeb", dependencies: [.product(name: "NIOCore", package: "swift-nio")],
                swiftSettings: [.define("SWIFTUIWEB_NIOPOSIX_WEB"), .treatAllWarnings(as: .error)]),
        .testTarget(name: "NIOPosixWebTests", dependencies: ["NIOPosixWeb", .product(name: "NIOCore", package: "swift-nio")],
                    swiftSettings: [.treatAllWarnings(as: .error)]),
    ]
)
