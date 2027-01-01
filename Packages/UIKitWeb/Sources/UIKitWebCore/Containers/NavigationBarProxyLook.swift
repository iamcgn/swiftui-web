// What `UINavigationBar.appearance()` recorded for every navigation bar, read by bars that UIKit
// does not draw itself: SwiftUI's NavigationStack follows it on iOS, as it does on a phone
// (EasyCrypto sets white titles and a dark background this way and draws its bars in SwiftUI).
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

extension UINavigationBar {
    /// The colours `UINavigationBar.appearance()` recorded with no containers: the titles'
    /// foreground colours (an appearance object's first, then the bar's own attributes) and the
    /// background colours of the standard and scroll-edge appearances (or the bar tint).
    public static var _proxyLook: (title: UIColor?, largeTitle: UIColor?, background: UIColor?, scrollEdgeBackground: UIColor?) {
        let registry = _UIAppearanceRegistry.shared
        func recorded<V>(_ keyPath: ReferenceWritableKeyPath<UINavigationBar, V>) -> V? {
            registry.recordedValue(for: UINavigationBar.self, keyPath: keyPath, containers: []) as? V
        }
        func foreground(_ attributes: [NSAttributedString.Key: Any]?) -> UIColor? {
            attributes?[.foregroundColor] as? UIColor
        }
        let standard: UINavigationBarAppearance? = recorded(\.standardAppearance)
        let edge: UINavigationBarAppearance? = recorded(\.scrollEdgeAppearance) ?? nil
        let barTitle: [NSAttributedString.Key: Any]? = recorded(\.titleTextAttributes) ?? nil
        let barLargeTitle: [NSAttributedString.Key: Any]? = recorded(\.largeTitleTextAttributes) ?? nil
        let tint: UIColor? = recorded(\.barTintColor) ?? nil
        let title = foreground(standard?.titleTextAttributes) ?? foreground(edge?.titleTextAttributes) ?? foreground(barTitle)
        let largeTitle = foreground(edge?.largeTitleTextAttributes) ?? foreground(standard?.largeTitleTextAttributes) ?? foreground(barLargeTitle)
        return (title, largeTitle, standard?.backgroundColor ?? tint, edge?.backgroundColor)
    }
}
