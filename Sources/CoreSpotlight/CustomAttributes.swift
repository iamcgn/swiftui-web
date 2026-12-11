// The app's own Spotlight attributes: a key it names, with whether search matches it, and the
// value an item's attribute set holds for it. Search never runs on the web, so the flags are
// kept as the app set them and the values are only read back by the app.

/// An attribute the app defines for its searchable items.
open class CSCustomAttributeKey: @unchecked Sendable, Hashable {
    /// The attribute's name.
    public let keyName: String
    /// Whether search matches the attribute's values.
    public let isSearchable: Bool
    /// Whether search matches the values without the query naming the attribute.
    public let isSearchableByDefault: Bool
    /// Whether each value belongs to one item.
    public let isUnique: Bool
    /// Whether the attribute holds a list of values.
    public let isMultiValued: Bool

    /// A searchable key named `keyName`; nil for a name Spotlight can't take (empty, or with a
    /// colon or a leading underscore, which Apple reserves).
    public convenience init?(keyName: String) {
        self.init(keyName: keyName, searchable: true, searchableByDefault: false, unique: false, multiValued: false)
    }

    public init?(keyName: String, searchable: Bool, searchableByDefault: Bool, unique: Bool, multiValued: Bool) {
        guard !keyName.isEmpty, !keyName.contains(":"), !keyName.hasPrefix("_") else { return nil }
        self.keyName = keyName
        isSearchable = searchable
        isSearchableByDefault = searchableByDefault
        isUnique = unique
        isMultiValued = multiValued
    }

    public static func == (lhs: CSCustomAttributeKey, rhs: CSCustomAttributeKey) -> Bool { lhs.keyName == rhs.keyName }
    public func hash(into hasher: inout Hasher) { hasher.combine(keyName) }
}

extension CSSearchableItemAttributeSet {
    /// Sets the item's value for one of the app's attributes; nil removes it.
    public func setValue(_ value: Any?, forCustomKey key: CSCustomAttributeKey) {
        customValues[key.keyName] = value
    }

    /// The item's value for one of the app's attributes.
    public func value(forCustomKey key: CSCustomAttributeKey) -> Any? {
        customValues[key.keyName]
    }
}
