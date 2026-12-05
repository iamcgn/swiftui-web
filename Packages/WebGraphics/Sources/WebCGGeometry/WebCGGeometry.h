// The geometry structs as C declares them, for wasm with the Objective-C runtime only
// (WebGraphics imports this module under `os(WASI) && canImport(ObjectiveC)`; elsewhere the
// structs are Swift's or CoreGraphics's). A C struct is representable in Objective-C, so an
// `@objc` method or block can take or return one; WebGraphics adds the Swift API on top.
#ifndef WEB_CG_GEOMETRY_H
#define WEB_CG_GEOMETRY_H

#if defined(__wasi__)

#define WEB_CG_SENDABLE __attribute__((swift_attr("@Sendable")))

/// CoreGraphics's floating-point type. An SDK whose compiler knows CGFloat's home on wasm
/// (swift-objc-wasm patch 0010) imports it as WebCGFloat's `CGFloat` struct, as Darwin's
/// importer maps CoreGraphics's typedef; an older one imports these fields as `Double`.
typedef double CGFloat;

/// A point in a two-dimensional coordinate system.
struct WEB_CG_SENDABLE CGPoint {
    CGFloat x;
    CGFloat y;
};
typedef struct CGPoint CGPoint;

/// A width and a height.
struct WEB_CG_SENDABLE CGSize {
    CGFloat width;
    CGFloat height;
};
typedef struct CGSize CGSize;

/// The location and dimensions of a rectangle.
struct WEB_CG_SENDABLE CGRect {
    CGPoint origin;
    CGSize size;
};
typedef struct CGRect CGRect;

#endif

#endif
