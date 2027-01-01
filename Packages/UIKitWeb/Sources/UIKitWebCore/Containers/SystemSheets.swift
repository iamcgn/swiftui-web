// The system sheets (uk-system-sheets, Docs/elements/UIKit/Presentation.md): the share sheet,
// the document picker and the image picker are the host's — the browser's Web Share, file
// input (an `image/*` input offers the photo library on a phone) and downloads; AppKit's
// sharing picker, open panel and save panel — reached through the scene's handlers
// (`UIKitScene.shareHandler`, `fileOpenHandler`, `fileSaveHandler`). Presenting one of these
// controllers shows nothing of its own: it asks the host and completes when the host answers
// (or at once, dismissed, where the host has nothing to offer).
//
// Stubs only in a page (a desktop app could do them later): the share sheet is the host's, so an
// app's own activities and excluded types go unused and the completion never learns which
// activity was chosen; the document picker can't open at a folder or pick one; and the image
// picker opens the host's file chooser, not the photo library's albums. Each warns once in the
// console (`_WebStub.pageOnly`).
#if !os(WASI)
import Foundation
#endif
import WebFoundation

/// The activity types the share sheet names (the host decides what it offers).
public struct UIActivityType: Hashable, RawRepresentable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public static let postToFacebook = UIActivityType("com.apple.UIKit.activity.PostToFacebook")
    public static let postToTwitter = UIActivityType("com.apple.UIKit.activity.PostToTwitter")
    public static let message = UIActivityType("com.apple.UIKit.activity.Message")
    public static let mail = UIActivityType("com.apple.UIKit.activity.Mail")
    public static let print = UIActivityType("com.apple.UIKit.activity.Print")
    public static let copyToPasteboard = UIActivityType("com.apple.UIKit.activity.CopyToPasteboard")
    public static let saveToCameraRoll = UIActivityType("com.apple.UIKit.activity.SaveToCameraRoll")
    public static let airDrop = UIActivityType("com.apple.UIKit.activity.AirDrop")
    public static let markupAsPDF = UIActivityType("com.apple.UIKit.activity.MarkupAsPDF")
}

/// An activity an app adds to the share sheet (accepted; hosts show their own sheets, so an
/// app's activities are not offered).
@preconcurrency @MainActor
open class UIActivity {
    public typealias ActivityType = UIActivityType
    /// Where the share sheet lists an activity: with the actions, or with the apps it shares to.
    public enum Category: Int, Sendable {
        case action = 0
        case share = 1
    }
    /// The activity's category (actions, unless the subclass says otherwise).
    open class var activityCategory: Category { .action }
    public init() {}
    open var activityType: UIActivityType? { nil }
    open var activityTitle: String? { nil }
    open var activityImage: UIImage? { nil }
    open func canPerform(withActivityItems activityItems: [Any]) -> Bool { false }
    open func prepare(withActivityItems activityItems: [Any]) {}
    open func perform() { activityDidFinish(true) }
    open func activityDidFinish(_ completed: Bool) {}
}

/// A view controller that offers the system share sheet for the items.
@preconcurrency @MainActor
open class UIActivityViewController: UIViewController {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    public required init?(coder: NSCoder) { return nil }

    public typealias CompletionWithItemsHandler = (UIActivityType?, Bool, [Any]?, Error?) -> Void
    public let activityItems: [Any]
    public let applicationActivities: [UIActivity]?
    open var excludedActivityTypes: [UIActivityType]?
    open var completionWithItemsHandler: CompletionWithItemsHandler?
    /// The request the host was given, for tests and hosts that look.
    public private(set) var lastRequest: HostShareRequest?

    public init(activityItems: [Any], applicationActivities: [UIActivity]?) {
        self.activityItems = activityItems
        self.applicationActivities = applicationActivities
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .formSheet
    }

