// Redaction: `redacted(reason:)` replaces text and images with placeholders, `privacySensitive`
// marks views the privacy reason hides, `unredacted` opts out. Docs/elements/Redaction.md.

/// The reasons a view is redacted; the environment's `redactionReasons`.
public struct RedactionReasons: OptionSet, Sendable, Hashable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    /// Text and images become placeholder bars.
    public static let placeholder = RedactionReasons(rawValue: 1 << 0)
    /// Views marked `privacySensitive` become placeholders.
    public static let privacy = RedactionReasons(rawValue: 1 << 1)
    /// The data is stale; SwiftUI draws it as it is, and so does this.
    public static let invalidated = RedactionReasons(rawValue: 1 << 2)
}

package struct RedactionReasonsKey: EnvironmentKey {
    package static let defaultValue = RedactionReasons()
}

package struct PrivacySensitiveKey: EnvironmentKey {
    package static let defaultValue = false
}

package struct PlaceholderInkKey: EnvironmentKey {
    package static let defaultValue: Color? = nil
}

extension EnvironmentValues {
    /// The colour a control gives its label's placeholder bars, alpha included (a prominent
    /// button's white, a segment's title ink); nil: the placeholder ink.
    package var _placeholderInk: Color? {
        get { self[PlaceholderInkKey.self] }
        set { self[PlaceholderInkKey.self] = newValue }
    }

    /// The reasons to apply redaction to content.
    public var redactionReasons: RedactionReasons {
        get { self[RedactionReasonsKey.self] }
        set { self[RedactionReasonsKey.self] = newValue }
    }

    package var _isPrivacySensitive: Bool {
        get { self[PrivacySensitiveKey.self] }
        set { self[PrivacySensitiveKey.self] = newValue }
    }

    /// Whether text lays out as a placeholder (every character at the placeholder advance,
    /// spaces at their own): the placeholder reason on content that is not privacy-sensitive
    /// (measured: a `privacySensitive` text under `.placeholder` alone draws as itself).
    ///
    /// Under the privacy reason, sensitive content takes the placeholder layout too, wherever the
    /// mark sits (redacted/privacy-nesting, macOS 27.0.1: "Bordered" is 50.5 wide inside a marked
    /// stack and its bar 50 marked itself), except while the `privacySensitive` modifier measures
    /// it as it is unredacted for its own frame (`_PrivacyMeasurement`).
    package var _usesPlaceholderLayout: Bool {
        if redactionReasons.contains(.placeholder) && !_isPrivacySensitive { return true }
        return redactionReasons.contains(.privacy) && _isPrivacySensitive && !_PrivacyMeasurement.unredacted
    }

    /// Whether text and images draw as placeholder bars: the placeholder layout, or the privacy
    /// reason on privacy-sensitive content.
    package var _drawsPlaceholders: Bool {
        _usesPlaceholderLayout || (redactionReasons.contains(.privacy) && _isPrivacySensitive)
    }

    /// The placeholder's ink: 13.7 % black (light) or white (dark) on macOS, measured on
    /// `redacted/placeholder`; 41/255 on iOS (ios/redacted/controls). A control's own colour
    /// for its label's bars comes first (`_placeholderInk`).
    package var _placeholderColor: RGBA { _placeholderInk?.resolve(in: self) ?? _ink(platformProfile.metrics.placeholderInkAlpha) }
}

extension View {
    /// Adds the given reasons to the environment's redaction reasons.
    nonisolated public func redacted(reason: RedactionReasons) -> some View {
        transformEnvironment(\.redactionReasons) { $0.formUnion(reason) }
    }

    /// Removes any redaction applied by an ancestor.
    nonisolated public func unredacted() -> some View {
        environment(\.redactionReasons, RedactionReasons())
    }

    /// Marks the view as containing sensitive data, redacted under the privacy reason: the
    /// content takes the placeholder layout, centred in the size it has unredacted, which the
    /// view keeps (Docs/elements/Redaction.md, "Where privacySensitive sits").
    nonisolated public func privacySensitive(_ sensitive: Bool = true) -> some View {
        environment(\._isPrivacySensitive, sensitive).modifier(_PrivacySensitiveLayout(sensitive: sensitive))
    }
}

