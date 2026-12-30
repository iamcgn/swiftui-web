// String, attributed string and image drawing inside `draw(_:)` (Docs/elements/UIKit/Drawing.md):
// `"text".draw(at:withAttributes:)`, `draw(in:withAttributes:)` and `size(withAttributes:)`,
// `NSAttributedString.draw(at:)` / `draw(in:)` / `size()`, `UIImage.draw(at:)` / `draw(in:)`,
// all recorded into the current graphics context through its transform, alpha and shadow.
// Measured on the iPhone SE simulator (uikit/draw/text).
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// The writing direction of text (`UITextWritingDirection` is UIKit's other name for it).
public enum NSWritingDirection: Int, Sendable {
    case natural = -1, leftToRight = 0, rightToLeft = 1
}

/// A tab stop in a paragraph: its alignment and location.
open class NSTextTab: @unchecked Sendable {
    public struct OptionKey: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        /// The character set that ends a decimal or column-aligned tab's text.
        public static let columnTerminators = OptionKey(rawValue: "NSTabColumnTerminatorsAttributeName")
    }
    public let alignment: NSTextAlignment
    public let location: CGFloat
    public let options: [OptionKey: Any]
    public init(textAlignment alignment: NSTextAlignment, location: CGFloat, options: [OptionKey: Any] = [:]) {
        self.alignment = alignment
        self.location = location
        self.options = options
    }
}

/// The paragraph attributes string drawing reads: the alignment and the line break mode. The
/// tab stops and the writing direction are kept for an app's own typesetting.
open class NSParagraphStyle: @unchecked Sendable {
    public internal(set) var alignment: NSTextAlignment = .natural
    public internal(set) var lineBreakMode: NSLineBreakMode = .byWordWrapping
    public internal(set) var lineSpacing: CGFloat = 0
    /// Twelve left tab stops every 28 points, as UIKit's default.
    public internal(set) var tabStops: [NSTextTab] = (1...12).map { NSTextTab(textAlignment: .left, location: CGFloat($0) * 28) }
    public internal(set) var defaultTabInterval: CGFloat = 0
    public internal(set) var baseWritingDirection: NSWritingDirection = .natural
    /// Space after the paragraph's last line.
    public internal(set) var paragraphSpacing: CGFloat = 0
    /// Space before the paragraph's first line.
    public internal(set) var paragraphSpacingBefore: CGFloat = 0
    /// Indent of the paragraph's first line from the leading margin.
    public internal(set) var firstLineHeadIndent: CGFloat = 0
    /// Indent of the paragraph's other lines from the leading margin.
    public internal(set) var headIndent: CGFloat = 0
    /// Trailing margin: from the leading margin when positive, from the trailing edge when zero or negative.
    public internal(set) var tailIndent: CGFloat = 0
    /// Multiplier for the natural line height (0 keeps it).
    public internal(set) var lineHeightMultiple: CGFloat = 0
    /// Smallest line height (0 for no minimum).
    public internal(set) var minimumLineHeight: CGFloat = 0
    /// Largest line height (0 for no maximum).
    public internal(set) var maximumLineHeight: CGFloat = 0
    /// How eagerly lines hyphenate, 0 to 1.
    public internal(set) var hyphenationFactor: CGFloat = 0
    public init() {}
    public static var `default`: NSParagraphStyle { NSParagraphStyle() }
    public func mutableCopy() -> Any {
        let copy = NSMutableParagraphStyle()
        copy.alignment = alignment
        copy.lineBreakMode = lineBreakMode
        copy.lineSpacing = lineSpacing
        copy.tabStops = tabStops
        copy.defaultTabInterval = defaultTabInterval
        copy.baseWritingDirection = baseWritingDirection
        copy.paragraphSpacing = paragraphSpacing
        copy.paragraphSpacingBefore = paragraphSpacingBefore
        copy.firstLineHeadIndent = firstLineHeadIndent
        copy.headIndent = headIndent
        copy.tailIndent = tailIndent
        copy.lineHeightMultiple = lineHeightMultiple
        copy.minimumLineHeight = minimumLineHeight
        copy.maximumLineHeight = maximumLineHeight
        copy.hyphenationFactor = hyphenationFactor
        return copy
    }
}