    /// The items as the host takes them: URLs and strings as links and texts, images as PNG
    /// files, data as files named after their position, anything else by its description.
    public var shareRequest: HostShareRequest {
        var items: [String] = []
        var files: [HostFile] = []
        for (index, item) in activityItems.enumerated() {
            switch item {
            case let url as URL: items.append(url.absoluteString)
            case let text as String: items.append(text)
            case let image as UIImage:
                if let png = image.pngData() { files.append(HostFile(data: png, name: "Image \(index + 1).png", mimeType: "image/png")) }
            case let data as Data: files.append(HostFile(data: data, name: "Item \(index + 1)", mimeType: "application/octet-stream"))
            case let source as any UIActivityItemSource:
                if let value = source.activityViewController(self, itemForActivityType: nil) {
                    switch value {
                    case let url as URL: items.append(url.absoluteString)
                    case let text as String: items.append(text)
                    default: items.append(String(describing: value))
                    }
                }
            default: items.append(String(describing: item))
            }
        }
        let subject = activityItems.lazy.compactMap { ($0 as? any UIActivityItemSource)?.activityViewController(self, subjectForActivityType: nil) }.first { !$0.isEmpty }
        return HostShareRequest(items: items, subject: subject, files: files)
    }

    /// Presenting asks the host to share; the controller dismisses itself once it has (the
    /// host's sheet is its own, so nothing of the controller's is on screen), completing with
    /// no activity type: hosts do not say which service the user chose.
    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        let request = shareRequest
        lastRequest = request
        let shared = UIKitScene.shared.shareHandler != nil
        if applicationActivities?.isEmpty == false {
            // Stub only (SwiftUI Web): the host's share sheet (Web Share) lists only its own activities, not the app's
            _WebStub.pageOnly("UIActivityViewController(activityItems:applicationActivities:)", "the app's own activities are not offered")
        }
        if excludedActivityTypes?.isEmpty == false {
            // Stub only (SwiftUI Web): the host's share sheet takes no list of activities to leave out
            _WebStub.pageOnly("UIActivityViewController.excludedActivityTypes", "the host's sheet still offers every activity it has")
        }
        UIKitScene.shared.shareHandler?(request)
        let completion = completionWithItemsHandler
        if completion != nil {
            // Stub only (SwiftUI Web): Web Share doesn't say which activity the person chose, or whether they finished
            _WebStub.pageOnly("UIActivityViewController.completionWithItemsHandler", "it gets a nil activity type, and completed only says the host was asked to share")
        }
        dismiss(animated: false) { completion?(nil, shared, nil, nil) }
    }
}

/// An object that provides the share sheet's items lazily, per activity.
@preconcurrency @MainActor
public protocol UIActivityItemSource: AnyObject {
    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any
    func activityViewController(_ activityViewController: UIActivityViewController, itemForActivityType activityType: UIActivityType?) -> Any?
    func activityViewController(_ activityViewController: UIActivityViewController, subjectForActivityType activityType: UIActivityType?) -> String
}

extension UIActivityItemSource {
    public func activityViewController(_ activityViewController: UIActivityViewController, subjectForActivityType activityType: UIActivityType?) -> String { "" }
}

// MARK: - Documents

/// The methods a document picker's delegate implements.
@preconcurrency @MainActor
public protocol UIDocumentPickerDelegate: AnyObject {
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL])
    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController)
}

extension UIDocumentPickerDelegate {
    public func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {}
}

/// A view controller that offers the host's file chooser for the types (opening), or its file
/// saver for a document (exporting). Picked files land in the app's temporary directory and
/// are handed to the delegate as URLs, as UIKit does with copies.
@preconcurrency @MainActor
open class UIDocumentPickerViewController: UIViewController {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    public required init?(coder: NSCoder) { return nil }

    public enum Mode: Sendable { case open, export }
    public let mode: Mode
    /// The extensions opened (empty: any file; "jpg", "png"… for images).
    public let extensions: [String]
    /// Whether the chooser is the photo library (every type an image).
    public let imagesOnly: Bool
    public let exportedFiles: [HostFile]
    open weak var delegate: (any UIDocumentPickerDelegate)?
    open var allowsMultipleSelection = false
    open var shouldShowFileExtensions = false
    open var directoryURL: URL?
    public private(set) var pickedURLs: [URL] = []
    /// Whether the types asked for folders, which the host's chooser can't pick.
    private let _wantsFolders: Bool

