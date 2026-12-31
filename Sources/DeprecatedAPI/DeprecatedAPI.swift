// DeprecatedAPI's web version (decision 0029): EhPanda's own small package (EhPanda-Team/
// DeprecatedAPI, gone from GitHub) that wraps Core Foundation calls Apple deprecated, so the app
// can call them without warnings. EhPanda opens its domain-fronting HTTP stream through it. A page
// has no sockets, so the stream opens into an error (CFReadStreamCreateForHTTPRequest's).
import WebFoundation

// On Apple platforms the app links its own package, so this builds only for wasm.
#if os(WASI)
#if !_runtime(_ObjC)
/// A stream as a Core Foundation Create function hands it back, without the Objective-C runtime:
/// `Unmanaged`'s reference counting calls, which a Swift reference doesn't need.
public struct _DeprecatedStream {
    let stream: CFReadStream
    public func autorelease() -> _DeprecatedStream { self }
    public func retain() -> _DeprecatedStream { self }
    public func release() {}
    public func takeUnretainedValue() -> CFReadStream { stream }
    public func takeRetainedValue() -> CFReadStream { stream }
}
#endif

public enum DeprecatedAPI {
    /// A read stream for an HTTP request message (`CFReadStreamCreateForHTTPRequest`).
    public static func getCFReadStream(request: CFHTTPMessage) -> InputStream? {
        CFReadStreamCreateForHTTPRequest(kCFAllocatorDefault, request).takeRetainedValue()
    }

    /// The same stream as Core Foundation hands it back, as the Objective-C `+getCFReadStream::`
    /// imports: EhPanda's
    /// `DeprecatedAPI.getCFReadStream(kCFAllocatorDefault, message).autorelease().takeUnretainedValue()`.
    /// With the Objective-C runtime that is an `Unmanaged` reference; without it `Unmanaged` has
    /// no `autorelease()`, so the stream comes in a value with the same three calls.
    #if _runtime(_ObjC)
    public static func getCFReadStream(_ alloc: CFAllocator?, _ request: CFHTTPMessage) -> Unmanaged<CFReadStream> {
        CFReadStreamCreateForHTTPRequest(alloc, request)
    }
    #else
    public static func getCFReadStream(_ alloc: CFAllocator?, _ request: CFHTTPMessage) -> _DeprecatedStream {
        _DeprecatedStream(stream: CFReadStreamCreateForHTTPRequest(alloc, request).takeRetainedValue())
    }
    #endif
}
#endif
