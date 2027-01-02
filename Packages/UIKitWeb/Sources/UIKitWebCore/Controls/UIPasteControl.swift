// UIPasteControl (iOS 16) and the paste configuration it works through (iOS 11):
// `UIPasteConfiguration`, `UIPasteConfigurationSupporting` and the responder's
// `pasteConfiguration`, `paste(itemProviders:)` and `canPaste(_:)`. The control draws as a filled
// button with the clipboard symbol and "Paste" (or one of them, by its display mode), is enabled
// while the general pasteboard holds an item of a type its target's configuration accepts (and
// the target can paste it), and on a tap hands the target the matching items as providers. Text
// fields and text views accept text and paste it where they edit. A page reads the system
// clipboard only inside a paste event, so the control pastes what this app copied: that part is
// a stub only (it warns once), as reading `UIPasteboard.general.string` is.
import WebFoundation   // NSCoder, NSItemProvider, _WebStub

/// The types of data a responder accepts from a paste.
open class UIPasteConfiguration: @unchecked Sendable {
    /// The uniform type identifiers of the data accepted.
    open var acceptableTypeIdentifiers: [String]

    public init() { acceptableTypeIdentifiers = [] }

    public convenience init(acceptableTypeIdentifiers: [String]) {
        self.init()
        self.acceptableTypeIdentifiers = acceptableTypeIdentifiers
    }

    /// Accepts more types.
    open func addAcceptableTypeIdentifiers(_ acceptableTypeIdentifiers: [String]) {
        for identifier in acceptableTypeIdentifiers where !self.acceptableTypeIdentifiers.contains(identifier) {
            self.acceptableTypeIdentifiers.append(identifier)
        }
    }

    /// Whether data of `type` is accepted: the same type, or one a broader accepted type covers
    /// (text, URLs, images, or any data for public.data, public.item and public.content).
    func accepts(_ type: String) -> Bool {
        acceptableTypeIdentifiers.contains { Self.type(type, conformsTo: $0) }
    }

    static let textTypes: Set<String> = ["public.utf8-plain-text", "public.plain-text", "public.text", "public.utf16-plain-text"]
    static let imageTypes: Set<String> = ["public.png", "public.jpeg", "public.image", "public.heic", "com.compuserve.gif", "public.tiff"]

    static func type(_ type: String, conformsTo accepted: String) -> Bool {
        if type == accepted || ["public.data", "public.item", "public.content"].contains(accepted) { return true }
        switch accepted {
        case "public.text", "public.plain-text": return textTypes.contains(type)
        case "public.image": return imageTypes.contains(type)
        case "public.url": return type == "public.url" || type == "public.file-url"
        default: return false
        }
    }

    /// Text, as text fields and text views accept it.
    static var text: UIPasteConfiguration { UIPasteConfiguration(acceptableTypeIdentifiers: ["public.text"]) }
}

/// An object that accepts pastes through a paste configuration (a `UIPasteControl`'s target).
@preconcurrency @MainActor
public protocol UIPasteConfigurationSupporting: AnyObject {
    var pasteConfiguration: UIPasteConfiguration? { get set }
    func paste(itemProviders: [NSItemProvider])
    func canPaste(_ itemProviders: [NSItemProvider]) -> Bool
}

extension UIPasteConfigurationSupporting {
    public func canPaste(_ itemProviders: [NSItemProvider]) -> Bool { true }
}

extension UIResponder: UIPasteConfigurationSupporting {}

/// A button that pastes into its target.
@preconcurrency @MainActor
open class UIPasteControl: UIControl {
    /// What the control shows.
    public enum DisplayMode: UInt, Sendable {
        case iconAndLabel = 0
        case iconOnly = 1
        case labelOnly = 2
    }

    /// The control's look, fixed when it is made.
    open class Configuration: @unchecked Sendable {
        open var displayMode: DisplayMode = .iconAndLabel
        open var cornerStyle: UIButton.Configuration.CornerStyle = .dynamic
        /// The radius when the corner style is fixed.
        open var cornerRadius: CGFloat = 0
        open var baseForegroundColor: UIColor?
        open var baseBackgroundColor: UIColor?
        public init() {}
    }

    /// The look the control was made with.
    public let configuration: Configuration
    /// The object the control pastes into; the control is enabled only while it can paste.
    open weak var target: (any UIPasteConfigurationSupporting)? {
        didSet { updatePasteability() }
    }

    private let button = UIButton(type: .system)
    private var observer: Any?

    public init(configuration: Configuration) {
        self.configuration = configuration
        super.init(frame: .zero)
        setUp()
    }

    public override init(frame: CGRect) {
        configuration = Configuration()
        super.init(frame: frame)
        setUp()
    }

    public required init?(coder: NSCoder) {
        configuration = Configuration()
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        var look = UIButton.Configuration.filled()
        if configuration.displayMode != .iconOnly { look.title = "Paste" }
        if configuration.displayMode != .labelOnly { look.image = UIImage(systemName: "doc.on.clipboard") }
        look.imagePadding = 6
        look.cornerStyle = configuration.cornerStyle
        if configuration.cornerStyle == .fixed { look.background.cornerRadius = configuration.cornerRadius }
        look.baseForegroundColor = configuration.baseForegroundColor
        look.baseBackgroundColor = configuration.baseBackgroundColor
        button.configuration = look
        // The control takes the touches; the button only draws.
        button.isUserInteractionEnabled = false
        addSubview(button)
        if frame.size == .zero { frame.size = button.intrinsicContentSize }
        addAction(UIAction { [weak self] _ in self?.pasteIntoTarget() }, for: .touchUpInside)
        observer = NotificationCenter.default.addObserver(forName: UIPasteboard.changedNotification, object: nil, queue: nil) { [weak self] _ in
            MainActor.assumeIsolated { self?.updatePasteability() }
        }
        updatePasteability()
    }

    open override var intrinsicContentSize: CGSize { button.intrinsicContentSize }

    open override func layoutSubviews() {
        super.layoutSubviews()
        button.frame = bounds
    }

    open override var isEnabled: Bool {
        didSet { button.isEnabled = isEnabled }
    }

    /// The general pasteboard's items the target accepts.
    private func acceptedProviders() -> [NSItemProvider] {
        guard let configuration = target?.pasteConfiguration else { return [] }
        let board = UIPasteboard.general
        let types = board.pasteboardTypes(forItemSet: nil)
        return zip(types, board.itemProviders).filter { item in item.0.contains(where: configuration.accepts) }.map(\.1)
    }

    /// Enabled while the target accepts one of the pasteboard's items and can paste it.
    func updatePasteability() {
        let providers = acceptedProviders()
        isEnabled = target.map { !providers.isEmpty && $0.canPaste(providers) } ?? false
    }

    private func pasteIntoTarget() {
        guard isEnabled, let target else { return }
        // Stub only (SwiftUI Web): a page reads the system clipboard only inside a paste event
        _WebStub.pageOnly("UIPasteControl", "it pastes what this app copied, not the system clipboard")
        target.paste(itemProviders: acceptedProviders())
    }
}

extension NSItemProvider {
    /// The text an item carries, when its provider holds it at once (WebFoundation's does; on a
    /// Mac host nil, and the caller falls back to the pasteboard's text).
    var pastedText: String? {
        #if canImport(Darwin)
        return nil
        #else
        return _text
        #endif
    }
}
