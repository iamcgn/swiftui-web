// UIFont (Docs/elements/UIKit/UIFont.md): the system font by size and weight, the text styles
// at the default content size, and the vertical metrics UILabel lays out with, as UIKit reports
// them on an iPhone (UIFontMetricsTable, generated from Fixtures/Goldens/uikit/font-metrics.json).

/// A font as UIKit describes it: a resolved font for the text engine plus UIKit's metrics.
public final class UIFont: UIObjectBase, @unchecked Sendable {
    /// A weight of the system font.
    public struct Weight: Hashable, Sendable, RawRepresentable {
        public let rawValue: CGFloat
        public init(rawValue: CGFloat) { self.rawValue = rawValue }
        public init(_ rawValue: CGFloat) { self.rawValue = rawValue }
        public static let ultraLight = Weight(-0.8)
        public static let thin = Weight(-0.6)
        public static let light = Weight(-0.4)
        public static let regular = Weight(0)
        public static let medium = Weight(0.23)
        public static let semibold = Weight(0.3)
        public static let bold = Weight(0.4)
        public static let heavy = Weight(0.56)
        public static let black = Weight(0.62)

        /// The CSS weight (100…900) the text engine uses.
        public var css: Int {
            switch rawValue {
            case ..<(-0.7): return 100
            case ..<(-0.5): return 200
            case ..<(-0.2): return 300
            case ..<0.115: return 400
            case ..<0.265: return 500
            case ..<0.35: return 600
            case ..<0.48: return 700
            case ..<0.59: return 800
            default: return 900
            }
        }
    }

    /// The text styles, sized for the default (large) content size category.
    public struct TextStyle: Hashable, Sendable, RawRepresentable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let largeTitle = TextStyle(rawValue: "UICTFontTextStyleTitle0")
        public static let title1 = TextStyle(rawValue: "UICTFontTextStyleTitle1")
        public static let title2 = TextStyle(rawValue: "UICTFontTextStyleTitle2")
        public static let title3 = TextStyle(rawValue: "UICTFontTextStyleTitle3")
        public static let headline = TextStyle(rawValue: "UICTFontTextStyleHeadline")
        public static let subheadline = TextStyle(rawValue: "UICTFontTextStyleSubhead")
        public static let body = TextStyle(rawValue: "UICTFontTextStyleBody")
        public static let callout = TextStyle(rawValue: "UICTFontTextStyleCallout")
        public static let footnote = TextStyle(rawValue: "UICTFontTextStyleFootnote")
        public static let caption1 = TextStyle(rawValue: "UICTFontTextStyleCaption1")
        public static let caption2 = TextStyle(rawValue: "UICTFontTextStyleCaption2")

        /// Size and weight at the large content size (Apple's HIG typography table).
        var metrics: (size: CGFloat, weight: Weight, style: FontTextStyle) {
            switch self {
            case .largeTitle: return (34, .regular, .largeTitle)
            case .title1: return (28, .regular, .title)
            case .title2: return (22, .regular, .title2)
            case .title3: return (20, .regular, .title3)
            case .headline: return (17, .semibold, .headline)
            case .subheadline: return (15, .regular, .subheadline)
            case .callout: return (16, .regular, .callout)
            case .footnote: return (13, .regular, .footnote)
            case .caption1: return (12, .regular, .caption)
            case .caption2: return (11, .regular, .caption2)
            default: return (17, .regular, .body)
            }
        }

