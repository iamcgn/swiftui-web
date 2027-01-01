// `sensoryFeedback` (Docs/coverage.md: 3 apps): haptics on a value's change. The one motor a
// page can drive is the browser's vibration call (`navigator.vibrate`, Chrome on Android phones;
// never a desktop or Safari), reached through AVFAudioHost's hook: on a touch screen that has
// it, each feedback buzzes a short pattern when its trigger changes, and elsewhere nothing
// happens, as on a Mac without a Force Touch trackpad. The patterns are modelled on the Taptic
// Engine's (one tap, two for success and warning, three for error), not measured.
import AVFAudioHost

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

extension SensoryFeedback {
    /// The vibration this feedback buzzes, as `navigator.vibrate` takes it: on and off times in
    /// milliseconds, starting with on. A tap lasts 10 ms plus 20 for each unit of strength, as
    /// CoreHaptics' transient events do here.
    package var _vibrationPattern: [Int] {
        func tap(_ strength: Double) -> Int { 10 + Int((20 * min(max(strength, 0), 1)).rounded()) }
        switch kind {
        case .success: return [tap(0.5), 80, tap(0.8)]
        case .warning: return [tap(0.8), 100, tap(0.5)]
        case .error: return [tap(0.7), 60, tap(0.7), 60, tap(1)]
        case .selection, .increase, .decrease, .alignment: return [tap(0.2)]
        case .levelChange: return [tap(0.4)]
        case .start, .stop: return [tap(0.6)]
        case .pathComplete: return [tap(0.4), 60, tap(0.8)]
        case .impact(let weight, let intensity):
            let strength = [0.4, 0.7, 1.0][min(max(weight.value, 0), 2)]
            return [tap(strength * intensity)]
        case .flexibleImpact(let flexibility, let intensity):
            let strength = [1.0, 0.7, 0.5][min(max(flexibility.value, 0), 2)]
            return [tap(strength * intensity)]
        case .press, .release, .selectionState: return [tap(0.3)]
        }
    }

    /// Buzzes the feedback where the browser has a motor to drive.
    package func _play() {
        guard _AVAudioHost.canVibrate?() == true, let vibrate = _AVAudioHost.vibrate else { return }
        vibrate(_vibrationPattern)
    }
}

/// Plays the feedback its closure picks whenever the trigger changes.
struct _SensoryFeedbackModifier<T: Equatable>: ViewModifier {
    let trigger: T
    let feedback: (_ oldValue: T, _ newValue: T) -> SensoryFeedback?

    func body(content: Content) -> some View {
        let feedback = feedback
        content.onChange(of: trigger) { oldValue, newValue in
            feedback(oldValue, newValue)?._play()
        }
    }
}

extension View {
    /// Plays the feedback when the trigger value changes.
    nonisolated public func sensoryFeedback<T: Equatable>(_ feedback: SensoryFeedback, trigger: T) -> some View {
        modifier(_SensoryFeedbackModifier(trigger: trigger) { _, _ in feedback })
    }

    /// Plays the feedback when the trigger value changes and the condition holds.
    nonisolated public func sensoryFeedback<T: Equatable>(_ feedback: SensoryFeedback, trigger: T, condition: @escaping (_ oldValue: T, _ newValue: T) -> Bool) -> some View {
        modifier(_SensoryFeedbackModifier(trigger: trigger) { oldValue, newValue in condition(oldValue, newValue) ? feedback : nil })
    }

    /// Plays the feedback the closure returns when the trigger value changes.
    nonisolated public func sensoryFeedback<T: Equatable>(trigger: T, _ feedback: @escaping (_ oldValue: T, _ newValue: T) -> SensoryFeedback?) -> some View {
        modifier(_SensoryFeedbackModifier(trigger: trigger, feedback: feedback))
    }

    /// Plays the feedback the closure returns when the trigger value changes.
    nonisolated public func sensoryFeedback<T: Equatable>(trigger: T, _ feedback: @escaping () -> SensoryFeedback?) -> some View {
        modifier(_SensoryFeedbackModifier(trigger: trigger) { _, _ in feedback() })
    }
}
