#if canImport(AppKit)
import AppKit
import CoreText
import WebGraphics

/// Text engine backed by CoreText for advances and the measured macOS font table for line
/// heights, baselines and spacing (`SystemFontMetrics`), so native layout matches the goldens
/// the way the browser engine does (decision 0005: Canvas2D advances equal CoreText's).
@MainActor
public final class CoreTextEngine: TextEngine {
    private var widthCache: [String: CGFloat] = [:]
    private var fontCache: [ResolvedFont: NSFont] = [:]

    public init() {}

    /// The AppKit font for a resolved font: the system font at the size and weight, with the
    /// rounded/serif/monospaced designs and the italic trait; custom families by name.
    /// Registers the catalog's font files with CoreText for this process (`Font.custom` on the
    /// native host, the pixel tier and the harness), so `NSFont(name:)` finds them.
    public static func registerFonts(_ catalog: AssetCatalog, base: URL) {
        for font in catalog.fonts.values {
            let url = base.appendingPathComponent(font.file)
            var error: Unmanaged<CFError>?
            if !CTFontManagerRegisterFontsForURL(url as CFURL, .process, &error), let error = error?.takeRetainedValue(),
               CFErrorGetCode(error) != CTFontManagerError.alreadyRegistered.rawValue {
                FileHandle.standardError.write(Data("SwiftUIWeb: could not register font \(font.file): \(error)\n".utf8))
            }
        }
        CustomFontRegistry.register(catalog)
    }

    public func nsFont(_ font: ResolvedFont) -> NSFont {
        if let cached = fontCache[font] { return cached }
        let weights: [Int: NSFont.Weight] = [100: .ultraLight, 200: .thin, 300: .light, 400: .regular, 500: .medium,
                                             600: .semibold, 700: .bold, 800: .heavy, 900: .black]
        let weight = weights[font.weight.value] ?? .regular
        var result: NSFont
        if font.family.hasPrefix("system") {
            result = NSFont.systemFont(ofSize: font.size, weight: weight)
            let designs: [String: NSFontDescriptor.SystemDesign] = ["rounded": .rounded, "serif": .serif, "monospaced": .monospaced]
            if let design = designs[font.designName], let descriptor = result.fontDescriptor.withDesign(design),
               let designed = NSFont(descriptor: descriptor, size: font.size) {
                result = designed
            }
        } else {
            result = NSFont(name: font.family, size: font.size) ?? NSFont.systemFont(ofSize: font.size, weight: weight)
            // A named family's own bold or light face where it has one (Helvetica Bold and Light,
            // Menlo Bold), as a browser picks it from the CSS weight; a family without one stays.
            if font.weight.value >= 600 {
                result = NSFontManager.shared.convert(result, toHaveTrait: .boldFontMask)
            } else if font.weight.value <= 300, let family = result.familyName,
                      let light = NSFontManager.shared.font(withFamily: family, traits: [], weight: 3, size: font.size),
                      NSFontManager.shared.weight(of: light) < NSFontManager.shared.weight(of: result) {
                result = light
            }
        }
        if font.italic {
            // The font manager keeps the weight (a bold italic stays bold; `text/markdown`
            // "both" is 30.5 wide, not the regular italic's 28.5); the descriptor route drops it.
            let converted = NSFontManager.shared.convert(result, toHaveTrait: .italicFontMask)
            if converted.fontDescriptor.symbolicTraits.contains(.italic) {
                result = converted
            } else if let italic = NSFont(descriptor: result.fontDescriptor.withSymbolicTraits(.italic), size: font.size) {
                result = italic
            }
        }
        if font.tabularDigits {
            // Tabular figures through the font's number-spacing feature, as UIKit's
            // monospacedDigitSystemFont does.
            let feature: [NSFontDescriptor.FeatureKey: Int] = [.typeIdentifier: kNumberSpacingType, .selectorIdentifier: kMonospacedNumbersSelector]
            let descriptor = result.fontDescriptor.addingAttributes([.featureSettings: [feature]])
            if let tabular = NSFont(descriptor: descriptor, size: font.size) { result = tabular }
        }
        fontCache[font] = result
        return result
    }

    /// The font with the display font's values (painting).
    public func nsFont(_ font: DisplayFont) -> NSFont {
        let weights: [Int: FontWeight] = [100: .ultraLight, 200: .thin, 300: .light, 400: .regular, 500: .medium, 600: .semibold, 700: .bold, 800: .heavy, 900: .black]
        return nsFont(ResolvedFont(family: font.family, size: font.size, weight: weights[font.weight] ?? .regular, italic: font.italic, textStyle: nil, tabularDigits: font.tabularDigits))
    }

    /// The advance of `text` in a display font (the host's caret).
    public func advance(of text: String, font: DisplayFont) -> CGFloat {
        let weights: [Int: FontWeight] = [100: .ultraLight, 200: .thin, 300: .light, 400: .regular, 500: .medium, 600: .semibold, 700: .bold, 800: .heavy, 900: .black]
        return width(of: text, font: ResolvedFont(family: font.family, size: font.size, weight: weights[font.weight] ?? .regular, italic: font.italic, textStyle: nil, tabularDigits: font.tabularDigits))
    }

    /// Unrounded advance of `text` in `font` (rounding to the half point happens per line).
    private func width(of text: String, font: ResolvedFont) -> CGFloat {
        let key = font.key + ":" + String(describing: font.size) + "|" + text
        if let cached = widthCache[key] { return cached }
        let attributed = NSAttributedString(string: text, attributes: [.font: nsFont(font)])
        let line = CTLineCreateWithAttributedString(attributed)
        let measured = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        widthCache[key] = measured
        return measured
    }

    public func layout(_ runs: [StyledRun], options: TextLayoutOptions, width maxWidth: CGFloat?) -> TextLayout {
        let layouter = TextLayouter(measure: { [unowned self] text, font in self.width(of: text, font: font) },
                                    metrics: { font in SystemFontMetricsTables.systemFontMetrics(for: font) })
        return layouter.layout(runs, options: options, width: maxWidth)
    }

    public func metrics(for font: ResolvedFont) -> FontMetrics {
        SystemFontMetricsTables.systemFontMetrics(for: font).fontMetrics
    }
}
#endif