open class NSMutableParagraphStyle: NSParagraphStyle, @unchecked Sendable {
    open override var alignment: NSTextAlignment { get { super.alignment } set { super.alignment = newValue } }
    open override var lineBreakMode: NSLineBreakMode { get { super.lineBreakMode } set { super.lineBreakMode = newValue } }
    open override var lineSpacing: CGFloat { get { super.lineSpacing } set { super.lineSpacing = newValue } }
    open override var tabStops: [NSTextTab] { get { super.tabStops } set { super.tabStops = newValue } }
    open override var defaultTabInterval: CGFloat { get { super.defaultTabInterval } set { super.defaultTabInterval = newValue } }
    open override var baseWritingDirection: NSWritingDirection { get { super.baseWritingDirection } set { super.baseWritingDirection = newValue } }
    open override var paragraphSpacing: CGFloat { get { super.paragraphSpacing } set { super.paragraphSpacing = newValue } }
    open override var paragraphSpacingBefore: CGFloat { get { super.paragraphSpacingBefore } set { super.paragraphSpacingBefore = newValue } }
    open override var firstLineHeadIndent: CGFloat { get { super.firstLineHeadIndent } set { super.firstLineHeadIndent = newValue } }
    open override var headIndent: CGFloat { get { super.headIndent } set { super.headIndent = newValue } }
    open override var tailIndent: CGFloat { get { super.tailIndent } set { super.tailIndent = newValue } }
    open override var lineHeightMultiple: CGFloat { get { super.lineHeightMultiple } set { super.lineHeightMultiple = newValue } }
    open override var minimumLineHeight: CGFloat { get { super.minimumLineHeight } set { super.minimumLineHeight = newValue } }
    open override var maximumLineHeight: CGFloat { get { super.maximumLineHeight } set { super.maximumLineHeight = newValue } }
    open override var hyphenationFactor: CGFloat { get { super.hyphenationFactor } set { super.hyphenationFactor = newValue } }
}

/// A shadow for drawn text (`NSAttributedString.Key.shadow`): its offset, blur and colour.
open class NSShadow: @unchecked Sendable {
    open var shadowOffset: CGSize = .zero
    open var shadowBlurRadius: CGFloat = 0
    /// The shadow's colour (a `UIColor`); nil draws black at a third opacity, as UIKit's does.
    open var shadowColor: Any?
    public init() {}
}

extension NSAttributedString {
    /// The attributes at the string's start (drawing uses one font and colour for the string).
    var uniformAttributes: [Key: Any] { length > 0 ? attributes(at: 0, effectiveRange: nil) : [:] }
}

/// Text attributes read as UIKit's text reads them: a decoration is on when its style is a
/// number other than 0 or a non-empty `NSUnderlineStyle`; `.kern` is a number of points.
enum TextAttributeValue {
    static func isOn(_ value: Any?) -> Bool {
        if let style = value as? NSUnderlineStyle { return !style.isEmpty }
        return number(value).map { $0 != 0 } ?? false
    }

    static func number(_ value: Any?) -> CGFloat? {
        switch value {
        case let value as CGFloat: return value
        case let value as Double: return CGFloat(value)
        case let value as Float: return CGFloat(value)
        case let value as Int: return CGFloat(value)
        default: return nil
        }
    }
}

extension NSAttributedString {
    /// The letter spacing (`.kern`) the string's runs agree on: the one value its runs set, runs
    /// without one taking it too (apps often leave the last character out of a kerned range);
    /// 0 when runs set different values, which the layout cannot space run by run yet.
    var agreedKern: CGFloat {
        var values = Set<CGFloat>()
        enumerateAttributes(in: NSRange(location: 0, length: length), options: []) { attributes, _, _ in
            if let kern = TextAttributeValue.number(attributes[.kern]), kern != 0 { values.insert(kern) }
        }
        return values.count == 1 ? values.first ?? 0 : 0
    }
}