        /// The style's name in the measured tables.
        var tableName: String {
            switch self {
            case .largeTitle: return "largeTitle"
            case .title1: return "title"
            case .title2: return "title2"
            case .title3: return "title3"
            case .headline: return "headline"
            case .subheadline: return "subheadline"
            case .callout: return "callout"
            case .footnote: return "footnote"
            case .caption1: return "caption"
            case .caption2: return "caption2"
            default: return "body"
            }
        }
    }

    /// The font as the text engine measures and paints it.
    public let resolved: ResolvedFont
    /// The family of the bundled font `init(name:size:)` found in the catalog, read there on the
    /// main actor so that the name can be read from any thread.
    private(set) var bundledFamily: String?
    public let weight: Weight
    /// The text style this font was made for, if any (`preferredFont(forTextStyle:)`).
    public let textStyle: TextStyle?
    /// The content size category a text style font was scaled for (`adjustsFontForContentSizeCategory`).
    let scaledCategory: UIContentSizeCategory?

    init(resolved: ResolvedFont, weight: Weight, textStyle: TextStyle? = nil, scaledCategory: UIContentSizeCategory? = nil) {
        self.resolved = resolved
        self.weight = weight
        self.textStyle = textStyle
        self.scaledCategory = scaledCategory
        super.init()
    }

    #if canImport(ObjectiveC)
    public override func isEqual(_ object: Any?) -> Bool { (object as? UIFont)?.resolved == resolved }
    public override var hash: Int { resolved.hashValue }
    #endif

    // MARK: Factories

    /// The standard sizes iOS gives (in points): a label's 17, a button's 18, the system font's
    /// 14 and the small system font's 12.
    public static var labelFontSize: CGFloat { 17 }
    public static var buttonFontSize: CGFloat { 18 }
    public static var systemFontSize: CGFloat { 14 }
    public static var smallSystemFontSize: CGFloat { 12 }

    public static func systemFont(ofSize size: CGFloat, weight: Weight = .regular) -> UIFont {
        UIFont(resolved: ResolvedFont(family: "system", size: size, weight: FontWeight(weight.css), italic: false, textStyle: nil, profile: "iOS"), weight: weight)
    }

    /// SF Semibold, as iOS resolves the bold system font (`systemFont(ofSize:weight: .bold)` is Bold).
    public static func boldSystemFont(ofSize size: CGFloat) -> UIFont { systemFont(ofSize: size, weight: .semibold) }

    public static func italicSystemFont(ofSize size: CGFloat) -> UIFont {
        UIFont(resolved: ResolvedFont(family: "system", size: size, weight: .regular, italic: true, textStyle: nil, profile: "iOS"), weight: .regular)
    }

    public static func monospacedSystemFont(ofSize size: CGFloat, weight: Weight) -> UIFont {
        UIFont(resolved: ResolvedFont(family: "system-monospaced", size: size, weight: FontWeight(weight.css), italic: false, textStyle: nil, profile: "iOS"), weight: weight)
    }

    /// The system font with tabular figures (every digit on one advance; uikit/label/tabular).
    public static func monospacedDigitSystemFont(ofSize size: CGFloat, weight: Weight) -> UIFont {
        UIFont(resolved: ResolvedFont(family: "system", size: size, weight: FontWeight(weight.css), italic: false, textStyle: nil, profile: "iOS", tabularDigits: true), weight: weight)
    }

    public static func preferredFont(forTextStyle style: TextStyle) -> UIFont {
        let m = style.metrics
        return UIFont(resolved: ResolvedFont(family: "system", size: m.size, weight: FontWeight(m.weight.css), italic: false, textStyle: m.style, profile: "iOS"),
                      weight: m.weight, textStyle: style)
    }

    /// A text style's font at another weight (UIKit: the style's descriptor with a weight
    /// trait), keeping the style's line metrics: the sidebar header is the body style at
    /// medium (uikit/collection/sidebar, a 24.5 pt label).
    public static func preferredFont(forTextStyle style: TextStyle, weight: Weight) -> UIFont {
        let m = style.metrics
        return UIFont(resolved: ResolvedFont(family: "system", size: m.size, weight: FontWeight(weight.css), italic: false, textStyle: m.style, weightOverridden: true, profile: "iOS"),
                      weight: weight, textStyle: style)
    }

    /// A bundled font by its PostScript, full or family name (the scene's asset catalog;
    /// `scripts/assets.py` lists the font files), or any family name the host can draw.
    /// Callable from any context, as UIKit's is (UIFontMetrics.swift's `familyNames` says why).
    public convenience init?(name: String, size: CGFloat) {
        let resource = MainActor.assumeIsolated { UIKitScene.shared.assetCatalog.font(named: name) }
        self.init(resolved: ResolvedFont(family: resource?.postScriptName ?? name, size: size, weight: .regular, italic: false, textStyle: nil, profile: "iOS"), weight: .regular)
        bundledFamily = resource?.family
    }

    /// The bundled font behind a custom family, if the catalog has it, else a font iOS ships
    /// whose metrics are known here.
    var customResource: FontResource? {
        guard !resolved.family.hasPrefix("system") else { return nil }
        return MainActor.assumeIsolated { UIKitScene.shared.assetCatalog.font(named: resolved.family) } ?? Self.installedFonts[resolved.family]
    }

    /// Fonts iOS ships that the browser has too, with their iOS metrics (Helvetica 12, the
    /// text view's default: ascender 11.04, descender 2.76, 13.8 pt lines, measured on
    /// uikit/textview/looks; the browser draws its own Helvetica or a stand-in).
    nonisolated static let installedFonts: [String: FontResource] = [
        "Helvetica": FontResource(postScriptName: "Helvetica", family: "Helvetica", file: "", unitsPerEm: 2048, ascender: 1884.2, descender: -471, lineGap: 0, capHeight: 1469, xHeight: 1071),
    ]

    /// The same face at another size: a plain font, as UIKit returns (a text style's metrics
    /// belong to its own size).
    public func withSize(_ size: CGFloat) -> UIFont {
        var font = resolved
        font.size = size
        font.textStyle = nil
        let sized = UIFont(resolved: font, weight: weight, textStyle: nil)
        sized.bundledFamily = bundledFamily
        return sized
    }

    // MARK: Metrics (Docs/elements/UIKit/UIFont.md)

    public var pointSize: CGFloat { resolved.size }
    /// The family of a bundled font as its file names it ("Abel" for Abel-Regular), else the
    /// name the font was made with.
    public var familyName: String {
        if resolved.family.hasPrefix("system") { return ".AppleSystemUIFont" }
        if let bundledFamily { return bundledFamily }
        // The asset catalog is the main actor's, which a page's code always runs on; elsewhere,
        // as in a test off the main actor, only the fonts iOS ships are known by their files.
        #if os(WASI)
        let bundled = customResource
        #else
        let bundled = Self.installedFonts[resolved.family]
        #endif
        return bundled?.family ?? resolved.family
    }
    /// The PostScript name of a bundled font ("Abel-Regular"), else the name it was made with.
    public var fontName: String { resolved.family.hasPrefix("system") ? familyName : resolved.family }

    /// A text style's measured metrics (nil for a sized font or a style scaled to another category).
    private var styleMetrics: UIFontMetricsTable.TextStyleMetrics? {
        guard let textStyle else { return nil }
        if let scaledCategory { return UIFontMetricsTable.scaledTextStyles[textStyle.tableName]?[scaledCategory.shortName] }
        return UIFontMetricsTable.textStyles[textStyle.tableName]
    }

    /// SF's hhea ratios of the point size for a sized font (SF Mono shares them; measured on
    /// uikit/label/fonts); a text style's own values; a bundled font's hhea table through the
    /// asset catalog.
    public var ascender: CGFloat {
        if let styleMetrics { return weightedStyle ? pointSize * 18.3257517737745 / 17 : styleMetrics.ascender }
        if let custom = customResource { return pointSize * custom.ascender / custom.unitsPerEm }
        return pointSize * UIFontMetricsTable.ascender
    }
    /// Negative, as UIKit reports it.
    public var descender: CGFloat {
        if let styleMetrics { return weightedStyle ? -pointSize * 5.961357601225502 / 17 : styleMetrics.descender }
        if let custom = customResource { return pointSize * custom.descender / custom.unitsPerEm }
        return -pointSize * UIFontMetricsTable.descender
    }

    /// A text style at a heavier weight than its own takes SF's medium-and-up ascent and
    /// descent (the headline's at 17: 18.326 / -5.961 against the body's 18.358 / -5.929) and
    /// the weight's x-height, keeping the style's size and leading (`style:body:w500` recorded
    /// on the simulator).
    private var weightedStyle: Bool { resolved.weightOverridden && weight.css >= 500 }
    public var capHeight: CGFloat {
        if let styleMetrics { return styleMetrics.capHeight }
        if let custom = customResource { return pointSize * custom.capHeight / custom.unitsPerEm }
        return pointSize * UIFontMetricsTable.capHeight
    }
    /// Per weight and size: SF's optical sizes lower the x-height from 18 pt up.
    public var xHeight: CGFloat {
        if let styleMetrics, !weightedStyle { return styleMetrics.xHeight }
        if let custom = customResource { return pointSize * custom.xHeight / custom.unitsPerEm }
        // SF Mono's regular face has its own x-height (1083/2048 at 15 pt, uikit/label/fonts).
        if resolved.family == "system-monospaced", weight.css == 400 { return pointSize * 1083 / 2048 }
        let table = UIFontMetricsTable.xHeight[weight.css] ?? UIFontMetricsTable.xHeight[400]!
        let index = min(max(Int(pointSize.rounded()) - 6, 0), table.count - 1)
        return pointSize * CGFloat(table[index]) / 2048
    }
    /// Zero for a sized font; a text style's leading spaces its lines (caption2's is negative);
    /// a bundled font's line gap.
    public var leading: CGFloat {
        if let styleMetrics { return styleMetrics.leading }
        if let custom = customResource { return pointSize * custom.lineGap / custom.unitsPerEm }
        return 0
    }
    /// Ascender minus descender, unrounded, for every font.
    public var lineHeight: CGFloat { ascender - descender }

    /// The height a UILabel takes for `lines` lines: the line heights plus the leadings between
    /// them, rounded up to the pixel (20.5 for one 17 pt line, 41 for two; body 24.5 and 50.5).
    func labelHeight(lines: Int, scale: CGFloat) -> CGFloat {
        (lineHeight * CGFloat(lines) + leading * CGFloat(lines - 1)).roundedUp(to: scale)
    }
}

