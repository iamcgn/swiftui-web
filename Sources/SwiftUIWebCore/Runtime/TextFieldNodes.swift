// The text field node: layout (a line, or wrapped lines for `axis: .vertical`), painting of
// bezel, text, placeholder, bullets, caret and selection, focus, and the text-change, submit
// and selection entry points the host calls from its input element.

@MainActor
package final class TextFieldNode: LeafNode<_TextFieldCore>, _Interactive {
    override package var layoutSpacing: ViewSpacing {
        if PlatformMetrics.controlsUsePlainSpacing { return ViewSpacing.plain }
        // macOS 27 (toggle/spacing `lastField`): a text under the field keeps its own 4.74.
        return .control(top: PlatformMetrics.textFieldSpacing, bottom: PlatformMetrics.textFieldSpacing,
                 belowText: PlatformMetrics.textFieldSpacing, aboveText: PlatformMetrics.controlsKeepSixFromText ? PlatformMetrics.textFieldSpacing : 0)
    }

    private static var nextIdentifier = 3_000_000
    package let identifier: Int

    /// A value field's text while it is being edited (committed on submit or when focus leaves).
    private var editBuffer: String?
    /// The selected range in UTF-16 offsets (a caret when empty), while focused.
    package private(set) var selection: Range<Int>?
    /// The input method's marked text (UTF-16 offsets), underlined until it commits
    /// (pf-native-text; the browser's input shows its own composition).
    package private(set) var markedRange: Range<Int>?

    override package init(_ context: _NodeContext<_TextFieldCore>) {
        Self.nextIdentifier += 1
        identifier = Self.nextIdentifier
        super.init(context)
    }

    override package func update(view: _TextFieldCore, environment: EnvironmentValues, force: Bool) {
        // A value written from outside while a value field is not focused shows at once.
        if editBuffer != nil, runtime.focusedTextFieldIdentifier != identifier { editBuffer = nil }
        super.update(view: view, environment: environment, force: force)
        // A caret at the end of the text stays at the end when the text is written from
        // outside (ios/search/presented and ios/search/rtl `typed`: the caret follows "an").
        let now = displayText
        if now != textAtLastUpdate, let caret = selection, caret.isEmpty, caret.lowerBound == textAtLastUpdate.utf16.count {
            selection = now.utf16.count..<now.utf16.count
        }
        textAtLastUpdate = now
    }
    private var textAtLastUpdate = ""

    /// The style's bezel; the automatic style is plain on iOS (ios/textfield/basic `plain`).
    private var bezel: _TextFieldBezel {
        if environment.platformProfile.isIOS, view.style is DefaultTextFieldStyle { return .plain }
        return view.style._bezel
    }
    /// The text's font at the mini and small control sizes (macOS).
    private var sizedFont: Font? {
        environment.platformProfile.isIOS ? nil : environment.platformProfile.metrics.textFieldFontSizes[environment.controlSize].map { .system(size: $0) }
    }
    private var resolvedFont: ResolvedFont {
        (environment.font ?? sizedFont ?? environment.platformProfile.defaultFont).resolve(in: environment)
    }
    /// The line a single-line field takes its height from.
    private var fieldLineHeight: CGFloat {
        guard !isVertical, environment.font == nil, sizedFont != nil else { return metrics.lineHeight }
        return environment.platformProfile.metrics.textFieldLineHeights[environment.controlSize] ?? metrics.lineHeight
    }
    private var metrics: SystemFontMetrics { environment.platformProfile.systemFontMetrics(for: resolvedFont) }
    private var isVertical: Bool { view.axis == .vertical }

    /// The text shown: the edit buffer of a value field being typed into, else the binding's;
    /// a field leaving through a removal transition keeps what it last showed, as its binding
    /// may name an element that is gone (a row of a `ForEach` over a binding, SimpleScores'
    /// Remove All).
    package var displayText: String {
        if let editBuffer { return editBuffer }
        if !isExiting { shownText = view.text.wrappedValue }
        return shownText
    }
    private var shownText = ""

    /// Insets between the frame and the text line: 6 pt sideways and 4 pt vertically for a bezel,
    /// none for the plain style.
    private var insets: EdgeInsets {
        guard bezel != .plain else { return EdgeInsets() }
        let side = (isVertical ? nil : PlatformMetrics.textFieldLinePadding) ?? PlatformMetrics.textFieldHorizontalPadding
        return EdgeInsets(top: PlatformMetrics.textFieldVerticalPadding, leading: side, bottom: PlatformMetrics.textFieldVerticalPadding, trailing: side)
    }

    private func textWidth(_ string: String) -> CGFloat {
        guard !string.isEmpty else { return 0 }
        return runtime.layoutText(string, font: resolvedFont, width: nil).size.width
    }

    /// The wrapped lines of a vertical field for `width` (the placeholder is one line).
    private func wrappedLayout(width: CGFloat) -> TextLayout? {
        let text = displayText
        guard isVertical, !text.isEmpty else { return nil }
        return runtime.layoutText([StyledRun(text, font: resolvedFont)],
                                  options: TextLayoutOptions(lineLimit: environment.lineLimit, minimumLines: 0), width: width)
    }

    /// The lines a vertical field shows: its wrapped text (at least one line, at least the
    /// reserved lines, at most the limit). A recorded layout is one line whose height carries
    /// the wrapped lines, so the count comes from the height.
    private func lineCount(width: CGFloat) -> Int {
        var count = 1
        if let layout = wrappedLayout(width: width) {
            let pitch = metrics.lineHeight
            let fromHeight = pitch > 0 ? Int((layout.size.height / pitch).rounded()) : 1
            count = max(layout.lines.count, fromHeight)
        }
        count = max(count, 1, environment.minimumLines)
        if let limit = environment.lineLimit { count = min(count, max(1, limit)) }
        return count
    }

    /// The frame's height: the bezel's, or the line plus the plain style's extra (iOS: 26 for a
    /// 24.5 pt body line, ios/textfield/basic; 25 while only the placeholder shows,
    /// ios/dark/controls `emptyField`). A vertical field stacks its lines at the line height.
    /// (`textfield/vertical`: 16 per line on macOS; `ios/textfield/vertical`: 26 per line, 52 for
    /// two plain lines and 60 in a bezel, the plain style's extra height being each line's).
    private func height(lineHeight: CGFloat, insets: EdgeInsets, lines: Int) -> CGFloat {
        let extra = displayText.isEmpty ? PlatformMetrics.textFieldPlainEmptyExtraHeight : PlatformMetrics.textFieldPlainExtraHeight
        let textHeight = linePitch * CGFloat(lines)
        guard bezel == .plain else {
            // Several lines: the lines at their pitch inside `textFieldMultilinePadding`
            // (ios/textfield/vertical `rounded`: 60 for two 26 pt lines).
            if lines > 1 { return textHeight + PlatformMetrics.textFieldMultilinePadding }
            return max(lineHeight + insets.top + insets.bottom, sizedFont == nil ? PlatformMetrics.textFieldHeight : 0)
        }
        return lines > 1 ? textHeight : lineHeight + extra
    }

    /// The distance between a vertical field's lines: the line height plus the plain style's
    /// extra (0 on macOS, 5.5 on iOS).
    private var linePitch: CGFloat { metrics.lineHeight + PlatformMetrics.textFieldPlainExtraHeight }

    override package func computeSizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        let insets = insets
        let lineHeight = fieldLineHeight
        // Flexible across the proposal; the ideal width fits the shown text (the placeholder
        // when empty) plus `textFieldIdealInset` each side (textfield/formatted: "Hello" at
        // 34.95, the unrounded width plus 4; our widths are rounded to the half point).
        let shownText = displayText.isEmpty ? view.placeholder : displayText
        let ideal = textWidth(shownText) + insets.leading + insets.trailing + 2 * PlatformMetrics.textFieldIdealInset
        if view.inGroupedForm, isVertical, !shownText.isEmpty {
            let width = textWidth(shownText) + insets.leading + insets.trailing
            return CGSize(width: width, height: height(lineHeight: lineHeight, insets: insets, lines: lineCount(width: width - insets.leading - insets.trailing)))
        }
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? ideal
        let lines = isVertical ? lineCount(width: max(0, width - insets.leading - insets.trailing)) : 1
        return CGSize(width: width, height: height(lineHeight: lineHeight, insets: insets, lines: lines))
    }

    /// Where the text line sits below the centred position (iOS: 0.75 down in a bezel, at the
    /// top of the plain style's frame).
    private var textOffset: CGFloat {
        // A small plain field's 14 pt text line starts at the top of its 13 pt frame (textfield/sizes).
        if bezel == .plain { return PlatformMetrics.textFieldPlainTextOffset + (metrics.lineHeight - fieldLineHeight) / 2 }
        return isVertical ? PlatformMetrics.textFieldVerticalTextOffset ?? PlatformMetrics.textFieldTextOffset : PlatformMetrics.textFieldTextOffset
    }

    /// The distance between the lines as drawn: a vertical field's pitch (iOS: 26 for the 24.5 pt
    /// body line, `ios/textfield/vertical`), each line centred in its slot.
    private var drawnPitch: CGFloat { isVertical ? linePitch : metrics.lineHeight }

    /// Where the first line's box starts in a frame of `height` holding `lines` lines.
    private func textTop(height: CGFloat, lines: Int) -> CGFloat {
        let pitch = drawnPitch
        return (height - pitch * CGFloat(lines)) / 2 + (pitch - metrics.lineHeight) / 2 + textOffset
    }

    override package func dimensions(in proposal: ProposedViewSize) -> ViewDimensions {
        let size = sizeThatFits(proposal)
        let lines = isVertical ? lineCount(width: max(0, size.width - insets.leading - insets.trailing)) : 1
        let top = textTop(height: size.height, lines: lines)
        let first = top + metrics.baseline
        return ViewDimensions(size: size, explicit: [
            VerticalAlignment.firstTextBaseline.key: first,
            VerticalAlignment.lastTextBaseline.key: first + drawnPitch * CGFloat(lines - 1),
        ])
    }

    /// The text's rectangle within the frame: one line, or the lines of a vertical field.
    package var textRect: CGRect {
        let insets = insets
        let lineHeight = metrics.lineHeight
        let width = max(0, frame.width - insets.leading - insets.trailing)
        let lines = isVertical ? lineCount(width: width) : 1
        let height = drawnPitch * CGFloat(lines - 1) + lineHeight
        // iOS draws a bordered vertical field's text a little further out than it wraps it.
        let shift = isVertical && bezel != .plain ? PlatformMetrics.textFieldVerticalTextShift : 0
        // iOS 27.2 draws a plain field's text a point below where its baseline guide puts it
        // (ios/textfield/basic `plain`, ios/controls/disabled-inputs `plainField`).
        let drawn = bezel == .plain && !isVertical ? PlatformMetrics.textFieldPlainDrawOffset : 0
        return CGRect(x: insets.leading + shift, y: textTop(height: frame.height, lines: lines) + drawn, width: width, height: height)
    }

    override package func paintSelf(into list: inout DisplayList, context: PaintContext) {
        let bounds = absoluteBounds(context)
        let enabled = environment.isEnabled
        if bezel != .plain && PlatformMetrics.textFieldBorderInside {
            // iOS: a 0.5 pt border inside the frame (ios/textfield/basic).
            let border = PlatformMetrics.textFieldBorderWidth
            let radius = (isVertical ? nil : PlatformMetrics.textFieldLineCornerRadius) ?? PlatformMetrics.textFieldCornerRadius
            if isVertical, let alpha = PlatformMetrics.textFieldVerticalBorderAlpha {
                // A vertical field's border is fainter and a point wide, half of it outside the
                // frame (ios/textfield/vertical: (227) on both sides of the edge).
                list.append(.fillRRect(bounds.insetBy(dx: -border, dy: -border), cornerRadius: radius + border, environment._ink(alpha)))
            } else {
                list.append(.fillRRect(bounds, cornerRadius: radius, environment._ink(PlatformMetrics.textFieldBorderAlpha)))
            }
            list.append(.fillRRect(bounds.insetBy(dx: border, dy: border), cornerRadius: radius - border,
                                   environment._controlBackground.multiplyingAlpha(by: enabled || environment._isDark ? 1 : PlatformMetrics.textFieldDisabledFillAlpha)))
            // A disabled field on the dark appearance is a shade lighter, (5, 5, 5) (ios/dark/controls).
            if !enabled && environment._isDark {
                list.append(.fillRRect(bounds.insetBy(dx: border, dy: border), cornerRadius: radius - border, environment._ink(5.0 / 255)))
            }
        } else if bezel != .plain {
            let outer = bounds.insetBy(dx: -PlatformMetrics.textFieldBorderWidth, dy: -PlatformMetrics.textFieldBorderWidth)
            // macOS 27.0.1: a disabled field is drawn as an enabled one (textfield/basic, dark/disabled-inputs).
            let dark = environment._isDark
            let borderRadius = environment.platformProfile.metrics.textFieldSizedBorderRadii[environment.controlSize] ?? PlatformMetrics.textFieldBezelBorderRadius
            let bezelRadius = borderRadius - PlatformMetrics.textFieldBezelBorderRadius + PlatformMetrics.textFieldBezelRadius
            list.append(.fillPath(Path(roundedRect: outer, cornerRadius: borderRadius, style: .continuous),
                                  environment._ink(dark ? PlatformMetrics.textFieldBorderAlphaDark : PlatformMetrics.textFieldBorderAlpha)))
            list.append(.fillPath(Path(roundedRect: bounds, cornerRadius: bezelRadius, style: .continuous),
                                  dark ? PlatformMetrics.textFieldFillDark : PlatformMetrics.textFieldFill))
            if runtime.focusedTextFieldIdentifier == identifier {
                let ring = bounds.insetBy(dx: -PlatformMetrics.focusRingWidth / 2, dy: -PlatformMetrics.focusRingWidth / 2)
                list.append(.strokePath(Path(roundedRect: ring, cornerRadius: PlatformMetrics.textFieldCornerRadius + PlatformMetrics.focusRingWidth / 2, style: .circular),
                                        style: StrokeStyle(lineWidth: PlatformMetrics.focusRingWidth),
                                        Color.accentColor.opacity(PlatformMetrics.focusRingOpacity).resolve(in: environment)))
            }
        }
        let text = displayText
        var rect = context.absoluteRect(textRect)
        if view.searchSubmit != nil { rect.origin.y -= displayText.isEmpty ? PlatformMetrics.searchPromptRise : PlatformMetrics.searchTextRise }
        let font = resolvedFont
        // An iOS search field right to left is not mirrored, but its text ends half a point
        // from its right edge, the caret after it (after the prompt too) and cut off at the
        // edge (ios/search/rtl: the text ends at 271.5 and the caret's bar at 272).
        let clip = rect
        let endsAtRight = environment._textFieldEndsAtRightEdge && !view.isSecure && wrappedLayout(width: rect.width) == nil
        var caretRect = rect
        if endsAtRight {
            let end = rect.width - 0.5
            rect.origin.x += max(0, end - textWidth(text.isEmpty ? view.placeholder : text))
            caretRect.origin.x += max(0, end - textWidth(text))
        } else if !environment.platformProfile.isIOS, environment.layoutDirection == .rightToLeft, wrappedLayout(width: rect.width) == nil {
            // macOS under the system's right-to-left setting (layout/rtl-fields, captured with
            // the setting; Docs/elements/Layout.md): a one-line field's text, prompt and
            // bullets are the mirror image of the left-to-right field's, ending as far from the
            // right edge as they started from the left. iOS keeps Latin text at the left.
            let bullets = PlatformMetrics.secureBulletInset * 2 + PlatformMetrics.secureBulletDiameter + PlatformMetrics.secureBulletPitch * CGFloat(max(0, text.count - 1))
            let end = bounds.minX + bounds.maxX - rect.minX
            func start(_ width: CGFloat) -> CGFloat { max(rect.minX, end - width) }
            caretRect.origin.x = start(view.isSecure ? bullets : textWidth(text))
            rect.origin.x = text.isEmpty ? start(textWidth(view.placeholder)) : caretRect.origin.x
        }
        let focused = runtime.focusedTextFieldIdentifier == identifier && enabled
        let singleLine = wrappedLayout(width: rect.width) == nil && !endsAtRight
        // One line too long for the field (textfield/long, ios/textfield/long, ios/search/long):
        // while editing it scrolls to keep the caret in sight; otherwise it starts at its
        // beginning, cut off on macOS, ended by "…" on iOS, faded out in an iOS search field.
        var shownText = text, shownPrompt = view.placeholder
        var fades = false
        scrollOffset = singleLine && focused && !view.isSecure ? editingScroll(text, width: rect.width) : 0
        if singleLine, !focused, environment.platformProfile.isIOS, !view.isSecure {
            fades = view.searchSubmit != nil && textWidth(text) > clip.width
            if !fades { shownText = truncated(text, width: clip.width) }
            shownPrompt = truncated(shownPrompt, width: clip.width)
        }
        if singleLine {
            let shift = alignmentShift(room: clip.width, width: text.isEmpty ? textWidth(shownPrompt) : view.isSecure ? secureWidth(text) : textWidth(shownText))
            caretRect.origin.x += text.isEmpty ? alignmentShift(room: clip.width, width: 0) : shift
            rect.origin.x += shift
        }
        rect.origin.x -= scrollOffset
        caretRect.origin.x -= scrollOffset
        drawnTextOffset = caretRect.minX - clip.minX
        let baseline = CGPoint(x: rect.minX, y: rect.minY + metrics.baseline)
        if focused, scrollOffset > 0 {
            list.withSavedState { list in
                list.append(.clipRect(clip))
                paintSelection(into: &list, rect: rect, text: text)
            }
        } else if focused {
            paintSelection(into: &list, rect: rect, text: text)
        }
        if text.isEmpty {
            if !view.placeholder.isEmpty, !environment._textFieldHidesPrompt {
                // macOS: a plain field's prompt is the ink at 191/255 in the light appearance
                // (textfield/styles `plainEmpty`, textfield/vertical `reserved`).
                let plainPrompt = bezel == .plain && !view.inGroupedForm && !environment._isDark && view.searchSubmit == nil
                    ? PlatformMetrics.textFieldPlainPlaceholderAlpha.map { environment._ink($0) } : nil
                let clipsPrompt = singleLine && textWidth(shownPrompt) > clip.width
                if clipsPrompt { list.append(.save); list.append(.clipRect(clip)) }
                list.append(.drawText(shownPrompt, DisplayFont(font), origin: baseline, plainPrompt ?? ((view.inGroupedForm && !environment.platformProfile.isIOS ? (environment._isDark ? PlatformMetrics.formGroupedPromptDark : PlatformMetrics.formGroupedPrompt) : nil) ?? (environment._isDark ? PlatformMetrics.textFieldPlaceholderDark : (view.searchSubmit != nil ? PlatformMetrics.searchPlaceholder : nil)) ?? (isVertical ? PlatformMetrics.textFieldVerticalPlaceholder : nil) ?? PlatformMetrics.textFieldPlaceholder) ?? Color.secondary.resolve(in: environment)))
                if clipsPrompt { list.append(.restore) }
            }
        } else if view.isSecure {
            let color = (environment.foregroundColor ?? .primary).resolve(in: environment)
            let radius = PlatformMetrics.secureBulletDiameter / 2
            var x = rect.minX + PlatformMetrics.secureBulletInset + radius
            let y = baseline.y - PlatformMetrics.secureBulletBaselineOffset
            for _ in text {
                guard x + radius <= clip.maxX + 0.5 else { break }
                list.append(.fillPath(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius)), color))
                x += PlatformMetrics.secureBulletPitch
            }
        } else if PlatformMetrics.textFieldRedactsText && environment._drawsPlaceholders {
            // iOS (ios/redacted/controls): a redacted field's text is one placeholder bar.
            let bar = _Placeholder.bar(lineX: baseline.x, baseline: baseline.y, width: min(_Placeholder.width(of: text, font: font), rect.width),
                                       font: font, profile: environment.platformProfile)
            list.append(.fillRRect(bar.rect, cornerRadius: bar.radius, environment._placeholderColor))
        } else {
            var color = (environment.foregroundColor ?? .primary).resolve(in: environment)
            // macOS: a plain field's own text is the ink at 249/255, stronger than the label
            // colour (textfield/styles `plain`, textfield/vertical).
            if bezel == .plain, environment.foregroundColor == nil, let alpha = PlatformMetrics.textFieldPlainTextAlpha {
                color = environment._ink(alpha)
            }
            if !enabled && PlatformMetrics.textFieldDisabledDimsText {
                // A plain field's text is half strength, a bezelled one's fainter (button/disabled-inputs).
                color = color.multiplyingAlpha(by: bezel == .plain ? PlatformMetrics.textFieldPlainDisabledTextAlpha : PlatformMetrics.disabledLabelOpacity)
            }
            list.withSavedState { list in
                list.append(.clipRect(clip))
                if let layout = wrappedLayout(width: rect.width) {
                    var y = baseline.y
                    for line in layout.lines {
                        for fragment in line.fragments where !fragment.text.isEmpty {
                            list.append(.drawText(fragment.text, DisplayFont(font), origin: CGPoint(x: rect.minX + fragment.x, y: y), color))
                        }
                        y += drawnPitch
                    }
                } else {
                    if fades {
                        let end = clip.maxX - PlatformMetrics.searchTextFadeTrailing
                        let ramp = CGRect(x: end - PlatformMetrics.searchTextFadeWidth, y: clip.minY, width: PlatformMetrics.searchTextFadeWidth, height: clip.height)
                        list.append(.beginMask(bounds: clip))
                        list.append(.fillRect(CGRect(x: clip.minX, y: clip.minY, width: max(0, ramp.minX - clip.minX), height: clip.height), RGBA(r: 0, g: 0, b: 0, a: 1)))
                        LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                            ._fill(Path(ramp), in: ramp, eoFill: false, environment: environment, scale: context.scale, into: &list)
                        list.append(.beginMasked)
                    }
                    list.append(.drawText(shownText, DisplayFont(font), origin: baseline, color))
                    if fades { list.append(.endGroup) }
                }
            }
        }
        if focused {
            if endsAtRight {
                list.withSavedState { list in
                    list.append(.clipRect(clip))
                    paintCaret(into: &list, rect: caretRect, text: text)
                }
            } else {
                paintCaret(into: &list, rect: singleLine ? caretRect : rect, text: text)
            }
            paintMarkedText(into: &list, rect: rect, text: text)
        }
    }

    // MARK: Long and aligned lines

    /// How far a long line is scrolled while it is edited.
    package private(set) var scrollOffset: CGFloat = 0
    /// Where the text was last painted from its rectangle's left edge.
    private var drawnTextOffset: CGFloat = 0

    private func editingScroll(_ text: String, width: CGFloat) -> CGFloat {
        // The caret after the text needs half its width (iOS's bar stays inside the field).
        let full = textWidth(text) + (PlatformMetrics.textCaretIsRounded && environment._textFieldEndCaretOffset == nil ? PlatformMetrics.textCaretWidth / 2 : 0)
        guard full > width else { return 0 }
        let caret = position(of: selection?.upperBound ?? text.utf16.count, in: text, width: width).x
        if PlatformMetrics.textFieldScrollCentersCaret {
            // Selecting everything, as focus does, leaves the text where it is.
            if let selection, selection.lowerBound == 0, selection.upperBound == text.utf16.count { return min(scrollOffset, full - width) }
            let offset = caret < scrollOffset || caret > scrollOffset + width ? caret - width / 2 : scrollOffset
            return min(max(0, offset), full - width)
        }
        // iOS keeps some of the text after the caret in sight too (one measured place).
        let ahead = min(PlatformMetrics.textFieldScrollMargin, full - caret)
        var offset = scrollOffset
        if caret + ahead - offset > width { offset = caret + ahead - width }
        if caret < offset { offset = caret }
        return min(max(0, offset), full - width)
    }

    /// `text` as iOS shows it at rest: whole, or its start and "…" within `width`.
    private func truncated(_ text: String, width: CGFloat) -> String {
        guard !text.isEmpty, textWidth(text) > width else { return text }
        let layout = runtime.layoutText([StyledRun(text, font: resolvedFont)], options: TextLayoutOptions(lineLimit: 1), width: width)
        return layout.lines.first.map { $0.fragments.map(\.text).joined() } ?? text
    }

    private func secureWidth(_ text: String) -> CGFloat {
        PlatformMetrics.secureBulletInset * 2 + PlatformMetrics.secureBulletDiameter + PlatformMetrics.secureBulletPitch * CGFloat(max(0, text.count - 1))
    }

    /// `multilineTextAlignment` on one line (textfield/aligned, ios/textfield/aligned): the room
    /// left over goes before it. A line with none starts at its beginning. Right to left a
    /// leading line is placed by its own rules above, and a trailing one ends at the left.
    private func alignmentShift(room: CGFloat, width: CGFloat) -> CGFloat {
        let free = max(0, room - width)
        let rightToLeft = environment.layoutDirection == .rightToLeft
        switch environment.multilineTextAlignment {
        case .leading: return 0
        case .center: return (rightToLeft && !environment.platformProfile.isIOS ? -1 : 1) * free / 2
        case .trailing: return rightToLeft ? (environment.platformProfile.isIOS ? 0 : -free) : free
        }
    }

    // MARK: Caret and selection

    /// The line index and x offset (from the text rect's leading edge) of a UTF-16 offset.
    private func position(of offset: Int, in text: String, width: CGFloat) -> (line: Int, x: CGFloat) {
        let utf16 = text.utf16
        let clamped = min(max(0, offset), utf16.count)
        if view.isSecure {
            return (0, clamped == 0 ? 0 : PlatformMetrics.secureBulletInset + PlatformMetrics.secureBulletPitch * CGFloat(clamped))
        }
        if let layout = wrappedLayout(width: width) {
            let index = utf16.index(utf16.startIndex, offsetBy: clamped)
            for (number, line) in layout.lines.enumerated() {
                let last = number == layout.lines.count - 1
                if index < line.range.upperBound || last {
                    let start = line.range.lowerBound
                    let prefix = index >= start ? String(text[start..<max(start, index)]) : ""
                    return (number, (line.fragments.first?.x ?? 0) + textWidth(prefix))
                }
            }
            return (0, 0)
        }
        let index = utf16.index(utf16.startIndex, offsetBy: clamped)
        return (0, textWidth(String(text[..<index])))
    }

    private var caretColor: RGBA {
        if environment._tint == nil, !environment._isDark, let color = PlatformMetrics.textCaretColor { return color }
        return PlatformMetrics.textCaretUsesAccent ? (environment._tint ?? Color.accentColor).resolve(in: environment) : (environment.foregroundColor ?? .primary).resolve(in: environment)
    }

    private func paintSelection(into list: inout DisplayList, rect: CGRect, text: String) {
        guard let selection, !selection.isEmpty, !text.isEmpty else { return }
        let lineHeight = metrics.lineHeight
        let start = position(of: selection.lowerBound, in: text, width: rect.width)
        let end = position(of: selection.upperBound, in: text, width: rect.width)
        let color = PlatformMetrics.textSelectionColor
        for line in start.line...end.line {
            let from = line == start.line ? start.x : 0
            let to = line == end.line ? end.x : rect.width
            guard to > from else { continue }
            list.append(.fillRect(CGRect(x: rect.minX + from, y: rect.minY + drawnPitch * CGFloat(line), width: to - from, height: lineHeight), color))
        }
    }

    /// The input method's marked text: a 1 pt underline in the text colour under the marked
    /// run (AppKit underlines the composition; the segments' thick and thin lines are not kept).
    private func paintMarkedText(into list: inout DisplayList, rect: CGRect, text: String) {
        guard let markedRange, !markedRange.isEmpty, !text.isEmpty else { return }
        let lineHeight = metrics.lineHeight
        let start = position(of: markedRange.lowerBound, in: text, width: rect.width)
        let end = position(of: markedRange.upperBound, in: text, width: rect.width)
        for line in start.line...end.line {
            let from = line == start.line ? start.x : 0
            let to = line == end.line ? end.x : rect.width
            guard to > from else { continue }
            list.append(.fillRect(CGRect(x: rect.minX + from, y: rect.minY + drawnPitch * CGFloat(line) + lineHeight - 1.5, width: to - from, height: 1), caretColor))
        }
    }

    /// The insertion point: a `textCaretWidth` bar the line's height, in the text colour
    /// (macOS) or the accent (iOS); unverified against the platforms (the goldens never focus).
    private func paintCaret(into list: inout DisplayList, rect: CGRect, text: String) {
        guard let selection, selection.isEmpty else { return }
        let lineHeight = metrics.lineHeight
        let caret = position(of: selection.lowerBound, in: text, width: rect.width)
        let width = PlatformMetrics.textCaretWidth
        if PlatformMetrics.textCaretIsRounded {
            let height = PlatformMetrics.textCaretHeight ?? lineHeight
            // On the pixel above (0 to 26 in a plain field of 26, 4 to 30 in a bordered one of
            // 34), and never past the field's left edge.
            let y = ((rect.minY + drawnPitch * CGFloat(caret.line) + (lineHeight - height) / 2) * 2).rounded(.down) / 2
            var bar = CGRect(x: max(rect.minX + scrollOffset, rect.minX + caret.x - width / 2), y: y, width: width, height: height)
            if let offset = environment._textFieldEndCaretOffset, selection.lowerBound == text.utf16.count {
                bar.origin.x = rect.minX + scrollOffset - offset - width / 2
            }
            list.append(.fillRRect(bar, cornerRadius: width / 2, caretColor))
            return
        }
        list.append(.fillRect(CGRect(x: rect.minX + caret.x - width / 2, y: rect.minY + drawnPitch * CGFloat(caret.line), width: width, height: lineHeight), caretColor))
    }

    // MARK: Interaction

    package func pressBegan() {}
    package func pressEnded(inside: Bool) {
        guard inside, environment.isEnabled else { return }
        runtime.focusTextField(identifier)
    }

    package var semantics: SemanticsNode {
        let absolute = frameInRoot
        let rect = textRect.offsetBy(dx: absolute.minX, dy: absolute.minY)
        var info = TextInputInfo(text: displayText, placeholder: view.placeholder, isSecure: view.isSecure,
                                 textRect: rect, font: DisplayFont(resolvedFont), isEnabled: environment.isEnabled)
        if isVertical {
            info.isMultiline = true
            info.lineHeight = drawnPitch
            info.firstBaseline = metrics.baseline
        }
        info.paintsCaret = true
        if !isVertical {
            info.textOffset = drawnTextOffset
            info.textAlignment = alignmentShift(room: 1, width: 0)
        }
        info.inputMode = environment._keyboardType.inputMode
        info.inputType = view.isSecure ? "password" : environment._keyboardType.inputType
        info.autocomplete = environment._textContentType?.rawValue
        info.autocapitalize = environment._textInputAutocapitalization?.kind.token
        info.enterKeyHint = environment._submitLabel.key.enterKeyHint
        info.autocorrect = !environment.autocorrectionDisabled
        // A selection binding's value reaches the host's input when it differs from the host's own.
        if let range = view.selection?.wrappedValue?.range {
            let text = displayText, utf16 = text.utf16
            let start = utf16.distance(from: utf16.startIndex, to: min(range.lowerBound, text.endIndex))
            let end = utf16.distance(from: utf16.startIndex, to: min(range.upperBound, text.endIndex))
            if selection != start..<end { info.selection = TextRange(start: start, end: end) }
        }
        return SemanticsNode(role: .textField, label: view.placeholder.isEmpty ? view.title : view.placeholder, frame: absolute, identifier: identifier, textInput: info)
    }

    /// The host's input changed: push the text into the binding, or hold it until the value
    /// field commits. The caret follows the end of the text until the host says otherwise.
    package func setText(_ text: String) {
        selection = text.utf16.count..<text.utf16.count
        if view.commitsOnSubmit {
            guard editBuffer != text else { return }
            editBuffer = text
            runtime.requestLayout()
            return
        }
        guard view.text.wrappedValue != text else { return }
        view.text.wrappedValue = text
    }

    /// The host's selection changed (UTF-16 offsets).
    package func setSelection(start: Int, end: Int) {
        let range = min(start, end)..<max(start, end)
        if let binding = view.selection {
            let text = displayText, utf16 = text.utf16
            let lower = utf16.index(utf16.startIndex, offsetBy: min(range.lowerBound, utf16.count))
            let upper = utf16.index(utf16.startIndex, offsetBy: min(range.upperBound, utf16.count))
            let value = TextSelection(range: lower..<upper)
            if binding.wrappedValue != value { binding.wrappedValue = value }
        }
        guard selection != range else { return }
        selection = range
        runtime.setNeedsDisplay()
    }

    package func setMarkedRange(_ range: Range<Int>?) {
        guard markedRange != range else { return }
        markedRange = range
        runtime.setNeedsDisplay()
    }

    private func commitEdit() {
        guard let buffer = editBuffer else { return }
        editBuffer = nil
        if view.text.wrappedValue != buffer { view.text.wrappedValue = buffer }
        runtime.requestLayout()
    }

    package func submit() {
        commitEdit()
        view.onCommit?()
        if let search = view.searchSubmit { search.run(.search) } else { environment.submitHandlers.run(.text) }
    }

    package func focusChanged(_ focused: Bool) {
        if focused {
            if selection == nil { selection = displayText.utf16.count..<displayText.utf16.count }
        } else {
            commitEdit()
            selection = nil
        }
        view.onEditingChanged?(focused)
        runtime.setNeedsDisplay()
    }
}