/// Where UIKit's text draws its lines for a font, from the baseline (uikit/draw/text): the
/// underline at least a point thick, its top a whole number of points under the baseline (the
/// table's centre less half the thickness, rounded: 2 pt at 15 and 17 pt), antialiased, not
/// snapped; the strikethrough centred on half the x-height above the baseline.
enum TextDecorationGeometry {
    static func underline(for font: ResolvedFont, baseline: CGFloat) -> (top: CGFloat, height: CGFloat) {
        let metrics = SystemFontMetricsTables.textDecorationMetrics(for: font)
        let thickness = max(1, metrics.thickness)
        return (baseline + (metrics.underlineOffset - thickness / 2).rounded(), thickness)
    }

    static func strikethrough(for font: ResolvedFont, baseline: CGFloat) -> (top: CGFloat, height: CGFloat) {
        let metrics = SystemFontMetricsTables.textDecorationMetrics(for: font)
        return (baseline - metrics.xHeight / 2 - metrics.thickness / 2, metrics.thickness)
    }
}

extension NSAttributedString.Key {
    public static let font = NSAttributedString.Key("NSFont")
    public static let foregroundColor = NSAttributedString.Key("NSColor")
    public static let paragraphStyle = NSAttributedString.Key("NSParagraphStyle")
    public static let backgroundColor = NSAttributedString.Key("NSBackgroundColor")
    public static let underlineStyle = NSAttributedString.Key("NSUnderline")
    public static let strikethroughStyle = NSAttributedString.Key("NSStrikethrough")
    public static let underlineColor = NSAttributedString.Key("NSUnderlineColor")
    public static let strikethroughColor = NSAttributedString.Key("NSStrikethroughColor")
    public static let kern = NSAttributedString.Key("NSKern")
    public static let link = NSAttributedString.Key("NSLink")
    public static let attachment = NSAttributedString.Key("NSAttachment")
    // Keys apps name in their attribute dictionaries (Styleguide's baseline-shifted labels).
    // They stay with the string and carry into `AttributedString` (`\.uiKit`).
    public static let baselineOffset = NSAttributedString.Key("NSBaselineOffset")
    public static let shadow = NSAttributedString.Key("NSShadow")
    public static let ligature = NSAttributedString.Key("NSLigature")
    public static let strokeColor = NSAttributedString.Key("NSStrokeColor")
    public static let strokeWidth = NSAttributedString.Key("NSStrokeWidth")
    public static let obliqueness = NSAttributedString.Key("NSObliqueness")
    public static let expansion = NSAttributedString.Key("NSExpansion")
    public static let writingDirection = NSAttributedString.Key("NSWritingDirection")
    public static let tracking = NSAttributedString.Key("NSTracking")
}

/// An attachment in an attributed string: an image (or file contents) and the bounds it
/// takes in the line. Attributed text holds it under `.attachment` at U+FFFC; text views show
/// the attachment character's run as text (attachments are not laid out inline yet).
open class NSTextAttachment: @unchecked Sendable {
    /// The character an attachment stands on.
    public static let character: Int = 0xFFFC
    open var image: UIImage?
    open var contents: Data?
    open var fileType: String?
    open var bounds: CGRect = .zero
    public init(data contentData: Data?, ofType uti: String?) {
        contents = contentData
        fileType = uti
    }
    public convenience init() { self.init(data: nil, ofType: nil) }
    public convenience init(image: UIImage) {
        self.init(data: nil, ofType: nil)
        self.image = image
    }
}

extension NSAttributedString {
    /// A one-character string holding `attachment`.
    public convenience init(attachment: NSTextAttachment) {
        self.init(string: "\u{FFFC}", attributes: [.attachment: attachment])
    }
}

