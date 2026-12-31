// Sentry's options (sentry-cocoa 8's `Options`): where events go and what happens to them on
// the way. Settings for what a page can't watch (crash signals, app hangs, swizzled UIKit
// tracing, MetricKit, profiling) keep their values for the app to read and change nothing here.
@_exported import WebFoundation

/// How the SDK is set up.
open class Options: NSObject, @unchecked Sendable {
    /// The project's DSN: where events go. With none, nothing is sent.
    open var dsn: String?
    open var debug = false
    open var diagnosticLevel: SentryLevel = .debug
    open var releaseName: String?
    open var dist: String?
    open var environment = "production"
    open var enabled = true
    open var shutdownTimeInterval: TimeInterval = 2
    open var enableCrashHandler = true
    open var enableSigtermReporting = false
    open var maxBreadcrumbs: UInt = 100
    open var enableNetworkBreadcrumbs = true
    open var maxCacheItems: UInt = 30
    open var beforeSend: ((Event) -> Event?)?
    open var beforeBreadcrumb: ((Breadcrumb) -> Breadcrumb?)?
    open var onCrashedLastRun: ((Event) -> Void)?
    /// Called before a span is sent, to change or drop it. The web records no spans, so it is only stored.
    open var beforeSendSpan: ((any Span) -> (any Span)?)?
    /// Called before a screenshot is attached to an event; false leaves it out. The web takes no
    /// screenshots, so it is only stored.
    open var beforeCaptureScreenshot: ((Event) -> Bool)?
    /// Called before the view hierarchy is attached to an event; false leaves it out. Only stored.
    open var beforeCaptureViewHierarchy: ((Event) -> Bool)?
    /// The share of events sent, from 0 to 1 (nil sends all).
    open var sampleRate: NSNumber? = 1
    open var enableAutoSessionTracking = true
    open var enableGraphQLOperationTracking = false
    open var enableWatchdogTerminationTracking = true
    open var sessionTrackingIntervalMillis: UInt = 30_000
    open var attachStacktrace = true
    open var maxAttachmentSize: UInt = 20 * 1024 * 1024
    open var sendDefaultPii = false
    open var enableAutoPerformanceTracing = true
    open var enablePerformanceV2 = false
    open var enablePersistingTracesWhenCrashing = false
    /// Whether the scope is written to disk so a crash report can carry it. The web keeps no crash
    /// reports between page loads, so this is only stored.
    open var enableScopePersistence = true
    /// Sets up the scope every event starts from.
    open var initialScope: (Scope) -> Scope = { $0 }
    open var enableUIViewControllerTracing = true
    open var attachScreenshot = false
    open var attachViewHierarchy = false
    open var reportAccessibilityIdentifier = true
    open var enableUserInteractionTracing = true
    open var idleTimeout: TimeInterval = 3
    open var enablePreWarmedAppStartTracing = false
    open var enableNetworkTracking = true
    open var enableFileIOTracing = true
    open var enableDataSwizzling = true
    open var enableFileManagerSwizzling = false
    open var tracesSampleRate: NSNumber?
    open var isTracingEnabled: Bool { (tracesSampleRate?.doubleValue ?? 0) > 0 }
    open var inAppIncludes: [String] = []
    open var inAppExcludes: [String] = []
    open var enableSwizzling = true
    open var swizzleClassNameExcludes: Set<String> = []
    open var enableCoreDataTracing = true
    open var profilesSampleRate: NSNumber?
    open var enableAppLaunchProfiling = false
    open var enableAppHangTracking = true
    open var appHangTimeoutInterval: TimeInterval = 2
    open var enableAppHangTrackingV2 = false
    open var enableReportNonFullyBlockingAppHangs = true
    open var enableAutoBreadcrumbTracking = true
    open var tracePropagationTargets: [Any] = [".*"]
    open var enableCaptureFailedRequests = true
    open var failedRequestTargets: [Any] = [".*"]
    open var enableMetricKit = false
    open var enableMetricKitRawPayload = false
    open var enableTimeToFullDisplayTracing = false
    open var swiftAsyncStacktraces = false
    open var cacheDirectoryPath = NSTemporaryDirectory()
    open var enableSpotlight = false
    open var spotlightUrl = "http://localhost:8969/stream"
    open var enableLogs = false
    /// Session Replay's settings. A page records no replays; the settings are kept.
    open var sessionReplay = SentryReplayOptions()

    public override init() {}

    open func add(inAppInclude: String) { inAppIncludes.append(inAppInclude) }
    open func add(inAppExclude: String) { inAppExcludes.append(inAppExclude) }
    open var isAppHangTrackingDisabled: Bool { !enableAppHangTracking || appHangTimeoutInterval <= 0 }

    /// The DSN read apart, or nil when there is none or it doesn't parse.
    var parsedDsn: SentryDsn? { dsn.flatMap(SentryDsn.init) }
}

/// Session Replay's settings (sentry-cocoa 8.31 and later). A page records no replays, so nothing
/// is captured whatever the rates say.
open class SentryReplayOptions: NSObject, @unchecked Sendable {
    open var sessionSampleRate: Float = 0
    open var onErrorSampleRate: Float = 0
    open var maskAllText = true
    open var maskAllImages = true
    open var maskedViewClasses: [AnyClass] = []
    open var unmaskedViewClasses: [AnyClass] = []

    public override init() {}

    public init(sessionSampleRate: Float = 0, onErrorSampleRate: Float = 0, maskAllText: Bool = true, maskAllImages: Bool = true) {
        self.sessionSampleRate = sessionSampleRate
        self.onErrorSampleRate = onErrorSampleRate
        self.maskAllText = maskAllText
        self.maskAllImages = maskAllImages
    }
}

/// A DSN's parts: `scheme://key@host[:port]/[path/]project`.
package struct SentryDsn: Equatable {
    package let publicKey: String
    package let envelopeEndpoint: URL

    package init?(_ string: String) {
        guard let url = URL(string: string), let scheme = url.scheme, let host = url.host,
              let key = url.user, !key.isEmpty else { return nil }
        var parts = url.path.split(separator: "/").map(String.init)
        guard let project = parts.popLast(), !project.isEmpty else { return nil }
        let port = url.port.map { ":\($0)" } ?? ""
        let prefix = parts.map { "/\($0)" }.joined()
        guard let endpoint = URL(string: "\(scheme)://\(host)\(port)\(prefix)/api/\(project)/envelope/") else { return nil }
        publicKey = key
        envelopeEndpoint = endpoint
    }
}
