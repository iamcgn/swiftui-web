// The attributed forms of the number styles (`1234.5.formatted(.number.attributed)`): the same
// text as the plain style, with Foundation's number-format attributes marking its integer and
// fraction digits (`numberPart`) and its separators, sign, percent sign and currency symbol
// (`numberSymbol`), so an app can style the parts (a smaller currency symbol, faded decimals).
#if os(WASI)

extension AttributeScopes.FoundationAttributes {
    /// The attributes a number style's attributed form marks its text with.
    public enum NumberFormatAttributes {
        /// Which digits of the number a run holds.
        public enum NumberPartAttribute: AttributedStringKey {
            public enum NumberPart: Int, Codable, Hashable, Sendable { case integer, fraction }
            public typealias Value = NumberPart
            public static let name = "Foundation.NumberFormatPart"
        }
        /// Which symbol of the number a run is.
        public enum SymbolAttribute: AttributedStringKey {
            public enum Symbol: Int, Codable, Hashable, Sendable { case groupingSeparator, decimalSeparator, currency, percent, sign }
            public typealias Value = Symbol
            public static let name = "Foundation.NumberFormatSymbol"
        }
    }

    public var numberPart: NumberFormatAttributes.NumberPartAttribute { fatalError("an attribute key path, never instantiated") }
    public var numberSymbol: NumberFormatAttributes.SymbolAttribute { fatalError("an attribute key path, never instantiated") }
}

/// `text`, a number style's output, with its parts marked.
package func _attributedNumber(_ text: String, decimal: String = ".", grouping: String = ",") -> AttributedString {
    typealias Part = AttributeScopes.FoundationAttributes.NumberFormatAttributes.NumberPartAttribute
    typealias Symbol = AttributeScopes.FoundationAttributes.NumberFormatAttributes.SymbolAttribute
    let characters = Array(text)
    func isDigit(_ index: Int) -> Bool { characters.indices.contains(index) && characters[index].isASCII && characters[index].isNumber }
    // A currency symbol, with any letters joined to it ("CA$", "US$", "€").
    var currency = Set<Int>()
    for (index, character) in characters.enumerated() where character.unicodeScalars.contains(where: { $0.properties.generalCategory == .currencySymbol }) {
        currency.insert(index)
        var before = index - 1
        while before >= 0, characters[before].isLetter { currency.insert(before); before -= 1 }
        var after = index + 1
        while after < characters.count, characters[after].isLetter { currency.insert(after); after += 1 }
    }
    var result = AttributedString()
    var pending = ""
    var pendingAttributes = AttributeContainer()
    func flush() {
        guard !pending.isEmpty else { return }
        result.append(AttributedString(pending, attributes: pendingAttributes))
        pending = ""
    }
    var seenDecimal = false
    var inExponent = false
    for (index, character) in characters.enumerated() {
        var attributes = AttributeContainer()
        if isDigit(index) {
            if !inExponent { attributes[Part.self] = seenDecimal ? .fraction : .integer }
        } else if String(character) == grouping, !seenDecimal, isDigit(index - 1), isDigit(index + 1) {
            attributes[Symbol.self] = .groupingSeparator
            attributes[Part.self] = .integer
        } else if String(character) == decimal, !seenDecimal, !inExponent, isDigit(index - 1) || isDigit(index + 1) {
            attributes[Symbol.self] = .decimalSeparator
            seenDecimal = true
        } else if (character == "E" || character == "e"), isDigit(index - 1) {
            inExponent = true
        } else if character == "-" || character == "+" || character == "\u{2212}" {
            if !inExponent { attributes[Symbol.self] = .sign }
        } else if character == "%" {
            attributes[Symbol.self] = .percent
        } else if currency.contains(index) {
            attributes[Symbol.self] = .currency
        }
        if attributes != pendingAttributes { flush(); pendingAttributes = attributes }
        pending.append(character)
    }
    flush()
    return result
}

/// The attributed form of an integer style, its percent style or its currency style.
extension IntegerFormatStyle {
    public struct Attributed: FormatStyle {
        let render: _NumberFormatting
        init(core: _NumberFormatting) { render = core }
        public func format(_ value: Value) -> AttributedString { _attributedNumber(render.format(value), decimal: render.decimalSeparator, grouping: render.groupingSeparator) }
        public func locale(_ locale: Locale) -> Self { self }
    }
    /// The same text, its parts marked by the number-format attributes.
    public var attributed: Attributed { Attributed(core: core) }
}
extension IntegerFormatStyle.Percent {
    public var attributed: IntegerFormatStyle.Attributed { IntegerFormatStyle.Attributed(core: core) }
}
extension IntegerFormatStyle.Currency {
    public var attributed: IntegerFormatStyle.Attributed { IntegerFormatStyle.Attributed(core: core) }
}

/// The attributed form of a floating-point style, its percent style or its currency style.
extension FloatingPointFormatStyle {
    public struct Attributed: FormatStyle {
        let render: _NumberFormatting
        init(core: _NumberFormatting) { render = core }
        public func format(_ value: Value) -> AttributedString { _attributedNumber(render.format(Double(value)), decimal: render.decimalSeparator, grouping: render.groupingSeparator) }
        public func locale(_ locale: Locale) -> Self { self }
    }
    /// The same text, its parts marked by the number-format attributes.
    public var attributed: Attributed { Attributed(core: core) }
}
extension FloatingPointFormatStyle.Percent {
    public var attributed: FloatingPointFormatStyle.Attributed { FloatingPointFormatStyle.Attributed(core: core) }
}
extension FloatingPointFormatStyle.Currency {
    public var attributed: FloatingPointFormatStyle.Attributed { FloatingPointFormatStyle.Attributed(core: core) }
}
#endif
