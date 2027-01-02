// UITextView (Docs/elements/UIKit/TextView.md): a scroll view showing wrapped text, editable
// through the host's multi-line input. The geometry is UIKit's on the iPhone SE simulator
// (uikit/textview/*): the container insets (8 above and below), the 5 pt line fragment padding,
// lines on the font's pitch with the first baseline an ascender below the top inset, and
// `sizeThatFits` giving the text's used width plus the insets and the label height for the
// lines plus the insets. Attributed runs, links (attributed or detected) in iOS 26's link
// blue, a selection painted while editing, text wrapping around exclusion paths and the
// Helvetica 12 default font are measured on uikit/textview/looks.
import WebFoundation   // NSItemProvider on Linux, where Foundation has none
#if !os(WASI)
import Foundation
#endif

/// The methods a text view's delegate implements.
@preconcurrency @MainActor
public protocol UITextViewDelegate: UIScrollViewDelegate {
    func textViewShouldBeginEditing(_ textView: UITextView) -> Bool
    func textViewDidBeginEditing(_ textView: UITextView)
    func textViewShouldEndEditing(_ textView: UITextView) -> Bool
    func textViewDidEndEditing(_ textView: UITextView)
    func textViewDidChange(_ textView: UITextView)
    func textViewDidChangeSelection(_ textView: UITextView)
    /// A link was tapped: return false to keep UIKitWeb from opening it.
    func textView(_ textView: UITextView, shouldInteractWith URL: URL, in characterRange: NSRange, interaction: UITextItemInteraction) -> Bool
}

extension UITextViewDelegate {
    public func textViewShouldBeginEditing(_ textView: UITextView) -> Bool { true }
    public func textViewDidBeginEditing(_ textView: UITextView) {}
    public func textViewShouldEndEditing(_ textView: UITextView) -> Bool { true }
    public func textViewDidEndEditing(_ textView: UITextView) {}
    public func textViewDidChange(_ textView: UITextView) {}
    public func textViewDidChangeSelection(_ textView: UITextView) {}
    public func textView(_ textView: UITextView, shouldInteractWith URL: URL, in characterRange: NSRange, interaction: UITextItemInteraction) -> Bool { true }
}

/// A text view's `delegate` is typed as the scroll view delegate, as UIKit's property is to Swift
/// code that reaches it through a scroll view; there the text view delegate's methods are
/// optional, so an app calls them as `textView.delegate?.textViewDidChange?(textView)` (IceCubes'
/// composer). These answer such a call: the delegate's method when the delegate is a text view
/// delegate, and nil for any other delegate.
extension UIScrollViewDelegate {
    public var textViewDidChange: (@MainActor (UITextView) -> Void)? {
        guard let delegate = self as? any UITextViewDelegate else { return nil }
        return { delegate.textViewDidChange($0) }
    }
    public var textViewDidChangeSelection: (@MainActor (UITextView) -> Void)? {
        guard let delegate = self as? any UITextViewDelegate else { return nil }
        return { delegate.textViewDidChangeSelection($0) }
    }
    public var textViewDidBeginEditing: (@MainActor (UITextView) -> Void)? {
        guard let delegate = self as? any UITextViewDelegate else { return nil }
        return { delegate.textViewDidBeginEditing($0) }
    }
    public var textViewDidEndEditing: (@MainActor (UITextView) -> Void)? {
        guard let delegate = self as? any UITextViewDelegate else { return nil }
        return { delegate.textViewDidEndEditing($0) }
    }
}

/// How a text item was interacted with (a tap invokes the default action).
public enum UITextItemInteraction: Int, Sendable { case invokeDefaultAction = 0, presentActions, preview }

/// The kinds of data a non-editable text view turns into links; only `.link` (URLs starting
/// `http://`, `https://` or `www.`) is detected here.
public struct UIDataDetectorTypes: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let phoneNumber = UIDataDetectorTypes(rawValue: 1 << 0)
    public static let link = UIDataDetectorTypes(rawValue: 1 << 1)
    public static let address = UIDataDetectorTypes(rawValue: 1 << 2)
    public static let calendarEvent = UIDataDetectorTypes(rawValue: 1 << 3)
    public static let shipmentTrackingNumber = UIDataDetectorTypes(rawValue: 1 << 4)
    public static let flightNumber = UIDataDetectorTypes(rawValue: 1 << 5)
    public static let lookupSuggestion = UIDataDetectorTypes(rawValue: 1 << 6)
    public static let all = UIDataDetectorTypes(rawValue: UInt.max)
}

/// A scrollable, multiline text region.
@preconcurrency @MainActor
open class UITextView: UIScrollView, HostTextInput, UITextInput, UITextPasteConfigurationSupporting, _UITextPasteTarget {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    public required init?(coder: NSCoder) { return nil }

    open var text: String! = "" {
        didSet {
            if !settingAttributedText { storedAttributedText = nil }
            if text != oldValue { textDidChange() }
            if selectedRange.location + selectedRange.length > (text ?? "").utf16.count {
                selectedRange = NSRange(location: (text ?? "").utf16.count, length: 0)
            }
        }
    }
    /// Attributed text: its runs' fonts, colours and links draw as they are; `text` and `font`
    /// follow the string and its first run.
    open var attributedText: NSAttributedString! {
        get { storedAttributedText ?? NSAttributedString(string: text ?? "", attributes: [.font: resolvedFont, .foregroundColor: textColor ?? UIColor.label]) }
        set {
            storedAttributedText = newValue
            settingAttributedText = true
            text = newValue?.string ?? ""
            settingAttributedText = false
            if let first = newValue?.uniformAttributes {
                if let font = first[.font] as? UIFont { self.font = font }
                if let color = first[.foregroundColor] as? UIColor { textColor = color }
            }
            textDidChange()
        }
    }
    private var storedAttributedText: NSAttributedString?

    /// The attributes text typed next takes: the ones set, else those of the character before
    /// the caret (the first character's at the start), else the view's font and colour.
    /// Changing the selection drops the ones set.
    open var typingAttributes: [NSAttributedString.Key: Any] {
        get {
            if let storedTypingAttributes { return storedTypingAttributes }
            if let storedAttributedText, storedAttributedText.length > 0 {
                let location = min(max(0, selectedRange.location - 1), storedAttributedText.length - 1)
                return storedAttributedText.attributes(at: location, effectiveRange: nil)
            }
            return [.font: resolvedFont, .foregroundColor: textColor ?? UIColor.label]
        }
        set { storedTypingAttributes = newValue }
    }
    private var storedTypingAttributes: [NSAttributedString.Key: Any]?
    private var settingAttributedText = false
    /// The font; nil draws UIKit's default, Helvetica 12 (its iOS metrics: 13.8 pt lines).
    open var font: UIFont? { didSet { textDidChange() } }
    /// A text-style font follows the content size category of the view's traits, as a label's
    /// does.
    open var adjustsFontForContentSizeCategory = false { didSet { if adjustsFontForContentSizeCategory { followContentSizeCategory() } } }

    private func followContentSizeCategory() {
        guard adjustsFontForContentSizeCategory, let font, let style = font.textStyle else { return }
        let scaled = UIFont.preferredFont(forTextStyle: style, compatibleWith: traitCollection)
        if scaled != font { self.font = scaled }
    }