/// The underline and strikethrough styles (`NSUnderlineStyle.single.rawValue` as the
/// attribute's value); every non-zero style draws one line here. Foundation keeps the type in
/// UIKit and AppKit, so the module declares it everywhere.
public struct NSUnderlineStyle: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let single = NSUnderlineStyle(rawValue: 1)
    public static let thick = NSUnderlineStyle(rawValue: 2)
    public static let double = NSUnderlineStyle(rawValue: 9)
    public static let patternDot = NSUnderlineStyle(rawValue: 0x100)
    public static let patternDash = NSUnderlineStyle(rawValue: 0x200)
    public static let byWord = NSUnderlineStyle(rawValue: 0x8000)
}

/// What string drawing resolves from an attribute dictionary: UIKit's defaults are Helvetica 12
/// (spelled as the 12 pt system font here) in black, natural alignment. An attributed string
/// draws every range in its own font and colour, underlined or struck through where asked
/// (`.underlineStyle` / `.strikethroughStyle` other than 0, in `.underlineColor` /
/// `.strikethroughColor` or the text's colour); the paragraph style is read at the start.
struct StringDrawingStyle {
    struct Run {
        var text: String
        var font: UIFont
        var color: UIColor
        var underline: UIColor?
        var strikethrough: UIColor?
    }

    var font: UIFont = .systemFont(ofSize: 12)
    var color: UIColor = .black
    var alignment: NSTextAlignment = .natural
    var lineBreakMode: NSLineBreakMode = .byWordWrapping
    /// The letter spacing after every character (`.kern`; an attributed string's agreed value).
    var kern: CGFloat = 0
    /// The ranges of an attributed string; empty for a plain string (one run in `font`).
    var runs: [Run] = []

    init(_ attributes: [NSAttributedString.Key: Any]?) {
        guard let attributes else { return }
        if let font = attributes[.font] as? UIFont { self.font = font }
        if let color = attributes[.foregroundColor] as? UIColor { self.color = color }
        kern = TextAttributeValue.number(attributes[.kern]) ?? 0
        if let paragraph = attributes[.paragraphStyle] as? NSParagraphStyle {
            alignment = paragraph.alignment
            lineBreakMode = paragraph.lineBreakMode
        }
    }

    @MainActor init(_ attributed: NSAttributedString) {
        self.init(attributed.uniformAttributes)
        let utf16 = Array(attributed.string.utf16)
        attributed.enumerateAttributes(in: NSRange(location: 0, length: attributed.length), options: []) { attributes, range, _ in
            let piece = String(decoding: utf16[range.location..<min(utf16.count, range.location + range.length)], as: UTF16.self)
            let color = attributes[.foregroundColor] as? UIColor ?? .black
            func line(_ style: NSAttributedString.Key, _ colorKey: NSAttributedString.Key) -> UIColor? {
                TextAttributeValue.isOn(attributes[style]) ? (attributes[colorKey] as? UIColor ?? color) : nil
            }
            runs.append(Run(text: piece, font: attributes[.font] as? UIFont ?? .systemFont(ofSize: 12), color: color,
                            underline: line(.underlineStyle, .underlineColor), strikethrough: line(.strikethroughStyle, .strikethroughColor)))
        }
        kern = attributed.agreedKern
    }

    /// The layout options the style asks for: its letter spacing.
    var layoutOptions: TextLayoutOptions { TextLayoutOptions(kerning: kern) }

    /// The runs to lay out: the attributed ranges, or the whole string in one.
    func styledRuns(for string: String) -> [Run] {
        runs.isEmpty ? [Run(text: string, font: font, color: color, underline: nil, strikethrough: nil)] : runs
    }
}

