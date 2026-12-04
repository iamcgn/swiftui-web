// The networking calls EhPanda's domain fronting makes (DFURLProtocol, DFExtensions): a URL
// protocol marks the requests it takes with `setProperty(_:forKey:in:)` and asks for the mark with
// `property(forKey:in:)`, and an HTTP message's copied values are read through `autorelease()`.
// The answers are Apple's; the property case runs against Foundation on macOS too (Linux's
// Foundation can't bridge a request object with `as`, and has no CFNetwork).
import Testing
import WebFoundation
import WebFoundationFormats

#if canImport(Darwin) || os(WASI)
@Test func aURLProtocolPropertyRidesOnTheRequest() {
    let request = NSMutableURLRequest(url: URL(string: "https://example.com/g/1")!)
    #expect(URLProtocol.property(forKey: "DFHandled", in: request as URLRequest) == nil)
    URLProtocol.setProperty(true, forKey: "DFHandled", in: request)
    #expect(URLProtocol.property(forKey: "DFHandled", in: request as URLRequest) as? Bool == true)
    // A copy made from the request keeps it; removing it from the request clears it there.
    let copy = request as URLRequest
    URLProtocol.removeProperty(forKey: "DFHandled", in: request)
    #expect(URLProtocol.property(forKey: "DFHandled", in: copy) as? Bool == true)
    #expect(URLProtocol.property(forKey: "DFHandled", in: request as URLRequest) == nil)
}
#endif

#if os(WASI)
@Test func anHTTPMessagesCopiesReadThroughAutorelease() {
    let message = CFHTTPMessageCreateRequest(nil, "GET" as CFString, URL(string: "https://example.com/")! as CFURL, kCFHTTPVersion1_1).takeRetainedValue()
    let url = CFHTTPMessageCopyRequestURL(message)?.autorelease().takeUnretainedValue() as URL?
    #expect(url?.absoluteString == "https://example.com/")
    let version = CFHTTPMessageCopyVersion(message).autorelease().takeUnretainedValue() as String
    #expect(version == "HTTP/1.1")
}
#endif
