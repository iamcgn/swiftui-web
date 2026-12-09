// CoreLocation's coordinate struct as C declares it, for wasm with the Objective-C runtime only
// (CoreLocation imports this module under `os(WASI) && canImport(ObjectiveC)`; elsewhere the
// struct is Swift's). A C struct is representable in Objective-C, so an `@objc` property,
// method or protocol requirement can take or return one, as with Apple's CoreLocation
// (CriticalMaps' `@objc public dynamic var coordinate: CLLocationCoordinate2D`, and MapKit's
// `@objc` MKAnnotation). CoreLocation adds the Swift API on top.
#ifndef WEB_CL_GEOMETRY_H
#define WEB_CL_GEOMETRY_H

#if defined(__wasi__)

#define WEB_CL_SENDABLE __attribute__((swift_attr("@Sendable")))

/// A latitude and longitude in degrees.
struct WEB_CL_SENDABLE CLLocationCoordinate2D {
    double latitude;
    double longitude;
};
typedef struct CLLocationCoordinate2D CLLocationCoordinate2D;

#endif

#endif
