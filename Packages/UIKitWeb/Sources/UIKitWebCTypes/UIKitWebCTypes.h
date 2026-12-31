// UIKit's option sets as C declares them, for builds with the Objective-C runtime only
// (UIKitWebCore imports this module under `canImport(ObjectiveC)`; elsewhere the types are
// Swift's). Swift imports a flag enum as an `OptionSet` struct, as it imports UIKit's
// NS_OPTIONS, and such a type is representable in Objective-C: an `@objc` protocol method can
// then take or return it (UINavigationControllerDelegate's
// `navigationControllerSupportedInterfaceOrientations(_:)`). A Swift option set never can.
#ifndef UIKIT_WEB_C_TYPES_H
#define UIKIT_WEB_C_TYPES_H

#define UIKIT_WEB_OPTIONS __attribute__((flag_enum, enum_extensibility(open), swift_attr("@Sendable")))

// Swift's UInt. In a build with a 64-bit Int the compiler knows it as `__swift_uint_t`
// (decision 0033).
#if defined(SWIFT_WIDE_INT)
typedef unsigned long long __swift_uint_t;
typedef __swift_uint_t _UIKitWebUInteger;
#else
typedef unsigned long _UIKitWebUInteger;
#endif

/// The orientations a view controller supports.
typedef enum UIKIT_WEB_OPTIONS UIInterfaceOrientationMask : _UIKitWebUInteger UIInterfaceOrientationMask;
enum UIInterfaceOrientationMask : _UIKitWebUInteger {
    UIInterfaceOrientationMaskPortrait = 1UL << 1,
    UIInterfaceOrientationMaskPortraitUpsideDown = 1UL << 2,
    UIInterfaceOrientationMaskLandscapeRight = 1UL << 3,
    UIInterfaceOrientationMaskLandscapeLeft = 1UL << 4,
    UIInterfaceOrientationMaskLandscape = (1UL << 3) | (1UL << 4),
    UIInterfaceOrientationMaskAll = (1UL << 1) | (1UL << 2) | (1UL << 3) | (1UL << 4),
    UIInterfaceOrientationMaskAllButUpsideDown = (1UL << 1) | (1UL << 3) | (1UL << 4),
};

#endif