#if os(WASI)
/// `(text as NSString).draw(...)`: the same drawing and measuring as the string's.
extension NSString {
    @preconcurrency @MainActor public func draw(at point: CGPoint, withAttributes attributes: [NSAttributedString.Key: Any]? = nil) {
        string.draw(at: point, withAttributes: attributes)
    }
    @preconcurrency @MainActor public func draw(in rect: CGRect, withAttributes attributes: [NSAttributedString.Key: Any]? = nil) {
        string.draw(in: rect, withAttributes: attributes)
    }
    @preconcurrency @MainActor public func size(withAttributes attributes: [NSAttributedString.Key: Any]? = nil) -> CGSize {
        string.size(withAttributes: attributes)
    }
    @preconcurrency @MainActor public func boundingRect(with size: CGSize, options: NSStringDrawingOptions = [], attributes: [NSAttributedString.Key: Any]? = nil, context: NSStringDrawingContext? = nil) -> CGRect {
        string.boundingRect(with: size, options: options, attributes: attributes, context: context)
    }
    @preconcurrency @MainActor public func draw(with rect: CGRect, options: NSStringDrawingOptions = [], attributes: [NSAttributedString.Key: Any]? = nil, context: NSStringDrawingContext? = nil) {
        string.draw(with: rect, options: options, attributes: attributes, context: context)
    }
}
#endif

extension StringProtocol {
    /// Draws the string with its top-left corner at `point`, unwrapped (line breaks only at newlines).
    @preconcurrency @MainActor public func draw(at point: CGPoint, withAttributes attributes: [NSAttributedString.Key: Any]? = nil) {
        UIGraphicsGetCurrentContext()?.drawString(String(self), style: StringDrawingStyle(attributes), at: point, width: nil, height: nil)
    }

    /// Draws the string wrapped in `rect`, the lines that fit its height only.
    @preconcurrency @MainActor public func draw(in rect: CGRect, withAttributes attributes: [NSAttributedString.Key: Any]? = nil) {
        UIGraphicsGetCurrentContext()?.drawString(String(self), style: StringDrawingStyle(attributes), at: rect.origin, width: rect.width, height: rect.height)
    }

    /// The string's unwrapped size in the attributes' font.
    @preconcurrency @MainActor public func size(withAttributes attributes: [NSAttributedString.Key: Any]? = nil) -> CGSize {
        UIGraphicsRecordingContext.measure(String(self), style: StringDrawingStyle(attributes), width: nil)
    }

    /// The string's bounding rectangle wrapped to `size.width` (the height ignored).
    @preconcurrency @MainActor public func boundingRect(with size: CGSize, options: NSStringDrawingOptions = [], attributes: [NSAttributedString.Key: Any]? = nil, context: NSStringDrawingContext? = nil) -> CGRect {
        let width = size.width > 0 && size.width.isFinite ? size.width : nil
        return CGRect(origin: .zero, size: UIGraphicsRecordingContext.measure(String(self), style: StringDrawingStyle(attributes), width: width))
    }

    /// With `.usesLineFragmentOrigin`, draws the string wrapped in `rect` from its top-left
    /// corner, as `draw(in:withAttributes:)` does; without it, draws the string unwrapped with
    /// its first baseline at the rectangle's origin.
    @preconcurrency @MainActor public func draw(with rect: CGRect, options: NSStringDrawingOptions = [], attributes: [NSAttributedString.Key: Any]? = nil, context: NSStringDrawingContext? = nil) {
        let style = StringDrawingStyle(attributes)
        UIGraphicsGetCurrentContext()?.drawString(String(self), style: style, options: options, in: rect)
    }
}

public struct NSStringDrawingOptions: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let usesLineFragmentOrigin = NSStringDrawingOptions(rawValue: 1)
    public static let usesFontLeading = NSStringDrawingOptions(rawValue: 2)
    public static let usesDeviceMetrics = NSStringDrawingOptions(rawValue: 8)
    public static let truncatesLastVisibleLine = NSStringDrawingOptions(rawValue: 32)
}

public final class NSStringDrawingContext {
    public init() {}
}

