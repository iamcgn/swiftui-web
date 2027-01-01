// Reading numbers back from text with a format style or a parse strategy, as Foundation's
// `Double("1,234.5", format: .number)` and `Int("25%", format: .percent)` do (decision 0017).
#if os(WASI)

extension BinaryInteger {
    /// The integer `strategy` reads from `value`.
    public init<S: WebFoundation.ParseStrategy>(_ value: S.ParseInput, strategy: S) throws where S.ParseOutput == Self {
        self = try strategy.parse(value)
    }
    /// The integer `format` reads from `value` ("1,234" is 1234); not lenient, the text must be
    /// written as the style writes it, as Foundation's strict parsing requires.
    public init(_ value: String, format: IntegerFormatStyle<Self>, lenient: Bool = true) throws {
        self = try IntegerParseStrategy(format: format, lenient: lenient).parse(value)
    }
    /// The integer a percentage reads as ("25%" is 25).
    public init(_ value: String, format: IntegerFormatStyle<Self>.Percent, lenient: Bool = true) throws {
        self = try IntegerParseStrategy(format: format, lenient: lenient).parse(value)
    }
    /// The integer a currency amount reads as ("$1,234" is 1234).
    public init(_ value: String, format: IntegerFormatStyle<Self>.Currency, lenient: Bool = true) throws {
        self = try IntegerParseStrategy(format: format, lenient: lenient).parse(value)
    }
}

extension BinaryFloatingPoint {
    /// The value `strategy` reads from `value`.
    public init<S: WebFoundation.ParseStrategy>(_ value: S.ParseInput, strategy: S) throws where S.ParseOutput == Self {
        self = try strategy.parse(value)
    }
    /// The value `format` reads from `value` ("1,234.5" is 1234.5); not lenient, the text must be
    /// written as the style writes it, as Foundation's strict parsing requires.
    public init(_ value: String, format: FloatingPointFormatStyle<Self>, lenient: Bool = true) throws {
        self = try FloatingPointParseStrategy(format: format, lenient: lenient).parse(value)
    }
    /// The fraction a percentage reads as ("25%" is 0.25).
    public init(_ value: String, format: FloatingPointFormatStyle<Self>.Percent, lenient: Bool = true) throws {
        self = try FloatingPointParseStrategy(format: format, lenient: lenient).parse(value)
    }
    /// The value a currency amount reads as ("$12.50" is 12.5).
    public init(_ value: String, format: FloatingPointFormatStyle<Self>.Currency, lenient: Bool = true) throws {
        self = try FloatingPointParseStrategy(format: format, lenient: lenient).parse(value)
    }
}

// A strategy made from its style, as `FloatingPointParseStrategy(format:lenient:)` is.
extension IntegerParseStrategy {
    public init<Value: BinaryInteger>(format: Format, lenient: Bool = true) where Format == IntegerFormatStyle<Value> { self.init(core: format.core, lenient: lenient) }
    public init<Value: BinaryInteger>(format: Format, lenient: Bool = true) where Format == IntegerFormatStyle<Value>.Percent { self.init(core: format.core, lenient: lenient) }
    public init<Value: BinaryInteger>(format: Format, lenient: Bool = true) where Format == IntegerFormatStyle<Value>.Currency { self.init(core: format.core, lenient: lenient) }
}
extension FloatingPointParseStrategy {
    public init<Value: BinaryFloatingPoint>(format: Format, lenient: Bool = true) where Format == FloatingPointFormatStyle<Value> { self.init(core: format.core, lenient: lenient) }
    public init<Value: BinaryFloatingPoint>(format: Format, lenient: Bool = true) where Format == FloatingPointFormatStyle<Value>.Percent { self.init(core: format.core, lenient: lenient) }
    public init<Value: BinaryFloatingPoint>(format: Format, lenient: Bool = true) where Format == FloatingPointFormatStyle<Value>.Currency { self.init(core: format.core, lenient: lenient) }
}
#endif
