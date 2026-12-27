// Sentry's scope: the context every event takes on its way out (user, tags, extras, contexts,
// breadcrumbs, level, fingerprint, environment, attachments).
@_exported import WebFoundation

/// The context applied to every event captured while it is current.
open class Scope: NSObject, @unchecked Sendable {
    private let lock = NSLock()
    private let maxBreadcrumbs: Int
    private var userValue: User?
    private var tagValues: [String: String] = [:]
    private var extraValues: [String: Any] = [:]
    private var contextValues: [String: [String: Any]] = [:]
    private var crumbs: [Breadcrumb] = []
    private var levelValue: SentryLevel?
    private var fingerprintValue: [String] = []
    private var environmentValue: String?
    private var distValue: String?
    private var attachmentValues: [Attachment] = []

    public override convenience init() { self.init(maxBreadcrumbs: 100) }
    public init(maxBreadcrumbs: Int) { self.maxBreadcrumbs = max(0, maxBreadcrumbs) }
    /// A copy of another scope.
    public convenience init(scope: Scope) {
        self.init(maxBreadcrumbs: scope.maxBreadcrumbs)
        scope.lock.withLock {
            userValue = scope.userValue
            tagValues = scope.tagValues
            extraValues = scope.extraValues
            contextValues = scope.contextValues
            crumbs = scope.crumbs
            levelValue = scope.levelValue
            fingerprintValue = scope.fingerprintValue
            environmentValue = scope.environmentValue
            distValue = scope.distValue
            attachmentValues = scope.attachmentValues
        }
    }

    open func setUser(_ user: User?) { lock.withLock { userValue = user } }
    open func setTag(value: String, key: String) { lock.withLock { tagValues[key] = value } }
    open func removeTag(key: String) { lock.withLock { _ = tagValues.removeValue(forKey: key) } }
    open func setTags(_ tags: [String: String]?) { lock.withLock { tagValues = tags ?? [:] } }
    open func setExtra(value: Any?, key: String) { lock.withLock { extraValues[key] = value } }
    open func removeExtra(key: String) { lock.withLock { _ = extraValues.removeValue(forKey: key) } }
    open func setExtras(_ extras: [String: Any]?) { lock.withLock { extraValues = extras ?? [:] } }
    open func setContext(value: [String: Any], key: String) { lock.withLock { contextValues[key] = value } }
    open func removeContext(key: String) { lock.withLock { _ = contextValues.removeValue(forKey: key) } }
    open func setLevel(_ level: SentryLevel) { lock.withLock { levelValue = level } }
    open func setFingerprint(_ fingerprint: [String]?) { lock.withLock { fingerprintValue = fingerprint ?? [] } }
    open func setEnvironment(_ environment: String?) { lock.withLock { environmentValue = environment } }
    open func setDist(_ dist: String?) { lock.withLock { distValue = dist } }
    open func addBreadcrumb(_ crumb: Breadcrumb) {
        lock.withLock {
            guard maxBreadcrumbs > 0 else { return }
            crumbs.append(crumb)
            if crumbs.count > maxBreadcrumbs { crumbs.removeFirst(crumbs.count - maxBreadcrumbs) }
        }
    }
    open func clearBreadcrumbs() { lock.withLock { crumbs.removeAll() } }
    open func addAttachment(_ attachment: Attachment) { lock.withLock { attachmentValues.append(attachment) } }
    open func clearAttachments() { lock.withLock { attachmentValues.removeAll() } }
    /// Empties the scope.
    open func clear() {
        lock.withLock {
            userValue = nil; tagValues = [:]; extraValues = [:]; contextValues = [:]; crumbs = []
            levelValue = nil; fingerprintValue = []; environmentValue = nil; distValue = nil; attachmentValues = []
        }
    }

    /// The scope as a dictionary, as Sentry's own `serialize()` gives it.
    open func serialize() -> [String: Any] {
        lock.withLock {
            var out: [String: Any] = [:]
            if let userValue { out["user"] = userValue.serialize() }
            if !tagValues.isEmpty { out["tags"] = tagValues }
            if !extraValues.isEmpty { out["extra"] = extraValues }
            if !contextValues.isEmpty { out["context"] = contextValues }
            if !crumbs.isEmpty { out["breadcrumbs"] = crumbs.map { $0.serialize() } }
            if let levelValue { out["level"] = levelValue.description }
            if !fingerprintValue.isEmpty { out["fingerprint"] = fingerprintValue }
            if let environmentValue { out["environment"] = environmentValue }
            if let distValue { out["dist"] = distValue }
            return out
        }
    }

    var attachments: [Attachment] { lock.withLock { attachmentValues } }

    /// Puts the scope on `event`: what the event already says wins, as Sentry merges them.
    func apply(to event: Event, maxBreadcrumbs limit: Int) {
        lock.withLock {
            if event.user == nil { event.user = userValue }
            if !tagValues.isEmpty { event.tags = tagValues.merging(event.tags ?? [:]) { _, own in own } }
            if !extraValues.isEmpty { event.extra = extraValues.merging(event.extra ?? [:]) { _, own in own } }
            if !contextValues.isEmpty { event.context = contextValues.merging(event.context ?? [:]) { _, own in own } }
            if let levelValue { event.level = levelValue }
            if event.fingerprint == nil, !fingerprintValue.isEmpty { event.fingerprint = fingerprintValue }
            if event.environment == nil { event.environment = environmentValue }
            if event.dist == nil { event.dist = distValue }
            if event.breadcrumbs == nil, !crumbs.isEmpty { event.breadcrumbs = Array(crumbs.suffix(limit)) }
        }
    }
}