extension NSAttributedString {
    @preconcurrency @MainActor public func draw(at point: CGPoint) {
        UIGraphicsGetCurrentContext()?.drawString(string, style: StringDrawingStyle(self), at: point, width: nil, height: nil)
    }
    @preconcurrency @MainActor public func draw(in rect: CGRect) {
        UIGraphicsGetCurrentContext()?.drawString(string, style: StringDrawingStyle(self), at: rect.origin, width: rect.width, height: rect.height)
    }
    @preconcurrency @MainActor public func size() -> CGSize {
        UIGraphicsRecordingContext.measure(string, style: StringDrawingStyle(self), width: nil)
    }
    @preconcurrency @MainActor public func boundingRect(with size: CGSize, options: NSStringDrawingOptions = [], context: NSStringDrawingContext? = nil) -> CGRect {
        let width = size.width > 0 && size.width.isFinite ? size.width : nil
        return CGRect(origin: .zero, size: UIGraphicsRecordingContext.measure(string, style: StringDrawingStyle(self), width: width))
    }
    /// As the string's `draw(with:options:attributes:context:)`, in the string's own attributes.
    @preconcurrency @MainActor public func draw(with rect: CGRect, options: NSStringDrawingOptions = [], context: NSStringDrawingContext? = nil) {
        UIGraphicsGetCurrentContext()?.drawString(string, style: StringDrawingStyle(self), options: options, in: rect)
    }
}

extension UIImage {
    /// Draws the image at its own size with its top-left corner at `point`.
    @preconcurrency @MainActor public func draw(at point: CGPoint) { draw(in: CGRect(origin: point, size: size)) }
    @preconcurrency @MainActor public func draw(at point: CGPoint, blendMode: CGBlendMode, alpha: CGFloat) { draw(in: CGRect(origin: point, size: size), blendMode: blendMode, alpha: alpha) }
    /// Draws the image scaled into `rect`.
    @preconcurrency @MainActor public func draw(in rect: CGRect) { UIGraphicsGetCurrentContext()?.drawImage(self, in: rect, alpha: 1) }
    /// Draws the image scaled into `rect`, composited with `blendMode` at `alpha`.
    @preconcurrency @MainActor public func draw(in rect: CGRect, blendMode: CGBlendMode, alpha: CGFloat) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        context.withBlendMode(blendMode) { context.drawImage(self, in: rect, alpha: alpha) }
    }
}

extension UIGraphicsRecordingContext {
    /// `draw(with:options:…)`: wrapped in the rectangle from its top with the line-fragment
    /// origin, else unwrapped with the first baseline at the rectangle's origin (its size unused).
    @preconcurrency @MainActor func drawString(_ string: String, style: StringDrawingStyle, options: NSStringDrawingOptions, in rect: CGRect) {
        if options.contains(.usesLineFragmentOrigin) {
            drawString(string, style: style, at: rect.origin, width: rect.width, height: rect.height)
        } else {
            let font = style.styledRuns(for: string).map(\.font).max { $0.ascender < $1.ascender } ?? style.font
            drawString(string, style: style, at: CGPoint(x: rect.minX, y: rect.minY - font.ascender), width: nil, height: nil)
        }
    }

    /// The string's laid-out size: the engine's width (unbounded, or wrapped to `width`) and
    /// the tallest font's line pitch per line.
    @preconcurrency @MainActor static func measure(_ string: String, style: StringDrawingStyle, width: CGFloat?) -> CGSize {
        guard !string.isEmpty else { return .zero }
        let runs = style.styledRuns(for: string)
        let layout = UIKitScene.shared.textEngine.layout(runs.map { StyledRun($0.text, font: $0.font.resolved) }, options: style.layoutOptions, width: width)
        let lines = max(1, layout.lines.count)
        let font = runs.map(\.font).max { $0.lineHeight < $1.lineHeight } ?? style.font
        let pitch = font.lineHeight + font.leading
        return CGSize(width: layout.size.width, height: pitch * CGFloat(lines) - font.leading)
    }