/// The placeholder bar for one text line: the font's cap height rounded up to the half point,
/// standing on the baseline, with corners a fifth of that height (measured 2026-09-04: 9.5 pt
/// at 13 pt, 16 pt at the 22 pt title).
package enum _Placeholder {
    /// The advance every character takes in a placeholder layout, spaces included, measured
    /// per point size (`redacted/widths`, 2026-09-04; SF's optical sizes make it no fixed
    /// fraction of the size); sizes in between interpolate, beyond the ends scale. 6.293 at
    /// 13 pt: six characters are 38 wide, eleven 69 and thirteen 82 (`redacted/placeholder`,
    /// `redacted/views`, 2026-12-23), which leaves 6.292 to 6.295.
    private static let advances: [Advance] = [
        (11, 5.45), (13, 6.293), (17, 7.90), (22, 10.50), (26, 12.95),
    ]
    /// The rounded design's advance is wider (`redacted/fonts`, 2026-12-23: ten characters
    /// 59.5, 69, 87, 111 and 131 wide).
    private static let roundedAdvances: [Advance] = [
        (11, 5.95), (13, 6.90), (17, 8.70), (22, 11.10), (26, 13.10),
    ]
    /// Every other font — the monospaced and serif designs and any named family (Menlo,
    /// Georgia, Helvetica) — takes one narrower advance, whatever its own glyphs measure
    /// (`redacted/fonts`: 53.5, 62.5, 78, 101 and 117.5). Weight and italic change none of them.
    private static let otherAdvances: [Advance] = [
        (11, 5.35), (13, 6.25), (17, 7.80), (22, 10.10), (26, 11.75),
    ]

    /// The character a placeholder layout is made of: one per character of the text, with no
    /// break opportunities, so lines wrap by character as SwiftUI's do.
    package static let character: Character = "\u{2588}"

    private typealias Advance = (size: CGFloat, glyph: CGFloat)

    package static func advance(for font: ResolvedFont) -> CGFloat {
        let table = font.family == "system" ? advances : font.family == "system-rounded" ? roundedAdvances : otherAdvances
        let size = font.size
        if size <= table[0].size { return table[0].glyph * size / table[0].size }
        for i in 1..<table.count where size <= table[i].size {
            let a = table[i - 1], b = table[i]
            return a.glyph + (b.glyph - a.glyph) * (size - a.size) / (b.size - a.size)
        }
        let last = table[table.count - 1]
        return last.glyph * size / last.size
    }

    /// The width a string takes in a placeholder layout: one advance per character, rounded to
    /// the nearest half point (nine characters at 6.3 make 56.5, not the 57 the layouter's
    /// rounding of measured text would give).
    package static func width(of text: String, font: ResolvedFont) -> CGFloat {
        ((CGFloat(text.count) * advance(for: font)) * 2).rounded() / 2
    }

    /// The bar's height: the default design's cap height; 0.7036 of the size in the rounded
    /// design (15.5 at 22 pt where the default's is 16) and two thirds of it in every other font,
    /// whatever its own capitals measure (7.5, 9, 11.5, 15 and 17.5 at 11, 13, 17, 22 and 26 pt
    /// for the monospaced and serif designs and for Abel; `redacted/fonts`, 2026-12-23), each
    /// rounded up to the half point.
    package static func barHeight(for font: ResolvedFont, profile: PlatformProfile) -> CGFloat {
        let capHeight: CGFloat
        switch font.family {
        case "system":
            let measured = profile.systemFontMetrics(for: font).capHeight
            capHeight = measured > 0 ? measured : font.size * 0.7046
        case "system-rounded": capHeight = font.size * 0.7036
        default: capHeight = font.size * 0.666
        }
        return (capHeight * 2).rounded(.up) / 2
    }

    package static func bar(lineX: CGFloat, baseline: CGFloat, width: CGFloat, font: ResolvedFont, profile: PlatformProfile) -> (rect: CGRect, radius: CGFloat) {
        let height = barHeight(for: font, profile: profile)
        return (CGRect(x: lineX, y: baseline - height, width: width, height: height), height / 5)
    }
}

/// `privacySensitive(_:)`'s own frame (`PrivacySensitiveNode`): under the privacy reason the
/// marked view keeps the size its content has unredacted and centres the redacted content in it
/// (macOS 27.0.1: a text marked itself has a 56 pt frame around a 50 pt bar, a button an 80 pt
/// frame around a 74.5 pt bezel, a marked `VStack` 56 with its 50.5 pt text 2.75 in).
public struct _PrivacySensitiveLayout: Equatable {
    package let sensitive: Bool
    package init(sensitive: Bool) { self.sensitive = sensitive }
}

extension _PrivacySensitiveLayout: ViewModifier {
    public typealias Body = Never
    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        PrivacySensitiveNode(context)
    }
}

/// Set while a `privacySensitive` view measures its content as it is unredacted: sensitive
/// content then lays out plainly (`_usesPlaceholderLayout`). Layout runs on the main actor and
/// the flag is set and cleared within one synchronous measurement.
package enum _PrivacyMeasurement {
    nonisolated(unsafe) package static var unredacted = false
}
