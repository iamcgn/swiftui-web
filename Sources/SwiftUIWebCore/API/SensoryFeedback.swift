// `sensoryFeedback` (Docs/coverage.md: 3 apps): haptics on a value's change. A page has no
// haptic engine to drive (the browser's vibration call reaches only some Android phones, and
// never a desktop), so the modifiers compile and leave the view as it is.

/// A type that represents a sensory feedback, a haptic on iOS.
public struct SensoryFeedback: Equatable, Sendable {
    package enum Kind: Equatable, Sendable {
        case success, warning, error, selection, increase, decrease, start, stop, alignment, levelChange, pathComplete
        case impact(weight: Weight, intensity: Double)
        case flexibleImpact(flexibility: Flexibility, intensity: Double)
        case press(Int), release(Int), selectionState(Int)
    }
    package let kind: Kind

    /// The weight of an impact.
    public struct Weight: Equatable, Sendable {
        package let value: Int
        public static let light = Weight(value: 0)
        public static let medium = Weight(value: 1)
        public static let heavy = Weight(value: 2)
    }

    /// The flexibility of an impact.
    public struct Flexibility: Equatable, Sendable {
        package let value: Int
        public static let rigid = Flexibility(value: 0)
        public static let solid = Flexibility(value: 1)
        public static let soft = Flexibility(value: 2)
    }

    public static let success = SensoryFeedback(kind: .success)
    public static let warning = SensoryFeedback(kind: .warning)
    public static let error = SensoryFeedback(kind: .error)
    public static let selection = SensoryFeedback(kind: .selection)
    public static let increase = SensoryFeedback(kind: .increase)
    public static let decrease = SensoryFeedback(kind: .decrease)
    public static let start = SensoryFeedback(kind: .start)
    public static let stop = SensoryFeedback(kind: .stop)
    public static let alignment = SensoryFeedback(kind: .alignment)
    public static let levelChange = SensoryFeedback(kind: .levelChange)
    public static let pathComplete = SensoryFeedback(kind: .pathComplete)
    public static let impact = SensoryFeedback(kind: .impact(weight: .medium, intensity: 1))

    public static func impact(weight: Weight = .medium, intensity: Double = 1) -> SensoryFeedback {
        SensoryFeedback(kind: .impact(weight: weight, intensity: intensity))
    }

    public static func impact(flexibility: Flexibility, intensity: Double = 1) -> SensoryFeedback {
        SensoryFeedback(kind: .flexibleImpact(flexibility: flexibility, intensity: intensity))
    }

    /// The feedback of pressing down on a kind of control.
    public struct PressFeedback: Hashable, Sendable {
        package let value: Int
        public static let button = PressFeedback(value: 0)
        public static let buttonIconOnly = PressFeedback(value: 1)
        public static let slider = PressFeedback(value: 2)
        public static let tab = PressFeedback(value: 3)
        public static let toggle = PressFeedback(value: 4)
    }

    /// The feedback of letting go of a kind of control.
    public struct ReleaseFeedback: Hashable, Sendable {
        package let value: Int
        public static let slider = ReleaseFeedback(value: 0)
    }

    /// The feedback of a selection reaching a state: on, off, or a limit of its range.
    public struct SelectionFeedback: Hashable, Sendable {
        package let value: Int
        public static let on = SelectionFeedback(value: 0)
        public static let off = SelectionFeedback(value: 1)
        public static let minimum = SelectionFeedback(value: 2)
        public static let maximum = SelectionFeedback(value: 3)
    }

    /// The feedback of pressing down on a control of the given kind.
    public static func press(_ feedback: PressFeedback) -> SensoryFeedback { SensoryFeedback(kind: .press(feedback.value)) }

    /// The feedback of letting go of a control of the given kind.
    public static func release(_ feedback: ReleaseFeedback) -> SensoryFeedback { SensoryFeedback(kind: .release(feedback.value)) }

    /// The feedback of a selection turning on or off or reaching a limit.
    public static func selection(_ feedback: SelectionFeedback) -> SensoryFeedback { SensoryFeedback(kind: .selectionState(feedback.value)) }
}

extension View {
    /// Plays the feedback when the trigger value changes.
    nonisolated public func sensoryFeedback<T: Equatable>(_ feedback: SensoryFeedback, trigger: T) -> some View { self }

    /// Plays the feedback when the trigger value changes and the condition holds.
    nonisolated public func sensoryFeedback<T: Equatable>(_ feedback: SensoryFeedback, trigger: T, condition: @escaping (_ oldValue: T, _ newValue: T) -> Bool) -> some View { self }

    /// Plays the feedback the closure returns when the trigger value changes.
    nonisolated public func sensoryFeedback<T: Equatable>(trigger: T, _ feedback: @escaping (_ oldValue: T, _ newValue: T) -> SensoryFeedback?) -> some View { self }

    /// Plays the feedback the closure returns when the trigger value changes.
    nonisolated public func sensoryFeedback<T: Equatable>(trigger: T, _ feedback: @escaping () -> SensoryFeedback?) -> some View { self }
}