    /// Lays the string out (unbounded, or wrapped to `width`) and records its lines from `origin`,
    /// aligned within `width`, dropping the lines past `height`; each fragment in its run's font
    /// and colour, with the run's underline and strikethrough (uikit/draw/rest).
    @preconcurrency @MainActor func drawString(_ string: String, style: StringDrawingStyle, at origin: CGPoint, width: CGFloat?, height: CGFloat?) {
        guard !string.isEmpty else { return }
        let runs = style.styledRuns(for: string)
        let font = runs.map(\.font).max { $0.lineHeight < $1.lineHeight } ?? style.font
        let layout = UIKitScene.shared.textEngine.layout(runs.map { StyledRun($0.text, font: $0.font.resolved) }, options: style.layoutOptions, width: width)
        let pitch = font.lineHeight + font.leading
        let appearance = UITraitCollection.current.userInterfaceStyle
        let colors = runs.map { $0.color.rgba(for: appearance).multiplyingAlpha(by: Double(currentAlpha)) }
        let fonts = runs.map { DisplayFont($0.font.resolved, letterSpacing: style.kern) }
        var commands: [DisplayCommand] = []
        var extent = CGRect(origin: origin, size: .zero)
        for (index, line) in layout.lines.enumerated() {
            let top = pitch * CGFloat(index)
            if let height, top + font.lineHeight > height + 0.5 { break }
            let inset: CGFloat
            switch style.alignment {
            case .center: inset = width.map { ($0 - line.inkWidth) / 2 } ?? 0
            case .right: inset = width.map { $0 - line.inkWidth } ?? 0
            default: inset = 0
            }
            let baseline = origin.y + top + font.ascender
            for fragment in line.fragments {
                let run = min(max(0, fragment.run), runs.count - 1)
                let x = origin.x + inset + fragment.x
                commands.append(.drawText(fragment.text, fonts[run], origin: CGPoint(x: x, y: baseline), colors[run]))
                extent = extent.union(CGRect(x: x, y: baseline - runs[run].font.ascender, width: fragment.width, height: runs[run].font.lineHeight))
                if let underline = runs[run].underline {
                    let line = TextDecorationGeometry.underline(for: runs[run].font.resolved, baseline: baseline)
                    commands.append(.fillRect(CGRect(x: x, y: line.top, width: fragment.width, height: line.height), underline.rgba(for: appearance).multiplyingAlpha(by: Double(currentAlpha))))
                }
                if let strikethrough = runs[run].strikethrough {
                    let line = TextDecorationGeometry.strikethrough(for: runs[run].font.resolved, baseline: baseline)
                    commands.append(.fillRect(CGRect(x: x, y: line.top, width: fragment.width, height: line.height), strikethrough.rgba(for: appearance).multiplyingAlpha(by: Double(currentAlpha))))
                }
            }
        }
        record(commands, bounds: extent.insetBy(dx: -2, dy: -2))
    }


    /// Records the image scaled into `rect` as an image view paints it: a symbol through the
    /// symbol painter, its bytes or the catalog's variant as an image draw (in nine parts when
    /// it's resizable), an image context's recording replayed.
    @preconcurrency @MainActor func drawImage(_ image: UIImage, in rect: CGRect, alpha: CGFloat) {
        let style = UITraitCollection.current.userInterfaceStyle
        let tint: RGBA? = image.renderingMode == .alwaysTemplate || (image.renderingMode == .automatic && image.isSystemSymbol)
            ? (image.tint ?? UIColor.label).rgba(for: style) : image.tint?.rgba(for: style)
        var list = DisplayList()
        UIImageView.paint(image, in: rect, tint: tint, scale: scale, style: style, into: &list)
        let opacity = Double(currentAlpha * alpha)
        if opacity < 1 {
            record([.beginGroup(opacity: opacity)] + list.commands + [.endGroup], bounds: rect)
        } else {
            record(list.commands, bounds: rect)
        }
    }
}
