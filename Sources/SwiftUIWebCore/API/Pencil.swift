// Apple Pencil (iOS 17.5): the double-tap and squeeze actions, their values and hover pose, and
// the actions the user prefers. A page receives no Pencil double tap or squeeze, so the
// modifiers compile and their actions never run (decision 0021); the preferred actions are
// Apple's defaults. Both modifiers are stubs only: each warns once in the console.

import WebFoundation

/// Where a hovering Apple Pencil is and how it is held.
public struct PencilHoverPose: Hashable, Sendable {
    /// The point over the view that the Pencil's tip is above.
    public let location: CGPoint
    /// The tip's distance above the screen.
    public let zDistance: CGFloat
    /// The direction the Pencil points across the screen.
    public let azimuth: Angle
    /// The Pencil's angle from the screen's surface.
    public let altitude: Angle
    /// The location as a point in the view's unit square.
    public let anchor: UnitPoint
    /// The Pencil's rotation about its own axis.
    public let roll: Angle

    package init(location: CGPoint, zDistance: CGFloat, azimuth: Angle, altitude: Angle, anchor: UnitPoint, roll: Angle) {
        self.location = location
        self.zDistance = zDistance
        self.azimuth = azimuth
        self.altitude = altitude
        self.anchor = anchor
        self.roll = roll
    }

    public static func == (lhs: PencilHoverPose, rhs: PencilHoverPose) -> Bool {
        lhs.location.x == rhs.location.x && lhs.location.y == rhs.location.y && lhs.zDistance == rhs.zDistance
            && lhs.azimuth == rhs.azimuth && lhs.altitude == rhs.altitude && lhs.anchor == rhs.anchor && lhs.roll == rhs.roll
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(location.x)
        hasher.combine(location.y)
        hasher.combine(zDistance)
        hasher.combine(azimuth)
        hasher.combine(altitude)
        hasher.combine(anchor)
        hasher.combine(roll)
    }
}

/// A double tap on Apple Pencil.
public struct PencilDoubleTapGestureValue: Hashable, Sendable {
    /// Where the Pencil hovered when it was tapped, if it hovered over the view.
    public let hoverPose: PencilHoverPose?

    package init(hoverPose: PencilHoverPose?) { self.hoverPose = hoverPose }
}

/// A squeeze of Apple Pencil.
public struct PencilSqueezeGestureValue: Hashable, Sendable {
    /// Where the Pencil hovered while it was squeezed, if it hovered over the view.
    public let hoverPose: PencilHoverPose?

    package init(hoverPose: PencilHoverPose?) { self.hoverPose = hoverPose }
}

/// The phases of a squeeze of Apple Pencil.
public enum PencilSqueezeGesturePhase: Equatable, Sendable {
    /// The squeeze is under way.
    case active(PencilSqueezeGestureValue)
    /// The squeeze finished.
    case ended(PencilSqueezeGestureValue)
    /// The squeeze was cancelled.
    case failed
}

/// The action the user chose for a double tap or squeeze of Apple Pencil.
public struct PencilPreferredAction: Hashable, Sendable {
    package let value: Int

    /// Do nothing.
    public static let ignore = PencilPreferredAction(value: 0)
    /// Switch between the current tool and the eraser.
    public static let switchEraser = PencilPreferredAction(value: 1)
    /// Switch between the current tool and the one used before it.
    public static let switchPrevious = PencilPreferredAction(value: 2)
    /// Show the colour palette.
    public static let showColorPalette = PencilPreferredAction(value: 3)
    /// Show the ink attributes palette.
    public static let showInkAttributes = PencilPreferredAction(value: 4)
    /// Show a palette of the tools that fit the context.
    public static let showContextualPalette = PencilPreferredAction(value: 5)
    /// Run the shortcut the user chose.
    public static let runSystemShortcut = PencilPreferredAction(value: 6)
}

extension EnvironmentValues {
    /// The action the user prefers for a double tap of Apple Pencil: switching to the eraser,
    /// Apple's default.
    public var preferredPencilDoubleTapAction: PencilPreferredAction { .switchEraser }

    /// The action the user prefers for a squeeze of Apple Pencil: the contextual palette,
    /// Apple's default.
    public var preferredPencilSqueezeAction: PencilPreferredAction { .showContextualPalette }
}

extension View {
    /// Runs `action` when the user double-taps Apple Pencil over the view. A page receives no
    /// Pencil double tap, so it never runs.
    nonisolated public func onPencilDoubleTap(perform action: @escaping (_ value: PencilDoubleTapGestureValue) -> Void) -> some View {
        // Stub only (SwiftUI Web): the double tap comes only from Apple Pencil's own hardware on an iPad.
        _WebStub.used("View.onPencilDoubleTap(perform:)", "the action never runs, as no Apple Pencil can be tapped")
        return self
    }

    /// Runs `action` as the user squeezes Apple Pencil over the view. A page receives no Pencil
    /// squeeze, so it never runs.
    nonisolated public func onPencilSqueeze(perform action: @escaping (_ phase: PencilSqueezeGesturePhase) -> Void) -> some View {
        // Stub only (SwiftUI Web): the squeeze comes only from Apple Pencil Pro's own hardware on an iPad.
        _WebStub.used("View.onPencilSqueeze(perform:)", "the action never runs, as no Apple Pencil can be squeezed")
        return self
    }
}
