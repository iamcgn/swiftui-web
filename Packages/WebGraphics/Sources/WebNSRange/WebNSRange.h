// `NSRange` as C declares it, for wasm with the Objective-C runtime only (WebFoundation imports
// this module under `os(WASI) && canImport(ObjectiveC)`; elsewhere it is a Swift struct or
// Foundation's). A C struct is representable in Objective-C, so an `@objc` method or protocol
// requirement can take or return one (Highlightr's `HighlightDelegate`); WebFoundation adds
// the Swift API on top.
#ifndef WEB_NS_RANGE_H
#define WEB_NS_RANGE_H

#if defined(__wasi__)

/// A portion of a series, such as a string's UTF-16 units: where it starts and how long it is
/// (both members import as `Int`: C's `long` has its width, and in a build with a 64-bit Int
/// the compiler knows it as `__swift_int_t`, decision 0031).
#if defined(SWIFT_WIDE_INT)
typedef long long __swift_int_t;
typedef __swift_int_t _WebNSInteger;
#else
typedef long _WebNSInteger;
#endif
typedef struct __attribute__((swift_attr("@Sendable"))) _NSRange {
    _WebNSInteger location;
    _WebNSInteger length;
} NSRange;

#endif

#endif
