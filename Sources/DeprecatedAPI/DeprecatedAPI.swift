// DeprecatedAPI's web version (decision 0029): EhPanda's own small package (EhPanda-Team/
// DeprecatedAPI, gone from GitHub) that wraps Core Foundation calls Apple deprecated, so the app
// can call them without warnings. EhPanda opens its domain-fronting HTTP stream through it. A page
// has no sockets, so the stream opens into an error (CFReadStreamCreateForHTTPRequest's).
import WebFoundation

// On Apple platforms the app links its own package, so this builds only for wasm.
#if os(WASI)
public enum DeprecatedAPI {
    /// A read stream for an HTTP request message (`CFReadStreamCreateForHTTPRequest`).
    public static func getCFReadStream(request: CFHTTPMessage) -> InputStream? {
        CFReadStreamCreateForHTTPRequest(kCFAllocatorDefault, request).takeRetainedValue()
    }

    /// The same stream as Core Foundation hands it back, unretained, as the Objective-C
    /// `+getCFReadStream::` imports: EhPanda's
    /// `DeprecatedAPI.getCFReadStream(kCFAllocatorDefault, message).autorelease().takeUnretainedValue()`.
    public static func getCFReadStream(_ alloc: CFAllocator?, _ request: CFHTTPMessage) -> Unmanaged<CFReadStream> {
        CFReadStreamCreateForHTTPRequest(alloc, request)
    }
}
#endif