    /// Opens documents of the types (the host's chooser filters by their extensions, where
    /// the types are known here; `public.image` and the image types ask for images).
    public init(forOpeningContentTypes contentTypes: [UTType], asCopy: Bool = true) {
        mode = .open
        let known: [String: [String]] = ["public.png": ["png"], "public.jpeg": ["jpg", "jpeg"], "public.plain-text": ["txt"], "public.utf8-plain-text": ["txt"], "public.text": ["txt"],
                                         "com.adobe.pdf": ["pdf"], "public.json": ["json"], "public.comma-separated-values-text": ["csv"], "public.rtf": ["rtf"], "public.html": ["html", "htm"],
                                         "public.image": ["png", "jpg", "jpeg", "gif", "heic"]]
        extensions = contentTypes.flatMap { known[$0.identifier] ?? [] }
        imagesOnly = !contentTypes.isEmpty && contentTypes.allSatisfy { ["public.image", "public.png", "public.jpeg"].contains($0.identifier) }
        _wantsFolders = contentTypes.contains { ["public.folder", "public.directory"].contains($0.identifier) }
        exportedFiles = []
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .formSheet
    }

    /// Exports (saves) a document: the host's saver takes its bytes under its name.
    public init(forExporting urls: [URL], asCopy: Bool = true) {
        mode = .export
        extensions = []
        imagesOnly = false
        _wantsFolders = false
        exportedFiles = urls.compactMap { url in
            guard let data = try? Data(contentsOf: url) else { return nil }
            return HostFile(data: data, name: url.lastPathComponent, mimeType: Self.mimeType(for: url.pathExtension), url: url)
        }
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .formSheet
    }

    static func mimeType(for ext: String) -> String {
        switch ext.lowercased() {
        case "png": return "image/png"
        case "jpg", "jpeg": return "image/jpeg"
        case "gif": return "image/gif"
        case "txt": return "text/plain"
        case "json": return "application/json"
        case "pdf": return "application/pdf"
        case "csv": return "text/csv"
        case "html", "htm": return "text/html"
        default: return "application/octet-stream"
        }
    }

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        let scene = UIKitScene.shared
        if directoryURL != nil {
            // Stub only (SwiftUI Web): a page can't tell the host's file chooser which folder to open at
            _WebStub.pageOnly("UIDocumentPickerViewController.directoryURL", "the host's chooser opens where it chooses")
        }
        switch mode {
        case .open:
            if _wantsFolders {
                // Stub only (SwiftUI Web): the host's file chooser picks files, and a page can't pick a folder
                _WebStub.pageOnly("UIDocumentPickerViewController(forOpeningContentTypes:asCopy:)", "folders can't be picked, so the chooser offers files")
            }
            guard let open = scene.fileOpenHandler else {
                dismiss(animated: false) { [weak self] in if let self { self.delegate?.documentPickerWasCancelled(self) } }
                return
            }
            open(HostFileOpenRequest(extensions: extensions, allowsMultiple: allowsMultipleSelection, imagesOnly: imagesOnly)) { [weak self] files in
                guard let self else { return }
                let urls = files.compactMap { $0.url ?? Self.temporaryURL(for: $0) }
                self.pickedURLs = urls
                self.dismiss(animated: false) {
                    if urls.isEmpty { self.delegate?.documentPickerWasCancelled(self) } else { self.delegate?.documentPicker(self, didPickDocumentsAt: urls) }
                }
            }
        case .export:
            let saver = scene.fileSaveHandler
            for file in exportedFiles { saver?(file) }
            let urls = exportedFiles.compactMap(\.url)
            dismiss(animated: false) { [weak self] in
                guard let self else { return }
                if saver == nil { self.delegate?.documentPickerWasCancelled(self) } else { self.delegate?.documentPicker(self, didPickDocumentsAt: urls) }
            }
        }
    }

    /// A picked file stored where `Data(contentsOf:)` reads it (the host gave only bytes): a
    /// temporary file, or an in-memory `memory:` file on wasm, named after the original.
    static func temporaryURL(for file: HostFile) -> URL? {
        #if os(WASI)
        return _MemoryFiles.store(file.data, name: "UIKitWeb-" + file.name)
        #else
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("UIKitWeb-" + file.name)
        return (try? file.data.write(to: url)) != nil ? url : nil
        #endif
    }
}

// MARK: - Images

/// The methods an image picker's delegate implements.
@preconcurrency @MainActor
public protocol UIImagePickerControllerDelegate: AnyObject {
    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any])
    func imagePickerControllerDidCancel(_ picker: UIImagePickerController)
}

extension UIImagePickerControllerDelegate {
    public func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {}
}

/// A view controller that offers the host's image chooser (a phone's photo library through
/// the browser's `image/*` input; the open panel on the Mac). The camera is not a source the
/// hosts offer: `isSourceTypeAvailable(.camera)` is false.
@preconcurrency @MainActor
open class UIImagePickerController: UIViewController {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    public required init?(coder: NSCoder) { return nil }

