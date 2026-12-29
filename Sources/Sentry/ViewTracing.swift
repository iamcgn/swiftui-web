import SwiftUI

extension View {
    /// Sentry's view tracing: on Apple it times how long the view takes to appear as a span of the
    /// current transaction. This port sends no performance data, so the view is drawn as it is.
    public func sentryTrace(_ viewName: String? = nil, waitForFullDisplay: Bool? = nil) -> some View {
        self
    }
}
