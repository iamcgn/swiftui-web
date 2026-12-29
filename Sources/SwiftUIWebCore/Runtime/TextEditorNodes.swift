// TextEditor node (Docs/elements/TextEditor.md): fills its proposal, paints a white background
// and the text in black 5 pt in, in the text view's own font and lines (macOS: Helvetica 12
// unless a font is set, each line the font's TextKit line plus the line spacing); focus hands
// editing to the host's multi-line input.

@MainActor
private var nextEditorIdentifier = 9_500_000

@MainActor
package final class TextEditorNode: LeafNode<_TextEditorHost>, _Interactive, _TextInputNode, _Scrollable {
    private let identifier: Int
    /// How far the content is scrolled (long text in a short frame; the host's textarea
    /// reports its own scrolling while focused).
    package private(set) var contentOffset = CGPoint.zero
    /// The host's last selection (UTF-16 offsets), so a binding change is pushed only when it differs.
    private var hostSelection: (start: Int, end: Int)?

    override package init(_ context: _NodeContext<_TextEditorHost>) {
        nextEditorIdentifier += 1
        identifier = nextEditorIdentifier
        super.init(context)
    }

    /// The editor's font: the environment's, and with none the text view's own default (macOS:
    /// Helvetica 12, AppKit's font for a text view nobody gave one; iOS: the body font).
    private var resolvedFont: ResolvedFont {
        guard PlatformMetrics.textEditorTextKitLines else {
            return (environment.font ?? environment.platformProfile.defaultFont).resolve(in: environment)
        }
        guard environment.font == nil, let defaultFamily = PlatformMetrics.textEditorDefaultFamily else {
            // A font of the environment (and iOS's body font, the text view's default there)
            // takes the environment's traits as a text does.
            var resolved = environment._resolvedFont
            if environment._italicTrait { resolved.italic = true }
            if resolved.family == "system", let design = environment._fontDesign { resolved.family = Font.Design._familyName(design) }
            if environment._monospacedTrait, resolved.family.hasPrefix("system") { resolved.family = "system-monospaced" }
            return resolved
        }
        // No font on macOS: AppKit's default, which the traits turn into other faces (read from the
        // text view, macOS 27.0.1): a design is the system font's at the same 12 pt,
        // `monospaced()` is Menlo (bold, but neither light nor italic), and Helvetica has a
        // light, a regular and a bold face only.
        let size = PlatformMetrics.textEditorDefaultSize
        let bold = environment._fontWeight.map { $0.value > 400 } ?? environment._boldTrait
        let light = environment._fontWeight.map { $0.value < 400 } ?? false
        var resolved: ResolvedFont
        if environment._monospacedTrait {
            resolved = Font.custom(PlatformMetrics.textEditorMonospacedFamily, size: size).resolve(in: environment)
            resolved.weight = bold ? .bold : .regular
            return resolved
        }
        if let design = environment._fontDesign, design != .default {
            resolved = Font.system(size: size, design: design).resolve(in: environment)
            if let weight = environment._fontWeight { resolved.weight = weight } else if bold { resolved.weight = .bold }
            resolved.italic = environment._italicTrait && design == .serif
            return resolved
        }
        resolved = Font.custom(defaultFamily, size: size).resolve(in: environment)
        resolved.weight = bold ? .bold : light ? .light : .regular
        resolved.italic = environment._italicTrait
        return resolved
    }

    /// The text view's line for the font on macOS, as TextKit lays it out: the font's rounded
    /// ascent, and that plus its rounded descent and leading (Helvetica 12: 9 and 12;
    /// `.system(size: 13)`: 13 and 16; `.body`: 14 and 19; `.title`: 25 and 33). nil where the
    /// text view's lines are not modelled this way (iOS, and families without measured ratios).
    private var textKitLine: (baseline: CGFloat, height: CGFloat)? {
        guard PlatformMetrics.textEditorTextKitLines else { return nil }
        let font = resolvedFont
        // AppKit's text view rounds the ascent and the descent to whole points; UIKit's does not.
        func whole(_ value: CGFloat) -> CGFloat { PlatformMetrics.textEditorRoundsLines ? value.rounded() : value }
        let top = PlatformMetrics.textEditorTopInset
        if let style = font.textStyle, font.family.hasPrefix("system") {
            if let measured = PlatformMetrics.textEditorStyleLines[style] { return (top + measured.baseline, measured.height) }
            let metrics = environment.platformProfile.systemFontMetrics(for: font)
            return (top + whole(metrics.baseline), metrics.linePitch)
        }
        guard let ratios = PlatformMetrics.textEditorFaceRatios[font.family] else { return nil }
        let ascent = whole(font.size * ratios.ascent)
        return (top + ascent, ascent + whole(font.size * ratios.descent))
    }

    /// The distance between baselines: the text view's line height for the font, plus the
    /// environment's line spacing.
    package var linePitch: CGFloat {
        if let line = textKitLine { return line.height + environment.lineSpacing }
        return (resolvedFont.size * PlatformMetrics.textEditorLineFactor).rounded() + environment.lineSpacing
    }

    /// The first baseline below the top edge. Without a TextKit line: the cap height, plus a top
    /// gap that grows with the font size.
    package var firstBaseline: CGFloat {
        if let line = textKitLine { return line.baseline }
        let font = resolvedFont
        let cap = environment.platformProfile.systemFontMetrics(for: font).capHeight
        return cap + PlatformMetrics.textEditorTopGap + max(0, font.size - PlatformMetrics.textEditorBaseSize) * PlatformMetrics.textEditorTopGrowth
    }

    override package func computeSizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        CGSize(width: proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? PlatformMetrics.textEditorIdealSize.width,
               height: proposal.height.flatMap { $0.isFinite ? $0 : nil } ?? PlatformMetrics.textEditorIdealSize.height)
    }

    /// The text area: 5 pt in from the sides, under the find bar when one is up.
    package var textRect: CGRect {
        CGRect(x: PlatformMetrics.textEditorInset, y: view.topInset, width: max(0, frame.width - 2 * PlatformMetrics.textEditorInset), height: max(0, frame.height - view.topInset))
    }

    private var layout: TextLayout? {
        guard !view.value.isEmpty else { return nil }
        return runtime.layoutText([StyledRun(view.value, font: resolvedFont)], options: TextLayoutOptions(lineSpacing: environment.lineSpacing),
                                         width: textRect.width)
    }

    /// The height of the laid-out lines at the editor's pitch.
    package var contentHeight: CGFloat {
        guard let layout else { return 0 }
        return firstBaseline + CGFloat(max(0, layout.lines.count - 1)) * linePitch + (linePitch - firstBaseline) + PlatformMetrics.textEditorInset
    }

    private func clampOffset() {
        let maxY = max(0, contentHeight - textRect.height)
        if contentOffset.y > maxY || contentOffset.y < 0 { contentOffset.y = min(max(0, contentOffset.y), maxY) }
    }

    /// The host's textarea scrolled: the painted text follows.
    package func setScrollOffset(_ y: CGFloat) {
        guard contentOffset.y != y else { return }
        contentOffset.y = y
        clampOffset()
        runtime.setNeedsDisplay()
    }

    // MARK: _Scrollable (the wheel over an unfocused editor scrolls its content)

    package func scroll(by delta: CGSize) -> CGSize {
        let maxY = max(0, contentHeight - textRect.height)
        let target = min(max(0, contentOffset.y + delta.height), maxY)
        let consumed = target - contentOffset.y
        guard consumed != 0 else { return delta }
        contentOffset.y = target
        runtime.setNeedsDisplay()
        return CGSize(width: delta.width, height: delta.height - consumed)
    }
    package func showIndicators() {}
    package func beginMomentum(velocity: CGSize) {}
    package var isDecelerating: Bool { false }
    package func pull(by distance: CGFloat) -> Bool { false }
    package func endPull() {}
    package func stopMomentum() {}
    package func advance(elapsed: Double) -> Bool { false }
    package var canMoveContentOnly: Bool { true }
    package func moveContent() {}
    package func beginTracking() {}
    package func endTracking(velocity: CGSize) {}
    package var dismissesKeyboardOnScroll: Bool { false }

    override package func paintSelf(into list: inout DisplayList, context: PaintContext) {
        let bounds = absoluteBounds(context)
        if view.paintsBackground {
            // The text background: white, and in dark (30, 30, 30) on macOS and black on iOS
            // (dark/disabled-inputs, ios/dark/disabled-inputs `editor`).
            list.append(.fillRect(bounds, environment._isDark ? environment._controlBackground : RGBA(red: 1, green: 1, blue: 1, alpha: 1)))
        }
        guard let layout else { return }
        let rect = context.absoluteRect(textRect)
        let color = environment.foregroundColor?.resolve(in: environment)
            ?? (environment._isDark ? RGBA(red: 1, green: 1, blue: 1, alpha: 1) : PlatformMetrics.textEditorTextColor)
        let font = DisplayFont(resolvedFont)
        let pitch = linePitch
        clampOffset()
        var baseline = rect.minY + firstBaseline - contentOffset.y
        let metrics = environment.platformProfile.systemFontMetrics(for: resolvedFont)
        let text = view.value
        list.withSavedState { list in
            list.append(.clipRect(context.absoluteRect(CGRect(x: 0, y: view.topInset, width: frame.width, height: max(0, frame.height - view.topInset)))))
            for (number, line) in layout.lines.enumerated() {
                // The find navigator's matches on this line: yellow, the current one stronger.
                for (index, match) in view.highlights.enumerated() {
                    let start = max(match.lowerBound, line.range.lowerBound), end = min(match.upperBound, line.range.upperBound)
                    guard start < end, line.range.upperBound <= text.endIndex else { continue }
                    let x0 = prefixWidth(text[line.range.lowerBound..<start]), x1 = prefixWidth(text[line.range.lowerBound..<end])
                    let current = index == view.currentMatch
                    list.append(.fillRRect(CGRect(x: rect.minX + x0 - 1, y: baseline - metrics.baseline, width: x1 - x0 + 2, height: metrics.lineHeight),
                                           cornerRadius: 3, RGBA(red: 1, green: current ? 0.78 : 0.95, blue: current ? 0 : 0.4, alpha: current ? 1 : 0.7)))
                }
                if !paintStyled(line, of: text, at: CGPoint(x: rect.minX, y: baseline), font: font, color: color, into: &list) {
                    for fragment in line.fragments where !fragment.text.isEmpty {
                        list.append(.drawText(fragment.text, font, origin: CGPoint(x: rect.minX + fragment.x, y: baseline), color))
                    }
                }
                baseline += pitch
                _ = number
            }
        }
    }

    /// Paints `line` in pieces, each style run in its colour and underlined where it asks, when a
    /// rich text editor's runs reach it; false when none do (the line paints as plain text).
    private func paintStyled(_ line: TextLayout.Line, of text: String, at origin: CGPoint, font: DisplayFont, color: RGBA,
                             into list: inout DisplayList) -> Bool {
        guard line.range.upperBound <= text.endIndex,
              let first = line.fragments.first(where: { !$0.text.isEmpty }) else { return false }
        let start = line.range.lowerBound
        var end = line.range.upperBound
        while end > start, text[text.index(before: end)].isNewline { end = text.index(before: end) }
        let touching = view.styleRuns.filter { $0.range.lowerBound < end && $0.range.upperBound > start }
        guard !touching.isEmpty else { return false }
        var cuts = [start, end]
        for run in touching {
            if run.range.lowerBound > start { cuts.append(run.range.lowerBound) }
            if run.range.upperBound < end { cuts.append(run.range.upperBound) }
        }
        cuts = Array(Set(cuts)).sorted()
        for (from, to) in zip(cuts, cuts.dropFirst()) where from < to {
            let style = touching.first { $0.range.contains(from) }
            let pieceColor = style?.color?.resolve(in: environment) ?? color
            let x0 = prefixWidth(text[start..<from]), x1 = prefixWidth(text[start..<to])
            list.append(.drawText(String(text[from..<to]), font, origin: CGPoint(x: origin.x + first.x + x0, y: origin.y), pieceColor))
            if let underline = style?.underline {
                let lineColor = underline.color?.resolve(in: environment) ?? pieceColor
                list.append(.fillRect(CGRect(x: origin.x + first.x + x0, y: origin.y + 1, width: x1 - x0, height: 1), lineColor))
            }
        }
        return true
    }

    private func prefixWidth(_ prefix: Substring) -> CGFloat {
        guard !prefix.isEmpty else { return 0 }
        func width(_ text: String) -> CGFloat { runtime.textEngine.layout(text, font: resolvedFont, width: nil).size.width }
        return prefix.last == " " ? width(String(prefix) + "|") - width("|") : width(String(prefix))
    }

    // MARK: Interaction

    package func pressBegan() {}
    package func pressEnded(inside: Bool) {
        guard inside, environment.isEnabled else { return }
        runtime.focusTextField(identifier)
    }

    package var semantics: SemanticsNode {
        let absolute = frameInRoot
        var info = TextInputInfo(text: view.value, placeholder: "", isSecure: false, textRect: textRect.offsetBy(dx: absolute.minX, dy: absolute.minY),
                                 font: DisplayFont(resolvedFont), isEnabled: environment.isEnabled)
        info.isMultiline = true
        info.lineHeight = linePitch
        info.firstBaseline = firstBaseline
        info.submitsOnReturn = false
        info.scrollOffset = contentOffset.y
        // A selection binding's value reaches the host's element when it differs from the host's own.
        if let selection = view.selection?.wrappedValue?.range {
            let utf16 = view.value.utf16
            let start = utf16.distance(from: utf16.startIndex, to: min(selection.lowerBound, view.value.endIndex))
            let end = utf16.distance(from: utf16.startIndex, to: min(selection.upperBound, view.value.endIndex))
            if hostSelection == nil || hostSelection!.start != start || hostSelection!.end != end { info.selection = TextRange(start: start, end: end) }
        }
        return SemanticsNode(role: .textField, label: "", frame: absolute, identifier: identifier, textInput: info)
    }

    package func setText(_ text: String) {
        guard view.text.wrappedValue != text else { return }
        view.text.wrappedValue = text
    }

    /// The host's selection changed (UTF-16 offsets): the binding follows.
    package func setSelection(start: Int, end: Int) {
        hostSelection = (start, end)
        guard let binding = view.selection else { return }
        let utf16 = view.value.utf16
        let lower = utf16.index(utf16.startIndex, offsetBy: min(max(0, start), utf16.count))
        let upper = utf16.index(utf16.startIndex, offsetBy: min(max(start, end), utf16.count))
        let selection = TextSelection(range: lower..<upper)
        if binding.wrappedValue != selection { binding.wrappedValue = selection }
    }

    /// Return inserts a newline in an editor.
    package func submit() {
        setText(view.text.wrappedValue + "\n")
    }
}