    override open func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory { followContentSizeCategory() }
    }
    open var textColor: UIColor? = .label { didSet { if !applyingTextStorageEdit { invalidateTextStorage() }; setNeedsDisplay() } }
    /// The kinds of data a non-editable view shows as links.
    open var dataDetectorTypes: UIDataDetectorTypes = [] { didSet { textDidChange() } }
    /// The attributes links draw with: a `.foregroundColor` replaces the link blue.
    open var linkTextAttributes: [NSAttributedString.Key: Any] = [:] { didSet { setNeedsDisplay() } }
    /// The selection (UTF-16 offsets), painted while the view is editing.
    open var selectedRange = NSRange(location: 0, length: 0) {
        didSet {
            guard selectedRange != oldValue else { return }
            // A new selection takes the attributes of the text it is in, as UIKit's does.
            storedTypingAttributes = nil
            // A new selection ends the replace-on-insert mode, as UIKit's does.
            if !insertingText { clearsOnInsertion = false }
            setNeedsDisplay()
            textViewDelegate?.textViewDidChangeSelection(self)
        }
    }
    /// iOS 26's link colour in a text view (uikit/textview/looks: 0/136/255).
    static let linkColor = UIColor(_light: RGBA(r: 0, g: 136, b: 255), _dark: RGBA(r: 10, g: 132, b: 255))
    /// The selection highlight and its handles (the highlight darkens the ground like a
    /// multiply: 194/210/231 over systemGray6, 204/221/238 over white).
    static let selectionColor = RGBA(r: 204, g: 221, b: 238)
    static let selectionHandleColor = RGBA(r: 20, g: 111, b: 225)
    open var textAlignment: NSTextAlignment = .natural { didSet { layoutManager.invalidateLines(); setNeedsDisplay() } }
    open var isEditable = true
    open var isSelectable = true
    open var textContainerInset = UIEdgeInsets(top: 8, left: 0, bottom: 8, right: 0) { didSet { textDidChange() } }
    /// The container lines are laid out in: the view's width inside its insets.
    public let textContainer = NSTextContainer()
    /// The layout manager answering where the view's glyphs and lines are.
    public let layoutManager = NSLayoutManager()
    /// The text as TextKit sees it: edits to it show in the view, and the view's text is in it.
    open var textStorage: NSTextStorage {
        textStorageVended = true
        syncTextStorage()
        return ownTextStorage
    }
    private let ownTextStorage = NSTextStorage()
    /// The storage is filled from the view's text when next asked for, after the text changed;
    /// once it has been asked for, at once, since the caller may hold it.
    private var textStorageIsStale = true
    private var textStorageVended = false
    private var updatingTextStorage = false
    private var applyingTextStorageEdit = false
    /// Told before and after the text or selection changes (`UITextInput`).
    open weak var inputDelegate: (any UITextInputDelegate)?
    open var keyboardType: UIKeyboardType = .default
    open var returnKeyType: UIReturnKeyType = .default
    open var enablesReturnKeyAutomatically = false
    open var autocapitalizationType: UITextAutocapitalizationType = .sentences
    open var autocorrectionType: UITextAutocorrectionType = .default
    /// Secure entry: the host's element takes no autocorrection, and the text cannot be copied
    /// or cut. A text view shows its text either way, as UIKit's does.
    open var isSecureTextEntry = false
    /// Whether text inserted next replaces all the text (the selection is not shown meanwhile).
    /// Changing the selection, or inserting, turns it off.
    open var clearsOnInsertion = false { didSet { setNeedsDisplay() } }
    private var insertingText = false
    /// The delegate that shapes pasted items before they land (`paste(_:)`).
    open weak var pasteDelegate: (any UITextPasteDelegate)?
    var _pendingPaste: _UITextPaste?
    open var spellCheckingType: UITextSpellCheckingType = .default
    // Kept for the app; the browser's own smart punctuation and keyboard look apply.
    open var smartQuotesType: UITextSmartQuotesType = .default
    open var smartDashesType: UITextSmartDashesType = .default
    open var smartInsertDeleteType: UITextSmartInsertDeleteType = .default
    open var inlinePredictionType: UITextInlinePredictionType = .default
    open var keyboardAppearance: UIKeyboardAppearance = .default
    open var textContentType: UITextContentType?
    /// The delegate is a text view delegate too (`UITextViewDelegate` refines the scroll
    /// view's, as in UIKit).
    open override weak var delegate: (any UIScrollViewDelegate)? {
        didSet { textViewDelegate = delegate as? any UITextViewDelegate }
    }
    private weak var textViewDelegate: (any UITextViewDelegate)?

    public override init(frame: CGRect) {
        super.init(frame: frame)
        isAccessibilityElement = true
        backgroundColor = .systemBackground
        textContainer.size = CGSize(width: 0, height: 10_000_000)
        textContainer.widthTracksTextView = true
        textContainer.owner = self
        ownTextStorage.addLayoutManager(layoutManager)
        layoutManager.addTextContainer(textContainer)
        layoutManager.textView = self
    }

    func textDidChange() {
        if !applyingTextStorageEdit { invalidateTextStorage() }
        layoutManager.invalidateLines()
        invalidateIntrinsicContentSize()
        setNeedsLayout()
        setNeedsDisplay()
    }

    // MARK: Editing

    open var isEditing: Bool { isFirstResponder }
    override open var canBecomeFirstResponder: Bool { isEditable }

    // The views shown for editing (Controls/UIInputView.swift): the accessory along the
    // bottom of the window while editing, and a custom input view in place of the keyboard.
    private var storedInputView: UIView?
    private var storedInputAccessoryView: UIView?
    override open var inputView: UIView? {
        get { storedInputView }
        set { storedInputView = newValue }
    }
    override open var inputAccessoryView: UIView? {
        get { storedInputAccessoryView }
        set { storedInputAccessoryView = newValue }
    }

    nonisolated public static let textDidBeginEditingNotification = Notification.Name("UITextViewTextDidBeginEditingNotification")
    nonisolated public static let textDidChangeNotification = Notification.Name("UITextViewTextDidChangeNotification")
    nonisolated public static let textDidEndEditingNotification = Notification.Name("UITextViewTextDidEndEditingNotification")

    @discardableResult
    override open func becomeFirstResponder() -> Bool {
        guard !isFirstResponder else { return true }
        guard textViewDelegate?.textViewShouldBeginEditing(self) ?? true, super.becomeFirstResponder() else { return false }
        setNeedsDisplay()
        textViewDelegate?.textViewDidBeginEditing(self)
        NotificationCenter.default.post(name: UITextView.textDidBeginEditingNotification, object: self)
        return true
    }

    @discardableResult
    override open func resignFirstResponder() -> Bool {
        guard isFirstResponder else { return true }
        guard textViewDelegate?.textViewShouldEndEditing(self) ?? true, super.resignFirstResponder() else { return false }
        setNeedsDisplay()
        textViewDelegate?.textViewDidEndEditing(self)
        NotificationCenter.default.post(name: UITextView.textDidEndEditingNotification, object: self)
        return true
    }

    override open func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        guard let touch = touches.first else { return }
        let location = touch.location(in: self)
        guard point(inside: location, with: event) else { return }
        if let (url, range) = link(at: location) {
            if textViewDelegate?.textView(self, shouldInteractWith: url, in: range, interaction: .invokeDefaultAction) ?? true {
                UIKitScene.shared.openURL?(url.absoluteString)
            }
            return
        }
        if isEditable { becomeFirstResponder() }
    }

    /// The host's input element changed the text: the selection follows the end.
    func hostDidChange(_ newText: String) {
        guard newText != text else { return }
        var newText = newText
        if clearsOnInsertion, let inserted = Self.inserted(from: text ?? "", to: newText), !inserted.isEmpty {
            // The element added `inserted` to the old text: it replaces the old text instead.
            newText = inserted
            clearsOnInsertion = false
        }
        text = newText
        selectedRange = NSRange(location: newText.utf16.count, length: 0)
        textViewDelegate?.textViewDidChange(self)
        NotificationCenter.default.post(name: UITextView.textDidChangeNotification, object: self)
        textViewDelegate?.textViewDidChangeSelection(self)
    }

    // MARK: Edit actions (UIPasteboard.general; uk-pasteboard)

    /// The selected text (UTF-16 offsets of `selectedRange`).
    private var selectedText: String {
        let utf16 = Array((text ?? "").utf16)
        let start = max(0, min(selectedRange.location, utf16.count)), end = max(start, min(selectedRange.location + selectedRange.length, utf16.count))
        return String(decoding: utf16[start..<end], as: UTF16.self)
    }

    /// Replaces the selection with `replacement` and puts the caret after it (all the text,
    /// when `clearsOnInsertion` is on and there is text to insert).
    private func replaceSelection(with replacement: String) {
        if clearsOnInsertion, !replacement.isEmpty {
            clearsOnInsertion = false
            replaceCharacters(in: NSRange(location: 0, length: (text ?? "").utf16.count), with: replacement)
        } else {
            replaceCharacters(in: selectedRange, with: replacement)
        }
    }

    /// The text an edit from `old` to `new` inserted, when it only added text (nil when it removed
    /// some of the old text).
    static func inserted(from old: String, to new: String) -> String? {
        let before = Array(old.utf16), after = Array(new.utf16)
        guard after.count > before.count else { return nil }
        var prefix = 0
        while prefix < before.count, before[prefix] == after[prefix] { prefix += 1 }
        var suffix = 0
        while suffix < before.count - prefix, before[before.count - 1 - suffix] == after[after.count - 1 - suffix] { suffix += 1 }
        guard prefix + suffix == before.count else { return nil }
        return String(decoding: after[prefix..<(after.count - suffix)], as: UTF16.self)
    }

    /// Replaces a range of the text (UTF-16 offsets) with `replacement`, puts the caret after it
    /// and tells the delegate.
    private func replaceCharacters(in range: NSRange, with replacement: String) {
        let utf16 = Array((text ?? "").utf16)
        let start = max(0, min(range.location, utf16.count)), end = max(start, min(range.location + range.length, utf16.count))
        if storedAttributedText != nil || storedTypingAttributes != nil {
            // Attributed text keeps its runs; what is typed takes the typing attributes.
            let attributes = typingAttributes
            let edited = NSMutableAttributedString(attributedString: attributedText)
            edited.replaceCharacters(in: NSRange(location: start, length: end - start), with: NSAttributedString(string: replacement, attributes: attributes))
            attributedText = edited
        } else {
            text = String(decoding: utf16[..<start], as: UTF16.self) + replacement + String(decoding: utf16[end...], as: UTF16.self)
        }
        insertingText = true
        selectedRange = NSRange(location: start + replacement.utf16.count, length: 0)
        insertingText = false
        textViewDelegate?.textViewDidChange(self)
        NotificationCenter.default.post(name: UITextView.textDidChangeNotification, object: self)
    }

    override open func copy(_ sender: Any?) {
        guard !isSecureTextEntry, selectedRange.length > 0 else { return }
        UIPasteboard.general.string = selectedText
    }

    override open func cut(_ sender: Any?) {
        guard !isSecureTextEntry, isEditable, selectedRange.length > 0 else { return }
        UIPasteboard.general.string = selectedText
        replaceSelection(with: "")
    }

    override var defaultPasteConfiguration: UIPasteConfiguration? { .text }

    /// Pastes the items' text over the selection, as a paste control hands it over (through the
    /// paste delegate when there is one, with the pasteboard's items).
    override open func paste(itemProviders: [NSItemProvider]) {
        let texts = itemProviders.compactMap(\.pastedText)
        guard !texts.isEmpty, pasteDelegate == nil else { return paste(nil) }
        guard isEditable else { return }
        replaceSelection(with: texts.joined())
    }

    /// Pastes the pasteboard's text over the selection; with a paste delegate, each item goes
    /// through the delegate first.
    override open func paste(_ sender: Any?) {
        guard isEditable else { return }
        if let pasteDelegate {
            let range = clearsOnInsertion ? UITextRange(start: beginningOfDocument, end: endOfDocument) : selectedTextRange!
            _UITextPaste.run(on: self, delegate: pasteDelegate, range: range, attributes: typingAttributes)
            return
        }
        guard let string = UIPasteboard.general.string else { return }
        replaceSelection(with: string)
    }

    /// The delegate's default paste: `string` replaces `range` (its runs kept when the view
    /// holds attributed text) and the caret follows it.
    func _pasteDefault(_ string: NSAttributedString, over range: UITextRange) -> UITextRange {
        let characters = characterRange(range)
        clearsOnInsertion = false
        if storedAttributedText != nil {
            let edited = NSMutableAttributedString(attributedString: attributedText)
            edited.replaceCharacters(in: characters, with: string)
            attributedText = edited
            insertingText = true
            selectedRange = NSRange(location: characters.location + string.length, length: 0)
            insertingText = false
            textViewDelegate?.textViewDidChange(self)
            NotificationCenter.default.post(name: UITextView.textDidChangeNotification, object: self)
        } else {
            replaceCharacters(in: characters, with: string.string)
        }
        return UITextRange(start: UITextPosition(offset: characters.location), end: UITextPosition(offset: characters.location + string.length))
    }

    override open func delete(_ sender: Any?) {
        guard isEditable, selectedRange.length > 0 else { return }
        replaceSelection(with: "")
    }

    override open func selectAll(_ sender: Any?) {
        selectedRange = NSRange(location: 0, length: (text ?? "").utf16.count)
    }

    // MARK: Styling edits (allowsEditingTextAttributes)

    /// Whether the person may style the text: with it, `toggleBoldface(_:)`, `toggleItalics(_:)`
    /// and `toggleUnderline(_:)` (the Format menu's Bold, Italic and Underline, ⌘B, ⌘I and ⌘U) style the selection,
    /// or the text typed next when nothing is selected. Off by default, as in UIKit.
    open var allowsEditingTextAttributes = false

    #if canImport(ObjectiveC)
    override open func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if UIResponder._stylingActions.contains(action) { return allowsEditingTextAttributes && isEditable }
        return super.canPerformAction(action, withSender: sender)
    }
    #endif

    override open func toggleBoldface(_ sender: Any?) { toggleTrait(.traitBold) }
    override open func toggleItalics(_ sender: Any?) { toggleTrait(.traitItalic) }

    override open func toggleUnderline(_ sender: Any?) {
        guard allowsEditingTextAttributes, isEditable else { return }
        let underlined = { (attributes: [NSAttributedString.Key: Any]) in ((attributes[.underlineStyle] as? Int) ?? 0) != 0 }
        restyle { attributes, adding in
            if adding { attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue } else { attributes[.underlineStyle] = nil }
        } adding: { !$0.allSatisfy(underlined) }
    }

    /// Toggles a font trait: added to all of the selection unless all of it has it already.
    private func toggleTrait(_ trait: UIFontDescriptor.SymbolicTraits) {
        guard allowsEditingTextAttributes, isEditable else { return }
        let font = { (attributes: [NSAttributedString.Key: Any]) in (attributes[.font] as? UIFont) ?? self.resolvedFont }
        restyle { attributes, adding in
            let current = font(attributes)
            var traits = current.fontDescriptor.symbolicTraits
            if adding { traits.insert(trait) } else { traits.remove(trait) }
            if let descriptor = current.fontDescriptor.withSymbolicTraits(traits) {
                attributes[.font] = UIFont(descriptor: descriptor, size: current.pointSize)
            }
        } adding: { !$0.allSatisfy { font($0).fontDescriptor.symbolicTraits.contains(trait) } }
    }

    /// Applies `change` to each run of the selection's attributes, or to the typing attributes
    /// when nothing is selected; `adding` decides from the attributes as they are whether the
    /// style goes on or comes off. The delegate hears a change to the text.
    private func restyle(_ change: (inout [NSAttributedString.Key: Any], Bool) -> Void,
                         adding: ([[NSAttributedString.Key: Any]]) -> Bool) {
        let length = (text ?? "").utf16.count
        let start = max(0, min(selectedRange.location, length))
        let range = NSRange(location: start, length: max(0, min(selectedRange.location + selectedRange.length, length) - start))
        guard range.length > 0 else {
            var attributes = typingAttributes
            change(&attributes, adding([attributes]))
            typingAttributes = attributes
            return
        }
        let edited = NSMutableAttributedString(attributedString: attributedText)
        var pieces: [(NSRange, [NSAttributedString.Key: Any])] = []
        edited.enumerateAttributes(in: range, options: []) { attributes, piece, _ in pieces.append((piece, attributes)) }
        let on = adding(pieces.map(\.1))
        for (piece, attributes) in pieces {
            var restyled = attributes
            if restyled[.font] == nil { restyled[.font] = resolvedFont }
            if restyled[.foregroundColor] == nil, let textColor { restyled[.foregroundColor] = textColor }
            change(&restyled, on)
            edited.setAttributes(restyled, range: piece)
        }
        let selection = selectedRange
        attributedText = edited
        selectedRange = selection
        textViewDelegate?.textViewDidChange(self)
        NotificationCenter.default.post(name: UITextView.textDidChangeNotification, object: self)
    }

    // MARK: Runs

    /// One run of the text with its font, colour and link.
    struct Run {
        var text: String
        var font: UIFont
        var color: UIColor?
        var link: URL?
        /// The run's `.underlineStyle` is set (any style draws one single line).
        var underlined = false
    }

    /// The text's runs: the attributed string's (its `.font`, `.foregroundColor` and `.link`),
    /// else one in the view's font, with detected links split into runs of their own in a
    /// non-editable view.
    var runs: [Run] {
        var result: [Run] = []
        if let attributed = storedAttributedText, attributed.length > 0 {
            let utf16 = Array(attributed.string.utf16)
            attributed.enumerateAttributes(in: NSRange(location: 0, length: attributed.length), options: []) { attributes, range, _ in
                let piece = String(decoding: utf16[range.location..<min(utf16.count, range.location + range.length)], as: UTF16.self)
                let link = (attributes[.link] as? URL) ?? (attributes[.link] as? String).flatMap { URL(string: $0) }
                result.append(Run(text: piece, font: attributes[.font] as? UIFont ?? resolvedFont, color: attributes[.foregroundColor] as? UIColor, link: link,
                                  underlined: ((attributes[.underlineStyle] as? Int) ?? 0) != 0))
            }
        } else if let text, !text.isEmpty {
            result = [Run(text: text, font: resolvedFont, color: nil)]
        }
        guard !isEditable, dataDetectorTypes.contains(.link) else { return result }
        return result.flatMap { run -> [Run] in
            guard run.link == nil else { return [run] }
            var pieces: [Run] = []
            var plain = ""
            for word in Self.split(run.text) {
                if let url = Self.detectedURL(in: word) {
                    if !plain.isEmpty { pieces.append(Run(text: plain, font: run.font, color: run.color, underlined: run.underlined)); plain = "" }
                    pieces.append(Run(text: word, font: run.font, color: run.color, link: url, underlined: run.underlined))
                } else {
                    plain += word
                }
            }
            if !plain.isEmpty { pieces.append(Run(text: plain, font: run.font, color: run.color, underlined: run.underlined)) }
            return pieces
        }
    }

    /// The text cut into words and the whitespace between them, with a URL's trailing
    /// punctuation split off.
    private static func split(_ text: String) -> [String] {
        var pieces: [String] = []
        var current = ""
        var inSpace = false
        for character in text {
            let space = character.isWhitespace || character.isNewline
            if !current.isEmpty, space != inSpace {
                pieces.append(contentsOf: splitTrailingPunctuation(current))
                current = ""
            }
            current.append(character)
            inSpace = space
        }
        if !current.isEmpty { pieces.append(contentsOf: splitTrailingPunctuation(current)) }
        return pieces
    }

    private static func splitTrailingPunctuation(_ word: String) -> [String] {
        guard detectedURL(in: word) == nil, let last = word.last, ".,;:!?)".contains(last), word.count > 1 else { return [word] }
        let head = String(word.dropLast())
        guard detectedURL(in: head) != nil else { return [word] }
        return [head, String(last)]
    }

    /// A URL when the word is one (`http://`, `https://` or `www.`, which gets `https://`).
    static func detectedURL(in word: String) -> URL? {
        let lower = word.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") { return word.count > 8 ? URL(string: word) : nil }
        if lower.hasPrefix("www."), word.count > 4 { return URL(string: "https://" + word) }
        return nil
    }

    /// The font whose lines are tallest among the runs: the pitch every line uses.
    var layoutFont: UIFont {
        guard storedAttributedText != nil else { return resolvedFont }
        return runs.map(\.font).max { $0.lineHeight < $1.lineHeight } ?? resolvedFont
    }

    /// Return in a multi-line input is a newline the host inserts itself.
    func hostDidSubmit() {}

    // MARK: Geometry

    var resolvedFont: UIFont { font ?? UIFont(name: "Helvetica", size: 12) ?? .systemFont(ofSize: 12) }
    private var padding: CGFloat { textContainer.lineFragmentPadding }

    /// The width lines wrap to in a view `width` wide: the insets and the padding taken off.
    func containerWidth(for width: CGFloat) -> CGFloat {
        max(0, width - textContainerInset.left - textContainerInset.right - 2 * padding)
    }

    /// The pitch between lines: the font's line height on the pixel grid (TextKit's line
    /// fragments are pixel-aligned: 20.5 for 17 pt, 15.5 for 13 pt).
    var linePitch: CGFloat { (layoutFont.lineHeight + layoutFont.leading).roundedUp(to: UIScreen.main.scale) }

    /// The lines of text at `width` (the container width: inside the insets and the padding).
    private func layout(width: CGFloat) -> TextLayout? {
        let styled = runs.map { StyledRun($0.text, font: $0.font.resolved) }
        guard !styled.isEmpty, styled.contains(where: { !$0.string.isEmpty }) else { return nil }
        if !textContainer.exclusionPaths.isEmpty { return excludedLayout(styled, width: width) }
        let limit = textContainer.maximumNumberOfLines > 0 ? textContainer.maximumNumberOfLines : nil
        return UIKitScene.shared.textEngine.layout(styled, options: Self.layoutOptions(lineLimit: limit), width: width > 0 ? width : nil)
    }

    /// A text view's lines wrap greedily: a two-line paragraph keeps its last word where it
    /// falls (uikit/textview/looks fits "…red end, a" on the first line), unlike SwiftUI's text.
    static func layoutOptions(lineLimit: Int?) -> TextLayoutOptions {
        var options = TextLayoutOptions(lineLimit: lineLimit)
        options.balancesTwoLines = false
        return options
    }

    /// Lines flowing around the exclusion paths: paragraph by paragraph, each line laid out in
    /// the band's free span (exclusionFreeSpan, as the layout manager answers) and shifted to
    /// where it starts; a blank line keeps its band. Fragment positions stay relative to the
    /// usual text origin (the padding in from the inset).
    private func excludedLayout(_ styled: [StyledRun], width: CGFloat) -> TextLayout {
        let engine = UIKitScene.shared.textEngine
        let pitch = linePitch
        let padding = self.padding
        let containerWidth = width + 2 * padding
        let exclusions = textContainer.exclusionPaths.map(\.bounds)
        var lines: [TextLayout.Line] = []
        var rows = 0
        // Bands from the top: a line's place. A band whose free part is too narrow for text
        // (a path across the line) is skipped, so it counts here but not in `rows`.
        var bands = 0
        var widest: CGFloat = 0
        let limit = textContainer.maximumNumberOfLines > 0 ? textContainer.maximumNumberOfLines : Int.max
        paragraphs: for paragraph in Self.paragraphs(styled) {
            guard rows < limit else { break }
            guard paragraph.contains(where: { !$0.string.isEmpty }) else {
                // A blank line takes a band too, the first one with room, as TextKit's does.
                let free = firstFreeBand(from: CGFloat(bands) * pitch, pitch: pitch, containerWidth: containerWidth, exclusions: exclusions)
                bands = Int((free.y / pitch).rounded()) + 1
                rows += 1
                continue
            }
            var remaining = paragraph
            repeat {
                guard rows < limit else { break paragraphs }
                let free = firstFreeBand(from: CGFloat(bands) * pitch, pitch: pitch, containerWidth: containerWidth, exclusions: exclusions)
                bands = Int((free.y / pitch).rounded())
                let (left, right) = (free.left, free.right)
                let available = max(1, right - left - 2 * padding)
                let layout = engine.layout(remaining, options: Self.layoutOptions(lineLimit: nil), width: available)
                guard var line = layout.lines.first else { break }
                line.fragments = line.fragments.map { fragment in
                    var shifted = fragment
                    shifted.x += left
                    return shifted
                }
                line.baseline = CGFloat(bands) * pitch + layoutFont.ascender
                widest = max(widest, left + line.width)
                lines.append(line)
                rows += 1
                bands += 1
                let joined = remaining.map(\.string).joined()
                let consumed = joined.distance(from: joined.startIndex, to: min(line.range.upperBound, joined.endIndex))
                guard consumed > 0 else { break }
                remaining = Self.dropping(consumed, from: remaining)
                remaining = Self.droppingLeadingSpace(from: remaining)
            } while remaining.contains(where: { !$0.string.isEmpty })
        }
        let height = pitch * CGFloat(bands)
        return TextLayout(size: CGSize(width: widest, height: height), firstBaseline: lines.first?.baseline ?? layoutFont.ascender,
                          lastBaseline: lines.last?.baseline ?? 0, lines: lines)
    }

    /// The runs cut at newlines into paragraphs (the newlines dropped; a blank line is an empty
    /// paragraph, a final newline adds none).
    private static func paragraphs(_ styled: [StyledRun]) -> [[StyledRun]] {
        var result: [[StyledRun]] = [[]]
        for run in styled {
            let parts = run.string.split(separator: "\n", omittingEmptySubsequences: false)
            for (index, part) in parts.enumerated() {
                if index > 0 { result.append([]) }
                if !part.isEmpty { result[result.count - 1].append(StyledRun(String(part), font: run.font)) }
            }
        }
        if result.count > 1, result.last?.isEmpty == true { result.removeLast() }
        return result
    }

    /// The runs with their first `count` characters removed.
    private static func dropping(_ count: Int, from styled: [StyledRun]) -> [StyledRun] {
        var left = count
        var result: [StyledRun] = []
        for run in styled {
            if left >= run.string.count { left -= run.string.count; continue }
            var rest = run
            rest.string = String(run.string.dropFirst(left))
            left = 0
            result.append(rest)
        }
        return result
    }

    private static func droppingLeadingSpace(from styled: [StyledRun]) -> [StyledRun] {
        var result = styled
        while let first = result.first {
            let trimmed = String(first.string.drop(while: { $0 == " " }))
            if trimmed.isEmpty { result.removeFirst(); continue }
            if trimmed.count != first.string.count { result[0].string = trimmed }
            break
        }
        return result
    }

    /// How many lines the view shows: a text view that does not scroll lays out only the lines
    /// its container holds, without an ellipsis (uikit/textview/basic `fitted`: two of three
    /// lines in 41 pt); a scrolling one shows them all.
    private var visibleLineLimit: Int? {
        guard !isScrollEnabled else { return nil }
        let available = bounds.height - textContainerInset.top - textContainerInset.bottom
        return max(1, Int((available / linePitch).rounded(.down)))
    }

    /// The lines the text makes at `width` (the recorded engine answers a wrapped request as one
    /// line of the recorded height, so a single line's count comes from that height).
    private func lineCount(of layout: TextLayout?) -> Int {
        guard let layout else { return 1 }
        let pitch = layoutFont.lineHeight + layoutFont.leading
        return layout.lines.count > 1 ? layout.lines.count : max(1, Int((layout.size.height / pitch).rounded()))
    }

    /// The text's height in a view `width` wide: the label height for the lines plus the insets.
    open func contentHeight(for width: CGFloat) -> CGFloat {
        let lines = lineCount(of: layout(width: containerWidth(for: width)))
        return layoutFont.labelHeight(lines: lines, scale: UIScreen.main.scale) + textContainerInset.top + textContainerInset.bottom
    }

    /// The used width plus the insets and the line fragment padding on both sides, by the height
    /// for the lines at the proposed width (uikit/textview/basic `fitted`: 100.5 × 57 for "Two
    /// lines of / text"; iOS 26 left the padding out, 90.5).
    override open func sizeThatFits(_ size: CGSize) -> CGSize {
        let scale = UIScreen.main.scale
        let proposed = size.width > 0 && size.width < CGFloat.greatestFiniteMagnitude ? size.width : bounds.width
        let layout = layout(width: containerWidth(for: proposed))
        let used = (layout?.size.width ?? 0).roundedUp(to: scale)
        let height = layoutFont.labelHeight(lines: lineCount(of: layout), scale: scale)
        return CGSize(width: used + 2 * padding + textContainerInset.left + textContainerInset.right,
                      height: height + textContainerInset.top + textContainerInset.bottom)
    }

    /// A scrolling text view has no intrinsic size; one that does not scroll is its content.
    override open var intrinsicContentSize: CGSize {
        guard !isScrollEnabled else { return CGSize(width: UIView.noIntrinsicMetric, height: UIView.noIntrinsicMetric) }
        return CGSize(width: UIView.noIntrinsicMetric, height: contentHeight(for: bounds.width))
    }

    override open func layoutSubviews() {
        super.layoutSubviews()
        let height = max(bounds.height, contentHeight(for: bounds.width))
        let size = CGSize(width: bounds.width, height: height)
        if contentSize != size { contentSize = size }
    }

    /// The rectangle the lines occupy at the top of the content: inside the insets and the padding.
    var textRect: CGRect {
        let width = containerWidth(for: bounds.width)
        let lines = lineCount(of: layout(width: width))
        return CGRect(x: textContainerInset.left + padding, y: textContainerInset.top, width: width,
                      height: layoutFont.labelHeight(lines: lines, scale: UIScreen.main.scale))
    }

    /// The first baseline: the top inset plus the ascender, rounded up to the pixel (24.5 for
    /// 17 pt under the 8 pt inset).
    var firstBaseline: CGFloat { (textContainerInset.top + layoutFont.ascender).roundedUp(to: UIScreen.main.scale) }

    override func textBaselines(in size: CGSize) -> (first: CGFloat, last: CGFloat) {
        let lines = lineCount(of: layout(width: containerWidth(for: size.width)))
        return (firstBaseline, firstBaseline + linePitch * CGFloat(lines - 1))
    }

    // MARK: Painting

    /// The horizontal inset a line's alignment gives it.
    private func alignmentInset(_ line: TextLayout.Line, in width: CGFloat) -> CGFloat {
        switch textAlignment {
        case .center: return (width - line.inkWidth) / 2
        case .right: return width - line.inkWidth
        default: return 0
        }
    }

    /// Which band a line is drawn in: its index, except around exclusion paths, where a blank
    /// line takes a band of its own (the line's baseline says which).
    private func band(_ index: Int, in layout: TextLayout) -> CGFloat {
        guard !textContainer.exclusionPaths.isEmpty, layout.lines.indices.contains(index) else { return CGFloat(index) }
        return ((layout.lines[index].baseline - layout.firstBaseline) / linePitch).rounded()
    }

    /// The lines drawn: a non-scrolling view shows only those its container holds.
    private func visibleLines(_ layout: TextLayout) -> [TextLayout.Line] {
        visibleLineLimit.map { Array(layout.lines.prefix($0)) } ?? layout.lines
    }

    /// The width of the first `count` characters of a line's runs (the selection's edges).
    private func width(ofFirst count: Int, in line: TextLayout.Line, runs: [Run]) -> CGFloat {
        guard count > 0 else { return 0 }
        var styled: [StyledRun] = []
        var left = count
        for fragment in line.fragments {
            guard left > 0 else { break }
            let piece = String(fragment.text.prefix(left))
            left -= piece.count
            let font = runs.indices.contains(fragment.run) ? runs[fragment.run].font : layoutFont
            styled.append(StyledRun(piece, font: font.resolved))
        }
        guard !styled.isEmpty else { return 0 }
        return UIKitScene.shared.textEngine.layout(styled, options: .default, width: nil).size.width
    }

    /// The highlight rectangles of the selection (view coordinates) with the lines they are on.
    func selectionRects() -> [CGRect] {
        guard selectedRange.length > 0, let layout = layout(width: textRect.width) else { return [] }
        let utf16 = Array((text ?? "").utf16)
        let selectionStart = String(decoding: utf16.prefix(selectedRange.location), as: UTF16.self).count
        let selectionEnd = String(decoding: utf16.prefix(selectedRange.location + selectedRange.length), as: UTF16.self).count
        // The highlight starts a point above the line's band (347 for the band at 348).
        return spans(from: selectionStart, to: selectionEnd, in: layout, runs: runs).map { span in
            CGRect(x: span.minX, y: textContainerInset.top + linePitch * band(span.line, in: layout) - 1, width: span.maxX - span.minX, height: linePitch + 1)
        }
    }

    /// Where the characters `from..<to` (character offsets) sit on each visible line they
    /// touch: the line's index and the horizontal extent in the view.
    private func spans(from start: Int, to end: Int, in layout: TextLayout, runs: [Run]) -> [(line: Int, minX: CGFloat, maxX: CGFloat)] {
        let rect = textRect
        var result: [(line: Int, minX: CGFloat, maxX: CGFloat)] = []
        var lineStart = 0   // characters before the line
        let characters = Array(text ?? "")
        for (index, line) in visibleLines(layout).enumerated() {
            let shown = line.fragments.reduce(0) { $0 + $1.text.count }
            let lineEnd = lineStart + shown
            // The characters between lines (a space or newline the line does not show).
            var next = lineEnd
            while next < characters.count, characters[next] == " " || characters[next] == "\n" { next += 1 }
            defer { lineStart = next }
            let from = max(start, lineStart)
            let to = min(end, lineEnd)
            guard from < to || (start <= lineStart && end > lineEnd) else { continue }
            let origin = rect.minX + alignmentInset(line, in: rect.width) + (line.fragments.first?.x ?? 0)
            let x0 = width(ofFirst: max(0, from - lineStart), in: line, runs: runs)
            let x1 = width(ofFirst: max(0, to - lineStart), in: line, runs: runs)
            result.append((index, origin + x0, origin + max(x0, x1)))
        }
        return result
    }

    /// The link under a point in the view, with its character range.
    func link(at point: CGPoint) -> (URL, NSRange)? {
        guard let layout = layout(width: textRect.width) else { return nil }
        let runs = runs
        let rect = textRect
        let pitch = linePitch
        var offset = 0
        var runStarts: [Int] = []
        for run in runs { runStarts.append(offset); offset += run.text.utf16.count }
        for (index, line) in visibleLines(layout).enumerated() {
            let top = textContainerInset.top + pitch * band(index, in: layout)
            guard point.y >= top, point.y < top + pitch else { continue }
            let inset = alignmentInset(line, in: rect.width)
            for fragment in line.fragments where runs.indices.contains(fragment.run) {
                let run = runs[fragment.run]
                guard let url = run.link else { continue }
                let x = rect.minX + inset + fragment.x
                if point.x >= x, point.x < x + fragment.width {
                    return (url, NSRange(location: runStarts[fragment.run], length: run.text.utf16.count))
                }
            }
        }
        return nil
    }

    override func drawContent(into list: inout DisplayList, context: PaintContext, style: UIUserInterfaceStyle) {
        let rect = textRect
        guard let layout = layout(width: rect.width), !layout.lines.isEmpty else { return }
        let runs = runs
        let pitch = linePitch
        let color = (textColor ?? .label).rgba(for: style)
        let linkColor = (linkTextAttributes[.foregroundColor] as? UIColor ?? Self.linkColor).rgba(for: style)
        let selection = isFirstResponder && !clearsOnInsertion ? selectionRects() : []
        for highlight in selection {
            list.append(.fillRect(context.absoluteRect(highlight), Self.selectionColor))
        }
        // The marked text: a 1 pt underline in the text colour under the composing run on each
        // line it covers, as UIKit underlines an input method's composition.
        if let marked = markedTextRange {
            for piece in selectionRects(for: marked) where piece.rect.width > 0 {
                let line = context.absoluteRect(piece.rect)
                list.append(.fillRect(CGRect(x: line.minX, y: line.maxY - 1.5, width: line.width, height: 1), color))
            }
        }
        for (index, line) in visibleLines(layout).enumerated() {
            let baseline = context.origin.y + firstBaseline + pitch * band(index, in: layout)
            let inset = alignmentInset(line, in: rect.width)
            for fragment in line.fragments where !fragment.text.isEmpty {
                let run = runs.indices.contains(fragment.run) ? runs[fragment.run] : Run(text: "", font: layoutFont, color: nil)
                let fragmentColor = run.link != nil ? linkColor : (run.color?.rgba(for: style) ?? color)
                list.append(.drawText(fragment.text, DisplayFont(run.font.resolved), origin: CGPoint(x: context.origin.x + rect.minX + inset + fragment.x, y: baseline), fragmentColor))
            }
        }
        // Underlined runs: a line a tenth of the point size below the baseline, 1 pt thick per
        // 17 pt, under the run's characters on each line (a fragment can hold several runs).
        var runStart = 0
        for run in runs {
            let count = run.text.count
            defer { runStart += count }
            guard run.underlined, count > 0 else { continue }
            let runColor = run.link != nil ? linkColor : (run.color?.rgba(for: style) ?? color)
            for span in spans(from: runStart, to: runStart + count, in: layout, runs: runs) {
                let baseline = context.origin.y + firstBaseline + pitch * band(span.line, in: layout)
                list.append(.fillRect(CGRect(x: context.origin.x + span.minX, y: baseline + (run.font.pointSize / 10).rounded(),
                                             width: span.maxX - span.minX, height: max(1, run.font.pointSize / 17)), runColor))
            }
        }
        // The selection's handles: 2 pt bars at its ends with 10 pt knobs, the start's above
        // and the end's below.
        if let first = selection.first, let last = selection.last {
            let handle = Self.selectionHandleColor
            let startBar = context.absoluteRect(CGRect(x: first.minX - 1, y: first.minY, width: 2, height: first.height))
            let endBar = context.absoluteRect(CGRect(x: last.maxX - 1, y: last.minY, width: 2, height: last.height))
            list.append(.fillRect(startBar, handle))
            list.append(.fillRect(endBar, handle))
            list.append(.fillPath(Path(ellipseIn: CGRect(x: startBar.midX - 5, y: startBar.minY - 10, width: 10, height: 10)), handle))
            list.append(.fillPath(Path(ellipseIn: CGRect(x: endBar.midX - 5, y: endBar.maxY, width: 10, height: 10)), handle))
        }
    }

    // MARK: TextKit

    /// The view's text or its look changed: a storage that has been handed out follows now.
    private func invalidateTextStorage() {
        textStorageIsStale = true
        if textStorageVended { syncTextStorage() }
    }

    /// Fills the storage from the view's text if the text changed since.
    private func syncTextStorage() {
        guard textStorageIsStale else { return }
        textStorageIsStale = false
        updatingTextStorage = true
        ownTextStorage.setAttributedString(attributedText)
        updatingTextStorage = false
    }

    /// The storage was edited (not by the view): the view shows its text and attributes.
    func storageDidEdit(_ storage: NSTextStorage) {
        guard storage === ownTextStorage, !updatingTextStorage else { return }
        let contents = storage.contents
        applyingTextStorageEdit = true
        settingAttributedText = true
        text = contents.string
        settingAttributedText = false
        storedAttributedText = contents
        textDidChange()
        applyingTextStorageEdit = false
    }

    /// What the layout manager lays out: the text as the view draws it.
    func textKitSource() -> LaidOutText.Source {
        let width = containerWidth(for: bounds.width)
        let limit = textContainer.maximumNumberOfLines > 0 ? textContainer.maximumNumberOfLines : nil
        return LaidOutText.Source(runs: runs.map { StyledRun($0.text, font: $0.font.resolved) }, wrapWidth: width > 0 ? width : nil,
                                  containerWidth: width > 0 ? width + 2 * padding : nil, lineLimit: limit, padding: padding,
                                  pitch: linePitch, baselineOffset: firstBaseline - textContainerInset.top, alignment: textAlignment,
                                  exclusions: textContainer.exclusionPaths.map(\.bounds))
    }

    // MARK: Text input (UITextInput: positions are UTF-16 offsets, as `selectedRange`'s)

    open var hasText: Bool { !(text ?? "").isEmpty }

    /// Types `text` over the selection.
    open func insertText(_ text: String) { replaceSelection(with: text) }

    /// Deletes the selection, else the character before the caret.
    open func deleteBackward() {
        guard selectedRange.length == 0 else { replaceSelection(with: ""); return }
        let utf16 = Array((text ?? "").utf16)
        let caret = max(0, min(selectedRange.location, utf16.count))
        guard caret > 0 else { return }
        let removed = String(decoding: utf16[..<caret], as: UTF16.self).last?.utf16.count ?? 1
        replaceCharacters(in: NSRange(location: caret - removed, length: removed), with: "")
    }

    open var beginningOfDocument: UITextPosition { UITextPosition(offset: 0) }
    open var endOfDocument: UITextPosition { UITextPosition(offset: (text ?? "").utf16.count) }

    // MARK: Marked text (the input method's composition)

    /// The input method's marked text (UTF-16 offsets): what the host's element is composing,
    /// as it reports it, or what `setMarkedText(_:selectedRange:)` set.
    private(set) var markedRange: NSRange?
    /// The attributes marked text is drawn with (kept; it is drawn underlined in the text colour).
    open var markedTextStyle: [NSAttributedString.Key: Any]?

    open var markedTextRange: UITextRange? {
        guard let marked = markedRange, marked.location + marked.length <= (text ?? "").utf16.count else { return nil }
        return UITextRange(start: UITextPosition(offset: marked.location), end: UITextPosition(offset: marked.location + marked.length))
    }

    /// Puts `markedText` in place of the marked text, or of the selection when none is marked,
    /// marks it and selects `selectedRange` within it, as an input method composing does; an
    /// empty or nil text leaves nothing marked.
    open func setMarkedText(_ markedText: String?, selectedRange range: NSRange) {
        let target = markedTextRange.map { characterRange($0) } ?? selectedRange
        let string = markedText ?? ""
        replaceCharacters(in: target, with: string)
        let length = string.utf16.count
        markedRange = length > 0 ? NSRange(location: target.location, length: length) : nil
        let lower = target.location + max(0, min(range.location, length))
        let upper = min(target.location + length, lower + max(0, range.length))
        selectedRange = NSRange(location: lower, length: upper - lower)
        setNeedsDisplay()
    }

    /// Keeps the marked text as it stands, no longer marked.
    open func unmarkText() {
        guard markedRange != nil else { return }
        markedRange = nil
        setNeedsDisplay()
    }

    /// The host's input method began, changed or ended its composition (UTF-16 offsets).
    func hostDidMark(_ range: Range<Int>?) {
        let length = (text ?? "").utf16.count
        let marked = range.flatMap { r -> NSRange? in
            let lower = max(0, min(r.lowerBound, length)), upper = max(lower, min(r.upperBound, length))
            return upper > lower ? NSRange(location: lower, length: upper - lower) : nil
        }
        guard marked != markedRange else { return }
        markedRange = marked
        setNeedsDisplay()
    }

    /// The selection as positions; setting it sets `selectedRange`.
    open var selectedTextRange: UITextRange? {
        get {
            UITextRange(start: UITextPosition(offset: selectedRange.location),
                        end: UITextPosition(offset: selectedRange.location + selectedRange.length))
        }
        set {
            guard let newValue else { return }
            let length = (text ?? "").utf16.count
            let start = max(0, min(min(newValue.start.offset, newValue.end.offset), length))
            let end = max(start, min(max(newValue.start.offset, newValue.end.offset), length))
            selectedRange = NSRange(location: start, length: end - start)
        }
    }

    private func characterRange(_ range: UITextRange) -> NSRange {
        let length = (text ?? "").utf16.count
        let start = max(0, min(min(range.start.offset, range.end.offset), length))
        let end = max(start, min(max(range.start.offset, range.end.offset), length))
        return NSRange(location: start, length: end - start)
    }

    open func text(in range: UITextRange) -> String? {
        let utf16 = Array((text ?? "").utf16)
        let characters = characterRange(range)
        return String(decoding: utf16[characters.location..<(characters.location + characters.length)], as: UTF16.self)
    }

    /// Replaces the range with `text`; the caret follows it and the delegate hears.
    open func replace(_ range: UITextRange, withText text: String) {
        replaceCharacters(in: characterRange(range), with: text)
    }

    /// The caret before a position: 2 points wide at the glyph's left edge, its line's height
    /// (view coordinates).
    open func caretRect(for position: UITextPosition) -> CGRect {
        let layout = layoutManager.laidOut()
        let offset = max(0, min(position.offset, layout.length))
        guard let index = layout.lineIndex(forGlyph: offset) else {
            let width = containerWidth(for: bounds.width)
            let inset: CGFloat = textAlignment == .center ? width / 2 : textAlignment == .right ? width : 0
            return CGRect(x: textContainerInset.left + padding + inset, y: textContainerInset.top, width: 2, height: linePitch)
        }
        let line = layout.lines[index]
        return CGRect(x: textContainerInset.left + layout.x(of: offset, inLine: index), y: textContainerInset.top + line.fragmentRect.minY,
                      width: 2, height: line.fragmentRect.height)
    }

    /// Scrolls so the start and end of `range` (UTF-16 offsets) are in view.
    open func scrollRangeToVisible(_ range: NSRange) {
        let length = (text ?? "").utf16.count
        let start = max(0, min(range.location, length)), end = max(start, min(range.location + range.length, length))
        let rect = caretRect(for: UITextPosition(offset: start)).union(caretRect(for: UITextPosition(offset: end)))
        scrollRectToVisible(rect, animated: false)
    }

    /// The rectangle the range takes on its first line (view coordinates).
    open func firstRect(for range: UITextRange) -> CGRect {
        let characters = characterRange(range)
        let layout = layoutManager.laidOut()
        guard characters.length > 0, let index = layout.lineIndices(touching: characters).first else { return caretRect(for: range.start) }
        let line = layout.lines[index].characters
        let end = min(characters.location + characters.length, line.location + line.length)
        var rect = layoutManager.boundingRect(forGlyphRange: NSRange(location: characters.location, length: end - characters.location), in: textContainer)
        rect.origin.x += textContainerInset.left
        rect.origin.y += textContainerInset.top
        return rect
    }

    /// The rectangles the range covers, one for each line it touches (view coordinates). Open,
    /// as UIKit's is, so a subclass can draw no selection at all.
    open func selectionRects(for range: UITextRange) -> [UITextSelectionRect] {
        let characters = characterRange(range)
        let layout = layoutManager.laidOut()
        guard characters.length > 0 else { return [] }
        let end = characters.location + characters.length
        let indices = layout.lineIndices(touching: characters)
        return indices.enumerated().map { position, index in
            let line = layout.lines[index].characters
            let start = max(characters.location, line.location)
            let stop = min(end, line.location + line.length)
            var rect = layoutManager.boundingRect(forGlyphRange: NSRange(location: start, length: max(0, stop - start)), in: textContainer)
            rect.origin.x += textContainerInset.left
            rect.origin.y += textContainerInset.top
            return _UITextSelectionRect(rect: rect, containsStart: position == 0, containsEnd: position == indices.count - 1)
        }
    }

    /// The insertion point nearest a point in the view: before the character under it, or after
    /// when the point is past its middle.
    open func closestPosition(to point: CGPoint) -> UITextPosition? {
        let inContainer = CGPoint(x: point.x - textContainerInset.left, y: point.y - textContainerInset.top)
        var fraction: CGFloat = 0
        let index = layoutManager.characterIndex(for: inContainer, in: textContainer, fractionOfDistanceBetweenInsertionPoints: &fraction)
        guard fraction > 0.5 else { return UITextPosition(offset: index) }
        let utf16 = Array((text ?? "").utf16)
        let next = String(decoding: utf16[min(index, utf16.count)...], as: UTF16.self).first?.utf16.count ?? 0
        return UITextPosition(offset: min(utf16.count, index + next))
    }

    // MARK: Semantics

    override func decorateSemantics(_ node: inout SemanticsNode) {
        node.role = .textField
        let font = resolvedFont
        var info = TextInputInfo(text: text ?? "", placeholder: "", isSecure: false, textRect: convert(textRect, to: nil),
                                 font: DisplayFont(font.resolved), isEnabled: isEditable)
        info.isMultiline = true
        info.lineHeight = linePitch
        info.firstBaseline = firstBaseline - textContainerInset.top
        // A custom input view shows in place of the keyboard: the browser shows none of its own.
        info.inputMode = shownInputView != nil ? "none" : keyboardType.inputMode
        info.autocomplete = textContentType?.rawValue
        info.autocapitalize = autocapitalizationType.token
        info.enterKeyHint = returnKeyType.enterKeyHint
        info.autocorrect = autocorrectionType != .no && !isSecureTextEntry
        node.textInput = info
    }
}

/// A view the host types into: the text field and the text view.
@preconcurrency @MainActor
protocol HostTextInput: UIView {
    func hostDidChange(_ newText: String)
    func hostDidSubmit()
}

extension UITextField: HostTextInput, UITextInput {}
