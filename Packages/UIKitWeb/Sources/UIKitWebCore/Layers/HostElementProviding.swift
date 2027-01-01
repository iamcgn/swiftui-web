// A view or layer the host shows as an element of its own where it is (a `WKWebView`'s page in
// the host's `<iframe>`, a camera preview layer's stream in a `<video>`). The SwiftUI hosting
// tree collects them when it paints a representable (SwiftUIWebUIKit's RepresentableTree); a
// change of what to show asks for a repaint (`setNeedsDisplay`).
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// The kind says what the host shows, nil says nothing yet.
@MainActor
public protocol _UIHostElementProviding: AnyObject {
    var _hostElementKind: HostElement.Kind? { get }
    /// Whether the page shows the element above the app's canvas rather than beneath it (a
    /// see-through MTKView, whose canvas goes over the page so what is behind shows through). The
    /// canvas is then left as it is under the element: a cleared frame would show the page there.
    var _hostElementIsAbove: Bool { get }
}

extension _UIHostElementProviding {
    public var _hostElementIsAbove: Bool { false }
}
