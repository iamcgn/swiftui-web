// Font traits switched on and off, an explicit point size, and resolving a font against a
// context (Docs/elements/Text.md, "Fonts"): `Font.Context` and `Font.Resolved`.

extension Font {
    /// The font iOS text uses when nothing sets one: the body text style.
    public static let `default` = Font.body

    /// Turns the bold trait on or off.
    public func bold(_ isActive: Bool) -> Font { var f = self; f.modifiers.bold = isActive; return f }
    /// Turns the italic trait on or off.
    public func italic(_ isActive: Bool) -> Font { var f = self; f.modifiers.italic = isActive; return f }
    /// Turns the monospaced design on or off.
    public func monospaced(_ isActive: Bool) -> Font { var f = self; f.modifiers.monospaced = isActive; return f }
    /// Turns small capitals on or off, for lowercase and uppercase letters alike.
    public func smallCaps(_ isActive: Bool) -> Font {
        var f = self
        f.modifiers.lowercaseSmallCaps = isActive
        f.modifiers.uppercaseSmallCaps = isActive
        return f
    }
    /// Turns small capitals for lowercase letters on or off.
    public func lowercaseSmallCaps(_ isActive: Bool) -> Font { var f = self; f.modifiers.lowercaseSmallCaps = isActive; return f }
    /// Turns small capitals for uppercase letters on or off.
    public func uppercaseSmallCaps(_ isActive: Bool) -> Font { var f = self; f.modifiers.uppercaseSmallCaps = isActive; return f }
    /// The same font at a point size of its own; a text style no longer scales it.
    public func pointSize(_ size: CGFloat) -> Font { var f = self; f.modifiers.pointSize = size; return f }

    /// What a font resolves against: the platform's text styles, the Dynamic Type size and the
    /// legibility weight. Read one from `EnvironmentValues.fontResolutionContext`.
    public struct Context: Hashable, Sendable, CustomDebugStringConvertible {
        package var profile: PlatformProfile
        package var dynamicTypeSize: DynamicTypeSize
        package var legibilityWeight: LegibilityWeight?

        package init(profile: PlatformProfile, dynamicTypeSize: DynamicTypeSize, legibilityWeight: LegibilityWeight?) {
            self.profile = profile
            self.dynamicTypeSize = dynamicTypeSize
            self.legibilityWeight = legibilityWeight
        }

        public static func == (a: Context, b: Context) -> Bool {
            a.profile.name == b.profile.name && a.dynamicTypeSize == b.dynamicTypeSize && a.legibilityWeight == b.legibilityWeight
        }

        public func hash(into hasher: inout Hasher) {
            hasher.combine(profile.name)
            hasher.combine(dynamicTypeSize)
            hasher.combine(legibilityWeight)
        }

        public var debugDescription: String {
            "Font.Context(profile: \(profile.name), dynamicTypeSize: \(dynamicTypeSize.rawValue))"
        }
    }

    /// A font resolved against a context: its point size, weight, width, leading and traits.
    public struct Resolved: Hashable, Sendable {
        public let pointSize: CGFloat
        public let weight: Font.Weight
        public let width: Font.Width
        public let leading: Font.Leading
        /// The weight is semibold or heavier, or the bold trait is on.
        public let isBold: Bool
        public let isItalic: Bool
        public let isMonospaced: Bool
        public let isLowercaseSmallCaps: Bool
        public let isUppercaseSmallCaps: Bool
        /// Small capitals for lowercase and uppercase letters alike.
        public var isSmallCaps: Bool { isLowercaseSmallCaps && isUppercaseSmallCaps }
    }

    /// Resolves the font against a context.
    public func resolve(in context: Context) -> Resolved {
        // As text draws it: the profile's text styles at the Dynamic Type size.
        let font = resolve(profile: context.profile, dynamicTypeSize: context.dynamicTypeSize)
        return Resolved(pointSize: font.size, weight: font.weight, width: modifiers.width ?? .standard,
                        leading: modifiers.leading ?? .standard,
                        isBold: modifiers.bold || font.weight.value >= Font.Weight.semibold.value,
                        isItalic: font.italic, isMonospaced: font.family == "system-monospaced",
                        isLowercaseSmallCaps: modifiers.lowercaseSmallCaps, isUppercaseSmallCaps: modifiers.uppercaseSmallCaps)
    }
}

extension EnvironmentValues {
    /// What fonts in this environment resolve against.
    public var fontResolutionContext: Font.Context {
        Font.Context(profile: platformProfile, dynamicTypeSize: dynamicTypeSize, legibilityWeight: legibilityWeight)
    }
}