    public enum SourceType: Int, Sendable { case photoLibrary = 0, camera, savedPhotosAlbum }
    public struct InfoKey: Hashable, RawRepresentable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let originalImage = InfoKey(rawValue: "UIImagePickerControllerOriginalImage")
        public static let editedImage = InfoKey(rawValue: "UIImagePickerControllerEditedImage")
        public static let imageURL = InfoKey(rawValue: "UIImagePickerControllerImageURL")
        public static let mediaType = InfoKey(rawValue: "UIImagePickerControllerMediaType")
    }
    open var sourceType: SourceType = .photoLibrary
    open var allowsEditing = false
    open var mediaTypes: [String] = ["public.image"]
    open weak var delegate: (any UIImagePickerControllerDelegate & UINavigationControllerDelegate)?
    public private(set) var pickedImage: UIImage?

    public override init(nibName: String? = nil, bundle: Bundle? = nil) {
        super.init(nibName: nibName, bundle: bundle)
        modalPresentationStyle = .fullScreen
    }

    public class func isSourceTypeAvailable(_ sourceType: SourceType) -> Bool {
        sourceType != .camera && UIKitScene.shared.fileOpenHandler != nil
    }

    /// The device's cameras. The hosts offer none, so neither is available (Umbrella's camera
    /// permission check asks for both before it asks for access).
    public enum CameraDevice: Int, Sendable { case rear = 0, front }
    public enum CameraCaptureMode: Int, Sendable { case photo = 0, video }
    public enum CameraFlashMode: Int, Sendable { case off = -1, auto = 0, on = 1 }
    open var cameraDevice: CameraDevice = .rear
    open var cameraCaptureMode: CameraCaptureMode = .photo
    open var cameraFlashMode: CameraFlashMode = .auto

    public class func isCameraDeviceAvailable(_ cameraDevice: CameraDevice) -> Bool { false }
    public class func isFlashAvailable(for cameraDevice: CameraDevice) -> Bool { false }
    /// The media types a source offers: images from the library, nothing from the camera.
    public class func availableMediaTypes(for sourceType: SourceType) -> [String]? {
        isSourceTypeAvailable(sourceType) ? ["public.image"] : nil
    }

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard let open = UIKitScene.shared.fileOpenHandler, sourceType != .camera else {
            dismiss(animated: false) { [weak self] in if let self { self.delegate?.imagePickerControllerDidCancel(self) } }
            return
        }
        // Stub only (SwiftUI Web): a page can't browse the person's photo library; it gets the host's file chooser
        _WebStub.pageOnly("UIImagePickerController.sourceType", "the host's file chooser opens in place of the photo library, with no albums to browse")
        open(HostFileOpenRequest(extensions: [], allowsMultiple: false, imagesOnly: true)) { [weak self] files in
            guard let self else { return }
            guard let file = files.first, let image = UIImage(data: file.data) else {
                self.dismiss(animated: false) { self.delegate?.imagePickerControllerDidCancel(self) }
                return
            }
            self.pickedImage = image
            var info: [InfoKey: Any] = [.originalImage: image, .mediaType: "public.image"]
            if self.allowsEditing { info[.editedImage] = image }
            if let url = file.url ?? UIDocumentPickerViewController.temporaryURL(for: file) { info[.imageURL] = url }
            self.dismiss(animated: false) { self.delegate?.imagePickerController(self, didFinishPickingMediaWithInfo: info) }
        }
    }
}

// MARK: - Colours

/// The methods a colour picker's delegate implements (each has a default here, as UIKit's are
/// optional).
@preconcurrency @MainActor
public protocol UIColorPickerViewControllerDelegate: AnyObject {
    /// The chooser picked a colour. `continuously` is false: the hosts' choosers do not say
    /// whether the user is still dragging, so every pick is one an app may commit.
    func colorPickerViewController(_ viewController: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool)
    /// The selected colour changed (UIKit's older callback, sent with the one above).
    func colorPickerViewControllerDidSelectColor(_ viewController: UIColorPickerViewController)
    /// The picker closed.
    func colorPickerViewControllerDidFinish(_ viewController: UIColorPickerViewController)
}