/// A description of a font: here the font it was read from, so `withDesign(_:)` and
/// `withSize(_:)` give back a font the text engine can draw (`UIFont(descriptor:size:)`).
/// Descriptors compare and hash by the font they describe, as UIKit's NSObject descriptors do
/// (StyledTextKit keys its fonts by descriptor).
public final class UIFontDescriptor: UIObjectBase {
    /// The font this descriptor describes.
    let font: UIFont
    /// The attributes it was made from, beyond the font (`fontAttributes`).
    private var attributes: [AttributeName: Any] = [:]

    init(font: UIFont) {
        self.font = font
        super.init()
    }

    #if canImport(ObjectiveC)
    public override func isEqual(_ object: Any?) -> Bool { (object as? UIFontDescriptor)?.font == font }
    public override var hash: Int { font.hash }
    #endif

    /// A key in a descriptor's attributes.
    public struct AttributeName: Hashable, Sendable, RawRepresentable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public init(_ rawValue: String) { self.rawValue = rawValue }
        public static let family = AttributeName("NSFontFamilyAttribute")
        public static let name = AttributeName("NSFontNameAttribute")
        public static let face = AttributeName("NSFontFaceAttribute")
        public static let size = AttributeName("NSFontSizeAttribute")
        public static let visibleName = AttributeName("NSFontVisibleNameAttribute")
        public static let matrix = AttributeName("NSCTFontMatrixAttribute")
        public static let characterSet = AttributeName("NSCTFontCharacterSetAttribute")
        public static let cascadeList = AttributeName("NSCTFontCascadeListAttribute")
        public static let traits = AttributeName("NSCTFontTraitsAttribute")
        public static let fixedAdvance = AttributeName("NSCTFontFixedAdvanceAttribute")
        public static let featureSettings = AttributeName("NSCTFontFeatureSettingsAttribute")
        public static let textStyle = AttributeName("NSCTFontUIUsageAttribute")
    }

    /// A descriptor from attributes: the family (or name), the face ("Bold", "Italic", "Bold
    /// Italic") and the size, 12 points when none is given. A family the host can't name (the
    /// system font's ".AppleSystemUIFont") is the system font. Other keys are kept in
    /// `fontAttributes` but don't change the font (Highlightr's bold and italic theme fonts).
    public convenience init(fontAttributes: [AttributeName: Any] = [:]) {
        let size = Self.size(fontAttributes[.size]) ?? 12
        let family = (fontAttributes[.family] as? String) ?? (fontAttributes[.name] as? String)
        let base = family.flatMap { $0.hasPrefix(".") ? nil : UIFont(name: $0, size: size) } ?? UIFont.systemFont(ofSize: size)
        let face = ((fontAttributes[.face] as? String) ?? "").lowercased()
        var traits: SymbolicTraits = []
        if face.contains("bold") || face.contains("heavy") || face.contains("black") { traits.insert(.traitBold) }
        if face.contains("italic") || face.contains("oblique") { traits.insert(.traitItalic) }
        let font = traits.isEmpty ? base : (UIFontDescriptor(font: base).withSymbolicTraits(traits)?.font ?? base)
        self.init(font: font)
        attributes = fontAttributes
    }

    /// A descriptor for the font with this name at this size.
    public convenience init(name fontName: String, size: CGFloat) {
        self.init(fontAttributes: [.name: fontName, .size: size])
    }

    /// The attributes it was made from, with its family and size.
    public var fontAttributes: [AttributeName: Any] {
        var all = attributes
        all[.family] = all[.family] ?? font.familyName
        all[.size] = all[.size] ?? pointSize
        return all
    }

    /// The same description with these attributes added. Only what they name changes: a size
    /// alone keeps the weight, slant, design and text style, and a new family with no face
    /// keeps bold and italic.
    public func addingAttributes(_ attributes: [AttributeName: Any]) -> UIFontDescriptor {
        let merged = fontAttributes.merging(attributes) { _, new in new }
        var result: UIFontDescriptor
        if attributes[.family] == nil, attributes[.name] == nil, attributes[.face] == nil {
            result = Self.size(attributes[.size]).map { withSize($0) } ?? UIFontDescriptor(font: font)
        } else {
            result = UIFontDescriptor(fontAttributes: merged)
            if merged[.face] == nil {
                let kept = result.symbolicTraits.union(symbolicTraits.intersection([.traitBold, .traitItalic]))
                if kept != result.symbolicTraits { result = result.withSymbolicTraits(kept) ?? result }
            }
        }
        result.attributes = merged
        return result
    }

    /// The same description in another family.
    public func withFamily(_ newFamily: String) -> UIFontDescriptor { addingAttributes([.family: newFamily]) }

    /// The descriptor of the text style's font at the current content size (MakeItSo's rounded
    /// title, `.preferredFontDescriptor(withTextStyle: .largeTitle).withSymbolicTraits(.traitBold)`).
    public static func preferredFontDescriptor(withTextStyle style: UIFont.TextStyle) -> UIFontDescriptor {
        UIFont.preferredFont(forTextStyle: style).fontDescriptor
    }

    private static func size(_ value: Any?) -> CGFloat? {
        if let size = value as? CGFloat { return size }
        if let size = value as? Double { return CGFloat(size) }
        if let size = value as? Float { return CGFloat(size) }
        if let size = value as? Int { return CGFloat(size) }
        return nil
    }

    /// The descriptor's size in points.
    public var pointSize: CGFloat { font.resolved.size }

    /// The same font in a design of the system font (rounded, serif, monospaced), or nil for a
    /// font that is not the system font, as UIKit gives for a named font.
    public func withDesign(_ design: SystemDesign) -> UIFontDescriptor? {
        guard font.resolved.family.hasPrefix("system") else { return nil }
        var resolved = font.resolved
        resolved.family = design == .default ? "system" : "system-" + design.rawValue
        return UIFontDescriptor(font: UIFont(resolved: resolved, weight: font.weight, textStyle: font.textStyle))
    }

    /// The same font at another size.
    public func withSize(_ size: CGFloat) -> UIFontDescriptor {
        var resolved = font.resolved
        resolved.size = size
        return UIFontDescriptor(font: UIFont(resolved: resolved, weight: font.weight, textStyle: font.textStyle))
    }

    /// The traits a font has: bold, italic, monospaced and the like.
    public struct SymbolicTraits: OptionSet, Hashable, Sendable {
        public let rawValue: UInt32
        public init(rawValue: UInt32) { self.rawValue = rawValue }
        public static let traitItalic = SymbolicTraits(rawValue: 1 << 0)
        public static let traitBold = SymbolicTraits(rawValue: 1 << 1)
        public static let traitExpanded = SymbolicTraits(rawValue: 1 << 5)
        public static let traitCondensed = SymbolicTraits(rawValue: 1 << 6)
        public static let traitMonoSpace = SymbolicTraits(rawValue: 1 << 10)
        public static let traitVertical = SymbolicTraits(rawValue: 1 << 11)
        public static let traitUIOptimized = SymbolicTraits(rawValue: 1 << 12)
        public static let traitTightLeading = SymbolicTraits(rawValue: 1 << 15)
        public static let traitLooseLeading = SymbolicTraits(rawValue: 1 << 16)
    }

    /// The font's traits: bold from semibold up (the bold system font is semibold), italic, and
    /// monospaced for the monospaced system design.
    public var symbolicTraits: SymbolicTraits {
        var traits: SymbolicTraits = []
        if font.weight.rawValue >= UIFont.Weight.semibold.rawValue { traits.insert(.traitBold) }
        if font.resolved.italic { traits.insert(.traitItalic) }
        if font.resolved.family == "system-monospaced" { traits.insert(.traitMonoSpace) }
        return traits
    }

    /// The same font with exactly these traits (bold, italic; the others are kept as they are).
    public func withSymbolicTraits(_ traits: SymbolicTraits) -> UIFontDescriptor? {
        var resolved = font.resolved
        var weight = font.weight
        let isBold = weight.rawValue >= UIFont.Weight.semibold.rawValue
        if traits.contains(.traitBold) != isBold {
            weight = isBold ? .regular : .bold
            resolved.weight = FontWeight(weight.css)
            resolved.weightOverridden = true
        }
        resolved.italic = traits.contains(.traitItalic)
        return UIFontDescriptor(font: UIFont(resolved: resolved, weight: weight, textStyle: font.textStyle))
    }

    /// A design of the system font.
    public struct SystemDesign: Hashable, Sendable, RawRepresentable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let `default` = SystemDesign(rawValue: "default")
        public static let rounded = SystemDesign(rawValue: "rounded")
        public static let serif = SystemDesign(rawValue: "serif")
        public static let monospaced = SystemDesign(rawValue: "monospaced")
    }
}

extension UIFont {
    /// The font's descriptor, to derive a font in another design or size from.
    public var fontDescriptor: UIFontDescriptor { UIFontDescriptor(font: self) }

    /// The font a descriptor describes, at `size` (0 keeps the descriptor's size).
    public convenience init(descriptor: UIFontDescriptor, size: CGFloat) {
        var resolved = descriptor.font.resolved
        if size > 0 { resolved.size = size }
        self.init(resolved: resolved, weight: descriptor.font.weight, textStyle: descriptor.font.textStyle)
    }
}

#if !canImport(ObjectiveC)
extension UIFont: Hashable {
    public static func == (lhs: UIFont, rhs: UIFont) -> Bool { lhs.resolved == rhs.resolved }
    public func hash(into hasher: inout Hasher) { hasher.combine(resolved) }
}
#endif

#if !canImport(ObjectiveC)
extension UIFontDescriptor: Hashable {
    public static func == (lhs: UIFontDescriptor, rhs: UIFontDescriptor) -> Bool { lhs.font == rhs.font }
    public func hash(into hasher: inout Hasher) { hasher.combine(font) }
}
#endif
