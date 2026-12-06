// How a parameter is edited when the system asks for it: the keyboard a text parameter types
// with, the names a Boolean parameter shows, whether a date parameter takes a date or a time.
// Nothing on the web asks for a parameter, so these are kept on the parameter for the app to
// read and change nothing else. Also the sort an entity property query asks for.
import WebFoundation   // Foundation, with LocalizedStringResource on wasm and Linux

extension String {
    /// How the system's text field types a text parameter.
    public struct IntentInputOptions: Hashable, Sendable {
        /// The keyboard the field shows.
        public enum KeyboardType: Hashable, Sendable {
            case `default`
            case asciiCapable
            case numbersAndPunctuation
            case URL
            case numberPad
        }

        /// Which letters the field capitalizes.
        public enum CapitalizationType: Hashable, Sendable {
            case none
            case words
            case sentences
            case allCharacters
        }

        public var keyboardType: KeyboardType
        public var capitalizationType: CapitalizationType
        public var multiline: Bool
        public var autocorrect: Bool?
        public var smartQuotes: Bool?
        public var smartDashes: Bool?

        public init(keyboardType: KeyboardType = .default, capitalizationType: CapitalizationType = .sentences,
                    multiline: Bool = false, autocorrect: Bool? = nil, smartQuotes: Bool? = nil, smartDashes: Bool? = nil) {
            self.keyboardType = keyboardType
            self.capitalizationType = capitalizationType
            self.multiline = multiline
            self.autocorrect = autocorrect
            self.smartQuotes = smartQuotes
            self.smartDashes = smartDashes
        }
    }
}

extension Bool {
    /// The names a Boolean parameter shows for true and false ("On" and "Off").
    public struct IntentDisplayName: @unchecked Sendable {
        public var `true`: LocalizedStringResource
        public var `false`: LocalizedStringResource

        public init(true trueName: LocalizedStringResource, false falseName: LocalizedStringResource) {
            self.true = trueName
            self.false = falseName
        }
    }
}

extension IntentParameter {
    /// Whether a date parameter takes a date, a time of day, or both.
    public enum DateKind: Hashable, Sendable {
        case date
        case time
        case dateTime
    }
}

extension IntentParameter where Value.ValueType == String {
    /// A text parameter typed with `inputOptions`.
    public convenience init(title: LocalizedStringResource = "", description: LocalizedStringResource? = nil,
                            default defaultValue: Value.UnwrappedType? = nil, inputOptions: String.IntentInputOptions,
                            requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        self.init(title: title, description: description, default: defaultValue, requestValueDialog: requestValueDialog,
                  inputConnectionBehavior: inputConnectionBehavior)
        self.inputOptions = inputOptions
    }
}

extension IntentParameter where Value.ValueType == Bool {
    /// A Boolean parameter that shows `displayName`'s names for its values.
    public convenience init(title: LocalizedStringResource = "", description: LocalizedStringResource? = nil,
                            default defaultValue: Value.UnwrappedType? = nil, displayName: Bool.IntentDisplayName,
                            requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        self.init(title: title, description: description, default: defaultValue, requestValueDialog: requestValueDialog,
                  inputConnectionBehavior: inputConnectionBehavior)
        self.displayName = displayName
    }
}

extension IntentParameter where Value.ValueType == Date {
    /// A date parameter that takes a date, a time or both.
    public convenience init(title: LocalizedStringResource = "", description: LocalizedStringResource? = nil,
                            default defaultValue: Value.UnwrappedType? = nil, kind: DateKind,
                            requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        self.init(title: title, description: description, default: defaultValue, requestValueDialog: requestValueDialog,
                  inputConnectionBehavior: inputConnectionBehavior)
        self.dateKind = kind
    }
}

/// The order an entity property query sorts its results in: by one property, up or down.
public struct EntityQuerySort<Entity: AppEntity>: @unchecked Sendable {
    /// Which way a sort runs.
    public enum Ordering: Hashable, Sendable {
        case ascending
        case descending
    }

    /// The property to sort by.
    public let by: PartialKeyPath<Entity>
    /// Which way the sort runs.
    public let order: Ordering

    public init(by: PartialKeyPath<Entity>, order: Ordering = .ascending) {
        self.by = by
        self.order = order
    }
}

extension IntentModes {
    public typealias RawValue = Int
    public typealias Element = IntentModes
    public typealias ArrayLiteralElement = IntentModes
}