extension UIColorPickerViewControllerDelegate {
    public func colorPickerViewController(_ viewController: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {}
    public func colorPickerViewControllerDidSelectColor(_ viewController: UIColorPickerViewController) {}
    public func colorPickerViewControllerDidFinish(_ viewController: UIColorPickerViewController) {}
}

/// A view controller that offers the host's colour chooser (the browser's
/// `<input type="color">`, AppKit's colour panel; `UIKitScene.colorPanelHandler`). Presenting
/// it opens the chooser over a clear full-screen view; each colour the chooser picks becomes
/// `selectedColor` and goes to the delegate; the controller dismisses itself and finishes when
/// the chooser closes or the clear view is tapped. Where the host has no chooser it dismisses
/// at once and finishes with the colour it was given (Dime's colour sheet).
@preconcurrency @MainActor
open class UIColorPickerViewController: UIViewController {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    public required init?(coder: NSCoder) { return nil }

    open weak var delegate: (any UIColorPickerViewControllerDelegate)?
    /// The colour the chooser opens on and the last one it picked (white until set).
    open var selectedColor: UIColor = .white
    /// Whether the chooser may change the opacity. The hosts' choosers pick opaque colours, so a
    /// pick keeps the selected colour's alpha either way.
    open var supportsAlpha = true
    /// Whether the chooser offers an eyedropper (kept; the host's chooser decides).
    open var supportsEyedropper = true
    /// The identifier of the request the host is answering, while its chooser is open.
    public private(set) var hostRequestIdentifier: Int?
    private var finished = false

    public override init(nibName: String? = nil, bundle: Bundle? = nil) {
        super.init(nibName: nibName, bundle: bundle)
        modalPresentationStyle = .overFullScreen
    }

    /// A clear view over the window: the host's chooser is what shows, and a tap outside it closes the picker.
    open override func loadView() {
        view = _ColorPickerBackdrop(picker: self, frame: UIScreen.main.bounds)
    }

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard hostRequestIdentifier == nil, !finished else { return }
        let scene = UIKitScene.shared
        let identifier = UIKitScene.nextSemanticsIdentifier()
        let window = viewIfLoaded?.window?.bounds ?? UIScreen.main.bounds
        let anchor = CGRect(x: window.midX, y: window.midY, width: 0, height: 0)
        let request = ColorPanelRequest(identifier: identifier, color: selectedColor.rgba(for: traitCollection.userInterfaceStyle), supportsOpacity: supportsAlpha, anchor: anchor)
        hostRequestIdentifier = identifier
        scene.colorPickers[identifier] = self
        guard scene.colorPanelHandler?(request) == true else {
            hostDidClose()
            return
        }
    }

    /// The host's chooser picked: the colour (with the selected colour's alpha) goes to the delegate.
    func hostDidPick(_ color: RGBA) {
        guard !finished else { return }
        let alpha = selectedColor.rgba(for: traitCollection.userInterfaceStyle).alpha
        selectedColor = UIColor(red: CGFloat(color.red), green: CGFloat(color.green), blue: CGFloat(color.blue), alpha: CGFloat(alpha))
        delegate?.colorPickerViewController(self, didSelect: selectedColor, continuously: false)
        delegate?.colorPickerViewControllerDidSelectColor(self)
    }

    /// The host's chooser closed (or the backdrop was tapped): the picker dismisses and finishes, once.
    func hostDidClose() {
        guard !finished else { return }
        finished = true
        if let identifier = hostRequestIdentifier { UIKitScene.shared.colorPickers[identifier] = nil }
        let finish = { [weak self] in
            guard let self else { return }
            self.delegate?.colorPickerViewControllerDidFinish(self)
        }
        guard presentingViewController != nil else { finish(); return }
        dismiss(animated: false, completion: finish)
    }
}

/// The picker's clear view: a tap on it closes the picker, as a tap outside UIKit's sheet does.
final class _ColorPickerBackdrop: UIView {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    required init?(coder: NSCoder) { return nil }

    private weak var picker: UIColorPickerViewController?

    init(picker: UIColorPickerViewController, frame: CGRect) {
        self.picker = picker
        super.init(frame: frame)
        isAccessibilityElement = true
        accessibilityLabel = "Dismiss"
        accessibilityTraits = .button
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        picker?.hostDidClose()
    }

    override func accessibilityActivate() -> Bool {
        picker?.hostDidClose()
        return true
    }
}
