// The rest of SafariServices for the web: the Safari view controller's share extension button,
// prewarming and website data store; the reading list; content blocker and Safari extension
// managers; the Safari settings links; adding a web app to the Home Screen; and the error
// names. A page has no Safari extensions, content blockers, reading list or Home Screen to
// reach, so the managers report no extension, the reading list is unavailable and the
// settings links fail as for a missing extension. The reading list, content blockers and Safari
// extension state are stubs only in a browser and the desktop app, which can't reach Safari's:
// each warns once in the console (`_WebStub`) and answers as above.
#if os(WASI)
import WebFoundation   // and _WebStub
import SwiftUI

// MARK: - Errors

public let SFErrorDomain = "SFErrorDomain"

/// An error SafariServices reports, such as an extension that isn't installed.
public struct SFError: CustomNSError, Hashable, Sendable {
    public enum Code: Int, Sendable {
        case noExtensionFound = 1
        case noAttachmentFound = 2
        case loadingInterrupted = 3
        case internalError = 100
        case maximumAttemptsExceeded = 101
        case missingEntitlement = 102
    }

    public let code: Code
    public init(_ code: Code) { self.code = code }

    public static var errorDomain: String { SFErrorDomain }
    public var errorCode: Int { code.rawValue }

    public static var noExtensionFound: Code { .noExtensionFound }
    public static var noAttachmentFound: Code { .noAttachmentFound }
    public static var loadingInterrupted: Code { .loadingInterrupted }
    public static var internalError: Code { .internalError }
    public static var maximumAttemptsExceeded: Code { .maximumAttemptsExceeded }
    public static var missingEntitlement: Code { .missingEntitlement }
}

/// The keys of a message between an app and its Safari web extension.
public let SFExtensionMessageKey = "message"
public let SFExtensionProfileKey = "profile"

// MARK: - The Safari view controller's extras

extension SFSafariViewController {
    /// A share extension's button in the controller's toolbar.
    public struct ActivityButton: @unchecked Sendable {
        public let templateImage: UIImage
        public let extensionIdentifier: String

        public init(templateImage: UIImage, extensionIdentifier: String) {
            self.templateImage = templateImage
            self.extensionIdentifier = extensionIdentifier
        }
    }

    /// Keeps prewarmed connections open until invalidated.
    public final class PrewarmingToken: @unchecked Sendable {
        public private(set) var isValid = true
        init() {}
        /// Lets the connections close.
        public func invalidate() { isValid = false }
    }

    /// The website data the controllers share. The browser keeps a framed site's data itself,
    /// so clearing it removes nothing a page can reach.
    public final class DataStore: @unchecked Sendable {
        public static let `default` = DataStore()
        init() {}

        public func clearWebsiteData(completionHandler: (@Sendable () -> Void)?) {
            completionHandler?()
        }

        public func clearWebsiteData() async {}
    }

    /// Opens connections to pages the app may show soon. The browser opens its own when the
    /// page loads, so the token holds nothing.
    nonisolated public class func prewarmConnections(to URLs: [URL]) -> PrewarmingToken {
        PrewarmingToken()
    }
}

// MARK: - Reading list

public let SSReadingListErrorDomain = "SSReadingListErrorDomain"

/// Why an item couldn't be added to the reading list.
public struct SSReadingListError: CustomNSError, Hashable, Sendable {
    public enum Code: Int, Sendable {
        case urlSchemeNotAllowed = 1
    }

    public let code: Code
    public init(_ code: Code) { self.code = code }

    public static var errorDomain: String { SSReadingListErrorDomain }
    public var errorCode: Int { code.rawValue }

    public static var urlSchemeNotAllowed: Code { .urlSchemeNotAllowed }
}

/// Safari's reading list. A page can't reach the browser's, so there is none: `default()` is nil.
public final class SSReadingList: @unchecked Sendable {
    init() {}

    /// The reading list, or nil where there is none (always on the web).
    public class func `default`() -> SSReadingList? {
        // Stub only (SwiftUI Web): Safari's reading list lives in Safari, which a page and the desktop app can't reach.
        _WebStub.used("SSReadingList.default()", "it is nil, as on a device with no reading list")
        return nil
    }

    /// Whether the list takes links of this kind: web links.
    public class func supportsURL(_ URL: URL) -> Bool {
        URL.scheme == "http" || URL.scheme == "https"
    }

    /// Adds a link. Only web links are taken.
    public func addItem(with URL: URL, title: String?, previewText: String?) throws {
        guard Self.supportsURL(URL) else { throw SSReadingListError(.urlSchemeNotAllowed) }
    }
}

// MARK: - Content blockers and Safari extensions

/// Whether a content blocker is turned on.
public final class SFContentBlockerState: @unchecked Sendable {
    public let isEnabled: Bool
    init(isEnabled: Bool) { self.isEnabled = isEnabled }
}

