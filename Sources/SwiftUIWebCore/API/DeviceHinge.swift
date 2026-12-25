// Foldable devices' hinges (iOS 27.1) and where a sheet sits (iOS 27). A page reports no hinge,
// so `onHingeChange` hears one context with none; a sheet's placement is kept and the sheet
// still rises from the bottom.

/// A device's hinge: its angle and the status the system gives it.
public struct DeviceHinge: Hashable, Sendable {
    /// The hinge's current angle.
    public var angle: Angle
    /// The hinge's current status.
    public var status: Status

    package init(angle: Angle, status: Status) {
        self.angle = angle
        self.status = status
    }

    /// Whether a hinge is closed, partly open or open as far as it goes.
    public struct Status: Hashable, Sendable {
        package let name: String
        /// The hinge is closed.
        public static var closed: Status { Status(name: "closed") }
        /// The hinge is open as far as the device allows.
        public static var fullyOpen: Status { Status(name: "fullyOpen") }
        /// The hinge is partially open.
        public static var partiallyOpen: Status { Status(name: "partiallyOpen") }
    }
}

/// What `onHingeChange` reports: the device's hinge, if it has one.
public struct DeviceHingeContext: Equatable, Sendable {
    /// The device's current hinge; nil on a device without one.
    public var hinge: DeviceHinge?

    package init(hinge: DeviceHinge?) { self.hinge = hinge }
}

extension View {
    /// Calls `action` with the hinge context when the view appears and on each change (iOS
    /// 27.1). A page has no hinge, so the action hears one context, with none, when the view
    /// appears enabled.
    nonisolated public func onHingeChange(isEnabled: Bool = true, _ action: @escaping (DeviceHingeContext, DeviceHingeContext) -> Void) -> some View {
        nonisolated(unsafe) let action = action
        return onAppear {
            guard isEnabled else { return }
            let none = DeviceHingeContext(hinge: nil)
            action(none, none)
        }
    }
}

/// Where a sheet sits in the presenting view (iOS 27): centred or against an edge.
public struct PresentationPlacement: Hashable, Sendable {
    package let name: String
    /// The system chooses.
    public static let automatic = PresentationPlacement(name: "automatic")
    /// Centred in the presenting view.
    public static let center = PresentationPlacement(name: "center")
    /// Against the presenting view's leading edge.
    public static let leading = PresentationPlacement(name: "leading")
    /// Against the presenting view's trailing edge.
    public static let trailing = PresentationPlacement(name: "trailing")
}

extension View {
    /// Sets where a sheet sits (iOS 27). Only an iPad's large sheets move; the iPhone's rise from
    /// the bottom, as every sheet does here, so the placement is accepted and kept by no one.
    nonisolated public func presentationPlacement(_ placement: PresentationPlacement) -> some View { self }
}
