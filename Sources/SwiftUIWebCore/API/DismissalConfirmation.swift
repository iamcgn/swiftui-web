// `dismissalConfirmationDialog` (iOS 27, macOS 15): a confirmation when the user closes the
// view's window. WebFoundation for `LocalizedStringResource`, as ContentUnavailableView does.
import WebFoundation

extension View {
    /// A confirmation shown when the user dismisses the view's window while `shouldPresent` is
    /// true (iOS 27). A page's window is never dismissed by the user, so it is accepted and
    /// never shown.
    nonisolated public func dismissalConfirmationDialog<A: View>(_ titleResource: LocalizedStringResource, shouldPresent: Bool,
                                                                 @ViewBuilder actions: () -> A) -> some View {
        self
    }
    nonisolated public func dismissalConfirmationDialog<A: View, M: View>(_ titleResource: LocalizedStringResource, shouldPresent: Bool,
                                                                          @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View {
        self
    }
}
