// The navigation bar colours an app gives through UIKit's appearance proxy
// (`UINavigationBar.appearance()`), which SwiftUI's own bars follow on iOS as they do on a phone.
// SwiftUIWebUIKit reads them from UIKit and installs the reading on the runtime
// (`Runtime._navigationBarAppearance`); the bar asks for them each time it paints, so a change
// made after launch shows on the next paint.

/// The colours of `UINavigationBar.appearance()`, as SwiftUI colours.
public struct _NavigationBarAppearance {
    /// The inline title's colour.
    public var titleColor: Color?
    /// The large title's colour.
    public var largeTitleColor: Color?
    /// The bar's background, once content scrolls under it (or always, without a scroll-edge one).
    public var background: Color?
    /// The bar's background while a large title shows at the top.
    public var scrollEdgeBackground: Color?

    public init(titleColor: Color? = nil, largeTitleColor: Color? = nil, background: Color? = nil, scrollEdgeBackground: Color? = nil) {
        self.titleColor = titleColor
        self.largeTitleColor = largeTitleColor
        self.background = background
        self.scrollEdgeBackground = scrollEdgeBackground
    }
}
