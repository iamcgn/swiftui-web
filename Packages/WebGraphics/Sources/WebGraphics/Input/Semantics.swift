// The accessibility tree a scene exposes to its host.

/// One element of the accessibility tree hosts expose (DOM overlay in the browser).
public struct SemanticsNode: Equatable, Sendable {
    public enum Role: String, Sendable {
        case button, checkbox, textField
        case text, heading, image, group, link
        case `switch`, slider, stepper, popUpButton, radioGroup, segmented
        /// A list with a selection: a focusable listbox whose rows are their own elements.
        case list
    }
    public var role: Role
    public var label: String
    public var frame: CGRect
    public var identifier: Int
    /// The state of a checkbox or switch.
    public var isOn: Bool?
    /// What a text field's input element shows and where.
    public var textInput: TextInputInfo?
    /// A description of the element's value (`accessibilityValue`, a slider's percentage).
    public var value: String?
    /// What happens on activation (`accessibilityHint`).
    public var hint: String?
    /// The developer identifier (`accessibilityIdentifier`).
    public var accessibilityIdentifier: String?
    /// A slider's range and current value, for `<input type=range>`.
    public var range: SemanticsRange?
    /// Whether the element can be incremented and decremented (steppers, sliders).
    public var isAdjustable = false
    /// Whether a static-looking element takes keyboard focus (`focusable` views, lists).
    public var isFocusable = false
    /// A heading's level (1 to 6; nil for the default), from `accessibilityHeading`.
    public var headingLevel: Int?
    /// Whether the element's content changes on its own (`updatesFrequently`): a live region.
    public var isLive = false
    /// A longer description (`help`), exposed as the element's title.
    public var description: String?
    /// The names of the custom actions assistive technology can perform (`performAccessibilityAction`).
    public var customActions: [String] = []
    /// Whether the element is selected (`isSelected`).
    public var isSelected: Bool?
    /// Whether the element takes input (a disabled control's `notEnabled` trait: `aria-disabled`).
    public var isEnabled = true
    /// Rotors (`accessibilityRotor`): named lists of entries pointing at other elements.
    public var rotors: [SemanticsRotor] = []
    /// A segmented control's or radio group's choices, in order (radios in the browser).
    public var choices: [SemanticsChoice] = []

    public init(role: Role, label: String, frame: CGRect, identifier: Int, isOn: Bool? = nil, textInput: TextInputInfo? = nil) {
        self.role = role
        self.label = label
        self.frame = frame
        self.identifier = identifier
        self.isOn = isOn
        self.textInput = textInput
    }
}

public struct SemanticsRange: Equatable, Sendable {
    public var minimum: Double, maximum: Double, value: Double, step: Double?
    public init(minimum: Double, maximum: Double, value: Double, step: Double? = nil) {
        self.minimum = minimum; self.maximum = maximum; self.value = value; self.step = step
    }
}

/// One choice of a segmented control or radio group: its title, whether it is the selected
/// one, whether it can be chosen, and its frame relative to the group's.
public struct SemanticsChoice: Equatable, Sendable {
    public var label: String
    public var isSelected: Bool
    public var isEnabled: Bool
    public var frame: CGRect
    public init(label: String, isSelected: Bool, isEnabled: Bool = true, frame: CGRect = .zero) {
        self.label = label
        self.isSelected = isSelected
        self.isEnabled = isEnabled
        self.frame = frame
    }
}

/// A rotor: a named list of entries, each pointing at an element (by identifier) when resolved.
public struct SemanticsRotor: Equatable, Sendable {
    public struct Entry: Equatable, Sendable {
        public var label: String
        public var target: Int?
        public init(label: String, target: Int?) {
            self.label = label
            self.target = target
        }
    }
    public var label: String
    public var entries: [Entry]
    public init(label: String, entries: [Entry]) {
        self.label = label
        self.entries = entries
    }
}