/// Reloads and reports an app's content blockers. A page has none, so each call reports that no
/// extension was found.
open class SFContentBlockerManager {
    public class func reloadContentBlocker(withIdentifier identifier: String,
                                           completionHandler: (@Sendable ((any Error)?) -> Void)? = nil) {
        // Stub only (SwiftUI Web): content blockers are Safari app extensions, which a page and the desktop app can't install or reach.
        _WebStub.used("SFContentBlockerManager.reloadContentBlocker(withIdentifier:completionHandler:)", "it fails with SFError.noExtensionFound")
        completionHandler?(SFError(.noExtensionFound))
    }

    public class func reloadContentBlocker(withIdentifier identifier: String) async throws {
        // Stub only (SwiftUI Web): content blockers are Safari app extensions, which a page and the desktop app can't install or reach.
        _WebStub.used("SFContentBlockerManager.reloadContentBlocker(withIdentifier:completionHandler:)", "it fails with SFError.noExtensionFound")
        throw SFError(.noExtensionFound)
    }

    public class func getStateOfContentBlocker(withIdentifier identifier: String,
                                               completionHandler: @escaping @Sendable (SFContentBlockerState?, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): content blockers are Safari app extensions, which a page and the desktop app can't install or reach.
        _WebStub.used("SFContentBlockerManager.getStateOfContentBlocker(withIdentifier:completionHandler:)", "it fails with SFError.noExtensionFound")
        completionHandler(nil, SFError(.noExtensionFound))
    }

    public class func stateOfContentBlocker(withIdentifier identifier: String) async throws -> SFContentBlockerState {
        // Stub only (SwiftUI Web): content blockers are Safari app extensions, which a page and the desktop app can't install or reach.
        _WebStub.used("SFContentBlockerManager.getStateOfContentBlocker(withIdentifier:completionHandler:)", "it fails with SFError.noExtensionFound")
        throw SFError(.noExtensionFound)
    }
}

/// Whether a Safari extension is turned on.
public final class SFSafariExtensionState: @unchecked Sendable {
    public let isEnabled: Bool
    init(isEnabled: Bool) { self.isEnabled = isEnabled }
}

/// Reports an app's Safari extensions. A page has none.
open class SFSafariExtensionManager {
    public class func getStateOfExtension(withIdentifier identifier: String,
                                          completionHandler: @escaping @Sendable (SFSafariExtensionState?, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): Safari extensions are installed in Safari, which a page and the desktop app can't reach.
        _WebStub.used("SFSafariExtensionManager.getStateOfExtension(withIdentifier:completionHandler:)", "it fails with SFError.noExtensionFound")
        completionHandler(nil, SFError(.noExtensionFound))
    }

    public class func stateOfExtension(withIdentifier identifier: String) async throws -> SFSafariExtensionState {
        // Stub only (SwiftUI Web): Safari extensions are installed in Safari, which a page and the desktop app can't reach.
        _WebStub.used("SFSafariExtensionManager.getStateOfExtension(withIdentifier:completionHandler:)", "it fails with SFError.noExtensionFound")
        throw SFError(.noExtensionFound)
    }
}

/// Opens Safari's settings for the app's extensions or for exporting browsing data. A page
/// can't open the browser's settings, so each call fails.
open class SFSafariSettings {
    public class func openExtensionsSettings(forIdentifiers identifiers: [String],
                                             completionHandler: (@Sendable ((any Error)?) -> Void)? = nil) {
        completionHandler?(SFError(.noExtensionFound))
    }

    public class func openExtensionsSettings(forIdentifiers identifiers: [String]) async throws {
        throw SFError(.noExtensionFound)
    }

    public class func openExportBrowsingDataSettings(completionHandler: (@Sendable ((any Error)?) -> Void)? = nil) {
        completionHandler?(SFError(.internalError))
    }

    public class func openExportBrowsingDataSettings() async throws {
        throw SFError(.internalError)
    }
}

// MARK: - Adding a web app to the Home Screen

/// What a browser app offers when the person adds a page to the Home Screen: the page's web app
/// manifest and the cookies it keeps.
public final class SFAddToHomeScreenInfo: @unchecked Sendable {
    /// The page's web app manifest, as JSON.
    public let manifest: Data
    public var websiteCookies: [HTTPCookie] = []

    public init(manifest: Data) { self.manifest = manifest }
}

/// A share sheet item a browser app gives for adding its page to the Home Screen. The web
/// shows no Home Screen option, so the item is kept and not offered.
public protocol SFAddToHomeScreenActivityItem: AnyObject {
    var url: URL { get }
    var title: String { get }
    var iconItemProvider: NSItemProvider? { get }
    func getHomeScreenWebAppInfo(completionHandler: @escaping (SFAddToHomeScreenInfo?) -> Void)
    func homeScreenWebAppInfo() async -> SFAddToHomeScreenInfo?
}

extension SFAddToHomeScreenActivityItem {
    public var iconItemProvider: NSItemProvider? { nil }
    public func getHomeScreenWebAppInfo(completionHandler: @escaping (SFAddToHomeScreenInfo?) -> Void) { completionHandler(nil) }
    public func homeScreenWebAppInfo() async -> SFAddToHomeScreenInfo? { nil }
}
#endif