/// A node whose text the host's input edits (text fields and editors).
@MainActor
package protocol _TextInputNode: AnyObject {
    func setText(_ text: String)
    func submit()
    /// The host's selection changed (UTF-16 offsets).
    func setSelection(start: Int, end: Int)
    /// The host's input method marked `range` (nil: nothing marked).
    func setMarkedRange(_ range: Range<Int>?)
    /// Keyboard focus arrived or left.
    func focusChanged(_ focused: Bool)
}

extension _TextInputNode {
    package func setSelection(start: Int, end: Int) {}
    package func setMarkedRange(_ range: Range<Int>?) {}
    package func focusChanged(_ focused: Bool) {}
}

extension TextFieldNode: _TextInputNode {}

extension Runtime {
    package func textInputNode(_ semanticsIdentifier: Int) -> (any _TextInputNode)? {
        interactiveNodes.first(where: { $0.semantics.identifier == semanticsIdentifier }) as? any _TextInputNode
    }

    /// Text typed into the field with this semantics identifier (from the host's input element).
    public func textField(_ semanticsIdentifier: Int, didChange text: String) {
        guard let node = textInputNode(semanticsIdentifier) else {
            platformTree(handling: semanticsIdentifier)?.textField(semanticsIdentifier, didChange: text)
            return
        }
        node.setText(text)
    }

    /// Whether the field takes the browser's paste itself: a SwiftUI field keeps the browser's
    /// own insertion; a UIKit text view inside a representable may take it (its paste delegate).
    public func textFieldTakesPaste(_ semanticsIdentifier: Int) -> Bool {
        guard textInputNode(semanticsIdentifier) == nil else { return false }
        return platformTree(handling: semanticsIdentifier)?.textFieldTakesPaste(semanticsIdentifier) ?? false
    }

    /// The clipboard's items for a paste the field takes.
    public func textField(_ semanticsIdentifier: Int, paste items: [ExternalDragItem]) {
        guard textInputNode(semanticsIdentifier) == nil else { return }
        platformTree(handling: semanticsIdentifier)?.textField(semanticsIdentifier, paste: items)
    }

    /// Return pressed in the field with this identifier (an editor inserts a newline).
    public func textFieldDidSubmit(_ semanticsIdentifier: Int) {
        guard let node = textInputNode(semanticsIdentifier) else {
            platformTree(handling: semanticsIdentifier)?.textFieldDidSubmit(semanticsIdentifier)
            return
        }
        node.submit()
    }

    /// The host's selection or caret moved in the field with this identifier (UTF-16 offsets).
    public func textField(_ semanticsIdentifier: Int, selectionStart start: Int, end: Int) {
        textInputNode(semanticsIdentifier)?.setSelection(start: start, end: end)
    }

    /// The host's input method is composing in the field (pf-native-text).
    public func textField(_ semanticsIdentifier: Int, markedRange range: Range<Int>?) {
        textInputNode(semanticsIdentifier)?.setMarkedRange(range)
    }

    /// The host's textarea scrolled: the editor's painted text follows.
    public func textField(_ semanticsIdentifier: Int, scrolledTo offset: CGFloat) {
        (textInputNode(semanticsIdentifier) as? TextEditorNode)?.setScrollOffset(offset)
    }

    /// The host's input gained or lost focus.
    public func textField(_ semanticsIdentifier: Int, focused: Bool) {
        if let tree = platformTree(handling: semanticsIdentifier) {
            tree.textField(semanticsIdentifier, focused: focused)
            return
        }
        if focused {
            focusTextField(semanticsIdentifier)
        } else if focusedTextFieldIdentifier == semanticsIdentifier {
            focusTextField(nil)
        }
    }
}
