// UserNotifications for the web (decision 0021, pf-usernotifications): the centre, its
// settings, authorisation, local requests and the delegate's two callbacks, over the browser's
// Notification API through a host hook (`_UserNotificationsHost`: `Notification.permission`,
// `requestPermission()`, `new Notification` for a delivered request, the click back as a
// response). Remote (push) notifications have no service in a page: `UIApplication`'s
// registration fails through its delegate (UIKitWeb). Written against the Countries app's
// `UserPermissionsInteractor` and `PushNotificationsHandler`.
// Apple's frameworks re-export Foundation: a file importing only this module names NSObject and Data.
@_exported import WebFoundation
@_exported import UserNotificationsHost

// MARK: - The host

// The hook (`_UserNotificationsHost`) and `UNAuthorizationStatus`, which it answers with, are in
// UserNotificationsHost, a module of its own, so the browser host installs it without linking
// this module into an app that posts no notifications (decision 0006).

// MARK: - Authorization

public struct UNAuthorizationOptions: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let badge = UNAuthorizationOptions(rawValue: 1 << 0)
    public static let sound = UNAuthorizationOptions(rawValue: 1 << 1)
    public static let alert = UNAuthorizationOptions(rawValue: 1 << 2)
    public static let carPlay = UNAuthorizationOptions(rawValue: 1 << 3)
    public static let criticalAlert = UNAuthorizationOptions(rawValue: 1 << 4)
    public static let providesAppNotificationSettings = UNAuthorizationOptions(rawValue: 1 << 5)
    public static let provisional = UNAuthorizationOptions(rawValue: 1 << 6)
    /// Siri reads notifications aloud (asked for, as Apple's; a page has no announcer).
    public static let announcement = UNAuthorizationOptions(rawValue: 1 << 7)
    public static let timeSensitive = UNAuthorizationOptions(rawValue: 1 << 8)
}

public enum UNNotificationSetting: Int, Sendable {
    case notSupported = 0
    case disabled = 1
    case enabled = 2
}

/// The app's notification settings: the browser's permission, the alert setting with it.
public final class UNNotificationSettings: @unchecked Sendable {
    public let authorizationStatus: UNAuthorizationStatus
    public var alertSetting: UNNotificationSetting { authorizationStatus == .authorized ? .enabled : .disabled }
    public var soundSetting: UNNotificationSetting { authorizationStatus == .authorized ? .enabled : .disabled }
    /// Enabled with the permission where the browser can badge the app, as an installed web
    /// app can; not supported in a page without the Badging API.
    public var badgeSetting: UNNotificationSetting {
        _UserNotificationsHost.setBadge == nil ? .notSupported : authorizationStatus == .authorized ? .enabled : .disabled
    }
    public var lockScreenSetting: UNNotificationSetting { .notSupported }
    public var notificationCenterSetting: UNNotificationSetting { .notSupported }
    public var carPlaySetting: UNNotificationSetting { .notSupported }
    public var criticalAlertSetting: UNNotificationSetting { .notSupported }
    public var alertStyle: UNAlertStyle { authorizationStatus == .authorized ? .banner : .none }
    public var providesAppNotificationSettings: Bool { false }
    public var showPreviewsSetting: UNShowPreviewsSetting { .always }
    public var timeSensitiveSetting: UNNotificationSetting { .notSupported }
    public var scheduledDeliverySetting: UNNotificationSetting { .notSupported }
    public var directMessagesSetting: UNNotificationSetting { .notSupported }
    /// Siri announcing notifications; a page has no announcer.
    public var announcementSetting: UNNotificationSetting { .notSupported }
    init(authorizationStatus: UNAuthorizationStatus) { self.authorizationStatus = authorizationStatus }
}

public enum UNAlertStyle: Int, Sendable { case none = 0, banner = 1, alert = 2 }

/// When the system shows previews of an app's notifications.
public enum UNShowPreviewsSetting: Int, Sendable { case always = 0, whenAuthenticated = 1, never = 2 }

/// How much a notification should interrupt the person (Focus and the lock screen on iOS).
public enum UNNotificationInterruptionLevel: UInt, Sendable { case passive = 0, active = 1, timeSensitive = 2, critical = 3 }

// MARK: - Content, triggers, requests

/// The content of a notification.
open class UNNotificationContent: @unchecked Sendable {
    public internal(set) var title = ""
    public internal(set) var subtitle = ""
    public internal(set) var body = ""
    public internal(set) var badge: Int?
    public internal(set) var sound: UNNotificationSound?
    public internal(set) var userInfo: [AnyHashable: Any] = [:]
    public internal(set) var categoryIdentifier = ""
    public internal(set) var threadIdentifier = ""
    public internal(set) var interruptionLevel: UNNotificationInterruptionLevel = .active
    public internal(set) var relevanceScore: Double = 0
    public internal(set) var targetContentIdentifier: String?
    /// Images, sounds or videos shown with the notification; the page's notification shows the text.
    public internal(set) var attachments: [UNNotificationAttachment] = []
    /// The launch image to show when the app opens from the notification (a page shows none).
    public internal(set) var launchImageName = ""
    /// The Focus filter criteria the notification matches.
    public internal(set) var filterCriteria: String?
    init() {}
    public func mutableCopy() -> UNMutableNotificationContent {
        let copy = UNMutableNotificationContent()
        copy.title = title; copy.subtitle = subtitle; copy.body = body; copy.badge = badge
        copy.sound = sound; copy.userInfo = userInfo; copy.categoryIdentifier = categoryIdentifier; copy.threadIdentifier = threadIdentifier
        copy.interruptionLevel = interruptionLevel; copy.relevanceScore = relevanceScore; copy.targetContentIdentifier = targetContentIdentifier
        copy.attachments = attachments; copy.launchImageName = launchImageName; copy.filterCriteria = filterCriteria
        return copy
    }

    /// The content updated from a provider (a messaging intent that makes a communication
    /// notification). A page has no communication notifications, so the provider is refused
    /// with `contentProvidingObjectNotAllowed`, as iOS refuses an app without the capability.
    public func updating(from provider: any UNNotificationContentProviding) throws -> UNNotificationContent {
        throw UNError(.contentProvidingObjectNotAllowed)
    }
}

/// An object that provides content for a notification (Intents' messaging and call intents).
public protocol UNNotificationContentProviding {}

/// The editable content of a notification.
public final class UNMutableNotificationContent: UNNotificationContent, @unchecked Sendable {
    public override init() { super.init() }
    public override var title: String { get { super.title } set { super.title = newValue } }
    public override var subtitle: String { get { super.subtitle } set { super.subtitle = newValue } }
    public override var body: String { get { super.body } set { super.body = newValue } }
    public override var badge: Int? { get { super.badge } set { super.badge = newValue } }
    public override var sound: UNNotificationSound? { get { super.sound } set { super.sound = newValue } }
    public override var userInfo: [AnyHashable: Any] { get { super.userInfo } set { super.userInfo = newValue } }
    public override var categoryIdentifier: String { get { super.categoryIdentifier } set { super.categoryIdentifier = newValue } }
    public override var threadIdentifier: String { get { super.threadIdentifier } set { super.threadIdentifier = newValue } }
    public override var interruptionLevel: UNNotificationInterruptionLevel {
        get { super.interruptionLevel }
        set { super.interruptionLevel = newValue }
    }
    public override var relevanceScore: Double { get { super.relevanceScore } set { super.relevanceScore = newValue } }
    public override var targetContentIdentifier: String? {
        get { super.targetContentIdentifier }
        set { super.targetContentIdentifier = newValue }
    }
    public override var attachments: [UNNotificationAttachment] { get { super.attachments } set { super.attachments = newValue } }
    public override var launchImageName: String { get { super.launchImageName } set { super.launchImageName = newValue } }
    public override var filterCriteria: String? { get { super.filterCriteria } set { super.filterCriteria = newValue } }
}

// MARK: - Attachments

/// The media type to read an attachment's file as, in place of its extension.
public let UNNotificationAttachmentOptionsTypeHintKey = "UNNotificationAttachmentOptionsTypeHintKey"
/// Whether the attachment's thumbnail is hidden.
public let UNNotificationAttachmentOptionsThumbnailHiddenKey = "UNNotificationAttachmentOptionsThumbnailHiddenKey"
/// The part of the image the thumbnail shows (a normalized rectangle's dictionary).
public let UNNotificationAttachmentOptionsThumbnailClippingRectKey = "UNNotificationAttachmentOptionsThumbnailClippingRectKey"
/// The frame of a movie or animated image the thumbnail shows (a time or a frame number).
public let UNNotificationAttachmentOptionsThumbnailTimeKey = "UNNotificationAttachmentOptionsThumbnailTimeKey"

/// An image, sound or video file shown with a notification. As on iOS, the file has to be a
/// file URL of a type notifications show (its extension, or the type hint): anything else
/// throws `attachmentInvalidURL` or `attachmentUnrecognizedType`. The page's notification
/// shows the text only, so the file is kept and not shown.
public final class UNNotificationAttachment: @unchecked Sendable {
    public let identifier: String
    public let url: URL
    /// The file's type identifier (`public.jpeg`, `public.mp3`, ...).
    public let type: String

    /// The types iOS shows, by file extension: images, audio and video.
    static let types: [String: String] = [
        "jpg": "public.jpeg", "jpeg": "public.jpeg", "png": "public.png", "gif": "com.compuserve.gif",
        "heic": "public.heic", "heif": "public.heif",
        "aif": "public.aiff-audio", "aiff": "public.aiff-audio", "wav": "com.microsoft.waveform-audio",
        "mp3": "public.mp3", "m4a": "com.apple.m4a-audio", "mp4": "public.mpeg-4", "m4v": "com.apple.m4v-video",
        "mov": "com.apple.quicktime-movie", "mpg": "public.mpeg", "mpeg": "public.mpeg", "avi": "public.avi",
    ]

    public convenience init(identifier: String, url: URL, options: [AnyHashable: Any]? = nil) throws {
        guard url.isFileURL else { throw UNError(.attachmentInvalidURL) }
        let type: String
        if let hint = options?[UNNotificationAttachmentOptionsTypeHintKey] as? String {
            guard Set(Self.types.values).contains(hint) else { throw UNError(.attachmentUnrecognizedType) }
            type = hint
        } else {
            guard let known = Self.types[url.pathExtension.lowercased()] else { throw UNError(.attachmentUnrecognizedType) }
            type = known
        }
        // The file has to be on disk when the attachment is made, as Apple's documentation says.
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), !isDirectory.boolValue else {
            throw UNError(.attachmentInvalidURL)
        }
        self.init(identifier: identifier.isEmpty ? UUID().uuidString : identifier, url: url, type: type)
    }

    init(identifier: String, url: URL, type: String) {
        self.identifier = identifier
        self.url = url
        self.type = type
    }
}

public final class UNNotificationSound: @unchecked Sendable {
    public static let `default` = UNNotificationSound()
    public static let defaultCritical = UNNotificationSound()
    public static func named(_ name: String) -> UNNotificationSound { UNNotificationSound() }
    init() {}
    /// A sound file in the app bundle; the page plays no notification sounds.
    public init(named name: UNNotificationSoundName) {}
    /// The default ringtone, for a notification that is a call.
    public static let defaultRingtone = UNNotificationSound()
    /// A ringtone from the app bundle.
    public static func ringtoneSoundNamed(_ name: UNNotificationSoundName) -> UNNotificationSound { UNNotificationSound() }
    /// A critical alert's sound from the app bundle, which plays through Do Not Disturb on iOS.
    public static func criticalSoundNamed(_ name: UNNotificationSoundName) -> UNNotificationSound { UNNotificationSound() }
    public static func criticalSoundNamed(_ name: UNNotificationSoundName, withAudioVolume volume: Float) -> UNNotificationSound { UNNotificationSound() }
    public static func defaultCriticalSound(withAudioVolume volume: Float) -> UNNotificationSound { UNNotificationSound() }
}

/// The name of a sound file in the app bundle.
public struct UNNotificationSoundName: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
}

/// When a notification fires.
open class UNNotificationTrigger: @unchecked Sendable {
    public let repeats: Bool
    init(repeats: Bool) { self.repeats = repeats }
}

/// After an interval.
public final class UNTimeIntervalNotificationTrigger: UNNotificationTrigger, @unchecked Sendable {
    public let timeInterval: TimeInterval
    public init(timeInterval: TimeInterval, repeats: Bool) {
        self.timeInterval = timeInterval
        super.init(repeats: repeats)
    }

    /// When the trigger next fires counted from now: the interval from this moment.
    public func nextTriggerDate() -> Date? { Date(timeIntervalSinceNow: timeInterval) }
}

/// The trigger of a notification sent by push from a server. A page receives no push
/// notifications (`UIApplication`'s registration fails), so the app never sees one; the class
/// is here for the `is UNPushNotificationTrigger` checks apps make.
public final class UNPushNotificationTrigger: UNNotificationTrigger, @unchecked Sendable {
    init() { super.init(repeats: false) }
}

/// At the next date that matches the components (an alarm's hour and minute, a weekday).
public final class UNCalendarNotificationTrigger: UNNotificationTrigger, @unchecked Sendable {
    public let dateComponents: DateComponents
    public init(dateMatching dateComponents: DateComponents, repeats: Bool) {
        self.dateComponents = dateComponents
        super.init(repeats: repeats)
    }

    /// The first date after now whose year, month, day, weekday, hour, minute and second
    /// match the components given; a unit smaller than the smallest given takes its lowest
    /// value (`hour: 7` fires at 7:00:00), as Foundation's search does. Nil when none does
    /// within eight years.
    public func nextTriggerDate() -> Date? { nextDate(after: Date()) }

    func nextDate(after now: Date) -> Date? {
        var calendar = dateComponents.calendar ?? Calendar.current
        if let zone = dateComponents.timeZone { calendar.timeZone = zone }
        let c = dateComponents
        let hours = c.hour.map { [$0] } ?? (c.minute != nil || c.second != nil ? Array(0..<24) : [0])
        let minutes = c.minute.map { [$0] } ?? (c.second != nil ? Array(0..<60) : [0])
        let second = c.second ?? 0
        var day = calendar.startOfDay(for: now)
        for _ in 0..<(366 * 8) {
            let parts = calendar.dateComponents([.year, .month, .day, .weekday], from: day)
            if (c.year == nil || c.year == parts.year) && (c.month == nil || c.month == parts.month)
                && (c.day == nil || c.day == parts.day) && (c.weekday == nil || c.weekday == parts.weekday) {
                for hour in hours {
                    for minute in minutes {
                        guard let candidate = calendar.date(bySettingHour: hour, minute: minute, second: second, of: day) else { continue }
                        if candidate > now { return candidate }
                    }
                }
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return nil }
            day = next
        }
        return nil
    }
}

/// A notification the app asks to show (`add(_:)`).
public final class UNNotificationRequest: @unchecked Sendable {
    public let identifier: String
    public let content: UNNotificationContent
    public let trigger: UNNotificationTrigger?
    public init(identifier: String, content: UNNotificationContent, trigger: UNNotificationTrigger?) {
        self.identifier = identifier
        self.content = content
        self.trigger = trigger
    }
}

/// A delivered notification.
public final class UNNotification: @unchecked Sendable {
    public let request: UNNotificationRequest
    public let date: Date
    init(request: UNNotificationRequest, date: Date = Date()) {
        self.request = request
        self.date = date
    }
}

/// The user's response: opening a notification (the default action).
open class UNNotificationResponse: @unchecked Sendable {
    public let notification: UNNotification
    public let actionIdentifier: String
    init(notification: UNNotification, actionIdentifier: String) {
        self.notification = notification
        self.actionIdentifier = actionIdentifier
    }
}

/// The response to an action that takes text: the text the user typed.
public final class UNTextInputNotificationResponse: UNNotificationResponse, @unchecked Sendable {
    public let userText: String
    init(notification: UNNotification, actionIdentifier: String, userText: String) {
        self.userText = userText
        super.init(notification: notification, actionIdentifier: actionIdentifier)
    }
}

public let UNNotificationDefaultActionIdentifier = "com.apple.UNNotificationDefaultActionIdentifier"
public let UNNotificationDismissActionIdentifier = "com.apple.UNNotificationDismissActionIdentifier"

public struct UNNotificationPresentationOptions: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let badge = UNNotificationPresentationOptions(rawValue: 1 << 0)
    public static let sound = UNNotificationPresentationOptions(rawValue: 1 << 1)
    public static let list = UNNotificationPresentationOptions(rawValue: 1 << 3)
    public static let banner = UNNotificationPresentationOptions(rawValue: 1 << 4)
    @available(*, deprecated, renamed: "list")
    public static let alert = UNNotificationPresentationOptions(rawValue: 1 << 2)
}

public final class UNNotificationCategory: @unchecked Sendable {
    public let identifier: String
    /// The buttons a notification of the category offers; the page's notifications show none.
    public let actions: [UNNotificationAction]
    public let intentIdentifiers: [String]
    public let options: UNNotificationCategoryOptions
    /// The text shown in place of the body when previews are hidden.
    public let hiddenPreviewsBodyPlaceholder: String
    /// The format of the summary of the category's grouped notifications (`%u more`).
    public let categorySummaryFormat: String
    public init(identifier: String, actions: [UNNotificationAction], intentIdentifiers: [String], options: UNNotificationCategoryOptions = []) {
        self.identifier = identifier
        self.actions = actions
        self.intentIdentifiers = intentIdentifiers
        self.options = options
        self.hiddenPreviewsBodyPlaceholder = ""
        self.categorySummaryFormat = ""
    }
    public init(identifier: String, actions: [UNNotificationAction], intentIdentifiers: [String],
                hiddenPreviewsBodyPlaceholder: String, options: UNNotificationCategoryOptions = []) {
        self.identifier = identifier
        self.actions = actions
        self.intentIdentifiers = intentIdentifiers
        self.options = options
        self.hiddenPreviewsBodyPlaceholder = hiddenPreviewsBodyPlaceholder
        self.categorySummaryFormat = ""
    }
    public init(identifier: String, actions: [UNNotificationAction], intentIdentifiers: [String],
                hiddenPreviewsBodyPlaceholder: String?, categorySummaryFormat: String?, options: UNNotificationCategoryOptions = []) {
        self.identifier = identifier
        self.actions = actions
        self.intentIdentifiers = intentIdentifiers
        self.options = options
        self.hiddenPreviewsBodyPlaceholder = hiddenPreviewsBodyPlaceholder ?? ""
        self.categorySummaryFormat = categorySummaryFormat ?? ""
    }
}

/// A button on a notification of a category.
open class UNNotificationAction: @unchecked Sendable {
    public let identifier: String
    public let title: String
    public let options: UNNotificationActionOptions
    public let icon: UNNotificationActionIcon?
    public init(identifier: String, title: String, options: UNNotificationActionOptions = []) {
        self.identifier = identifier
        self.title = title
        self.options = options
        self.icon = nil
    }
    public init(identifier: String, title: String, options: UNNotificationActionOptions = [], icon: UNNotificationActionIcon?) {
        self.identifier = identifier
        self.title = title
        self.options = options
        self.icon = icon
    }
}

/// An action that takes typed text.
public final class UNTextInputNotificationAction: UNNotificationAction, @unchecked Sendable {
    public let textInputButtonTitle: String
    public let textInputPlaceholder: String
    public init(identifier: String, title: String, options: UNNotificationActionOptions = [], textInputButtonTitle: String, textInputPlaceholder: String) {
        self.textInputButtonTitle = textInputButtonTitle
        self.textInputPlaceholder = textInputPlaceholder
        super.init(identifier: identifier, title: title, options: options)
    }
    public init(identifier: String, title: String, options: UNNotificationActionOptions = [], icon: UNNotificationActionIcon?,
                textInputButtonTitle: String, textInputPlaceholder: String) {
        self.textInputButtonTitle = textInputButtonTitle
        self.textInputPlaceholder = textInputPlaceholder
        super.init(identifier: identifier, title: title, options: options, icon: icon)
    }
}

/// An action's icon: a system symbol or a template image.
public final class UNNotificationActionIcon: @unchecked Sendable {
    public let name: String
    private init(name: String) { self.name = name }
    public convenience init(systemImageName: String) { self.init(name: systemImageName) }
    public convenience init(templateImageName: String) { self.init(name: templateImageName) }
}

public struct UNNotificationActionOptions: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let authenticationRequired = UNNotificationActionOptions(rawValue: 1 << 0)
    public static let destructive = UNNotificationActionOptions(rawValue: 1 << 1)
    public static let foreground = UNNotificationActionOptions(rawValue: 1 << 2)
}
public struct UNNotificationCategoryOptions: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let customDismissAction = UNNotificationCategoryOptions(rawValue: 1 << 0)
    public static let allowInCarPlay = UNNotificationCategoryOptions(rawValue: 1 << 1)
    /// Show the title while previews are hidden.
    public static let hiddenPreviewsShowTitle = UNNotificationCategoryOptions(rawValue: 1 << 2)
    /// Show the subtitle while previews are hidden.
    public static let hiddenPreviewsShowSubtitle = UNNotificationCategoryOptions(rawValue: 1 << 3)
}

// MARK: - The delegate

/// An interface for processing incoming notifications and responding to notification actions.
public protocol UNUserNotificationCenterDelegate: AnyObject {
    /// A notification arriving while the app is in the foreground: what to show for it.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void)
    /// The user acted on a notification (opened it).
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void)
    func userNotificationCenter(_ center: UNUserNotificationCenter, openSettingsFor notification: UNNotification?)
    /// The async form of `willPresent`: an app implements one form or the other.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions
    /// The async form of `didReceive`: an app implements one form or the other.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async
}

// The centre calls the completion-handler forms on the main actor. Their defaults run the async
// forms and answer on the main actor, as iOS calls back on the main thread, so an app that
// implements only the async forms is asked too; one that implements neither presents nothing.
extension UNUserNotificationCenterDelegate {
    public func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                       withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        nonisolated(unsafe) let delegate = self
        nonisolated(unsafe) let completionHandler = completionHandler
        Task { @MainActor in completionHandler(await delegate.userNotificationCenter(center, willPresent: notification)) }
    }
    public func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                       withCompletionHandler completionHandler: @escaping () -> Void) {
        nonisolated(unsafe) let delegate = self
        nonisolated(unsafe) let completionHandler = completionHandler
        Task { @MainActor in
            await delegate.userNotificationCenter(center, didReceive: response)
            completionHandler()
        }
    }
    public func userNotificationCenter(_ center: UNUserNotificationCenter, openSettingsFor notification: UNNotification?) {}
    public func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [] }
    public func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {}
}

// MARK: - The centre

/// The central object for managing notification-related activities for your app.
public final class UNUserNotificationCenter: @unchecked Sendable {
    private static let shared = UNUserNotificationCenter()
    public static func current() -> UNUserNotificationCenter { shared }

    public weak var delegate: (any UNUserNotificationCenterDelegate)?
    public var supportsContentExtensions: Bool { false }
    /// Requests the host remembers answering, delivered or pending (`add` with a trigger waits).
    public private(set) var pendingRequests: [UNNotificationRequest] = []
    public private(set) var deliveredNotifications: [UNNotification] = []
    private var categories: Set<UNNotificationCategory> = []
    /// The permission without a host: never asked, never granted.
    nonisolated(unsafe) private static var permissionWithoutHost: UNAuthorizationStatus = .notDetermined

    init() {}

    private var status: UNAuthorizationStatus { _UserNotificationsHost.permission?() ?? Self.permissionWithoutHost }

    /// The app's settings now (the browser's permission).
    public func getNotificationSettings(completionHandler: @escaping (UNNotificationSettings) -> Void) {
        completionHandler(UNNotificationSettings(authorizationStatus: status))
    }

    public func notificationSettings() async -> UNNotificationSettings { UNNotificationSettings(authorizationStatus: status) }

    /// Asks the user (the browser's prompt the first time); `false` without a host.
    public func requestAuthorization(options: UNAuthorizationOptions = [], completionHandler: @escaping (Bool, Error?) -> Void) {
        if status == .authorized { completionHandler(true, nil); return }
        guard let request = _UserNotificationsHost.requestPermission else {
            Self.permissionWithoutHost = .denied
            completionHandler(false, nil)
            return
        }
        nonisolated(unsafe) let completionHandler = completionHandler
        request { answer in completionHandler(answer == .authorized, nil) }
    }

    public func requestAuthorization(options: UNAuthorizationOptions = []) async throws -> Bool {
        try await withCheckedThrowingContinuation { continuation in
            requestAuthorization(options: options) { granted, error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume(returning: granted) }
            }
        }
    }

    /// The categories set last, which replace any set before.
    public func setNotificationCategories(_ categories: Set<UNNotificationCategory>) { self.categories = categories }
    public func getNotificationCategories(completionHandler: @escaping (Set<UNNotificationCategory>) -> Void) { completionHandler(categories) }
    public func notificationCategories() async -> Set<UNNotificationCategory> { categories }

    /// Schedules a local notification: shown through the host (after the trigger's interval
    /// when it has one), the delegate asked first while the app is in the foreground, as on
    /// iOS; a click is the default action delivered to the delegate.
    public func add(_ request: UNNotificationRequest, withCompletionHandler completionHandler: ((Error?) -> Void)? = nil) {
        guard status == .authorized else {
            completionHandler?(UNError(.notificationsNotAllowed))
            return
        }
        pendingRequests.append(request)
        // Delivery is asynchronous, on the main actor, as iOS delivers after `add` returns.
        let interval: TimeInterval
        if let calendar = request.trigger as? UNCalendarNotificationTrigger {
            interval = calendar.nextTriggerDate().map { max(0, $0.timeIntervalSinceNow) } ?? .infinity
        } else {
            interval = (request.trigger as? UNTimeIntervalNotificationTrigger)?.timeInterval ?? 0
        }
        guard interval.isFinite else {   // a date that never comes: pending, never delivered
            completionHandler?(nil)
            return
        }
        Task { @MainActor [weak self] in
            if interval > 0 { try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000)) }
            self?.deliver(request)
        }
        completionHandler?(nil)
    }

    public func add(_ request: UNNotificationRequest) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            add(request) { error in if let error { continuation.resume(throwing: error) } else { continuation.resume() } }
        }
    }

    @MainActor
    private func deliver(_ request: UNNotificationRequest) {
        guard pendingRequests.contains(where: { $0 === request }) else { return }   // removed before it fired
        pendingRequests.removeAll { $0 === request }
        let notification = UNNotification(request: request)
        deliveredNotifications.append(notification)
        // A request with a badge sets the app's badge when it is delivered, as on iOS; in the
        // foreground only when the delegate presents it with `.badge`.
        let badge = { if let count = request.content.badge { _UserNotificationsHost.showBadge(count) } }
        let show = { [weak self] in
            guard let self else { return }
            _UserNotificationsHost.show?(request.content.title, request.content.body, request.identifier) { [weak self] in
                guard let self else { return }
                let response = UNNotificationResponse(notification: notification, actionIdentifier: UNNotificationDefaultActionIdentifier)
                self.delegate?.userNotificationCenter(self, didReceive: response) {}
            }
        }
        if let delegate {
            // The foreground rule: the delegate chooses what to present; nothing means nothing shown.
            delegate.userNotificationCenter(self, willPresent: notification) { options in
                if options.contains(.badge) { badge() }
                if !options.subtracting(.badge).isEmpty { show() }
            }
        } else {
            badge()
            show()
        }
    }

    public func getPendingNotificationRequests(completionHandler: @escaping ([UNNotificationRequest]) -> Void) { completionHandler(pendingRequests) }
    public func pendingNotificationRequests() async -> [UNNotificationRequest] { pendingRequests }
    public func removePendingNotificationRequests(withIdentifiers identifiers: [String]) { pendingRequests.removeAll { identifiers.contains($0.identifier) } }
    public func removeAllPendingNotificationRequests() { pendingRequests.removeAll() }
    public func getDeliveredNotifications(completionHandler: @escaping ([UNNotification]) -> Void) { completionHandler(deliveredNotifications) }
    public func deliveredNotifications() async -> [UNNotification] { deliveredNotifications }
    public func removeDeliveredNotifications(withIdentifiers identifiers: [String]) { deliveredNotifications.removeAll { identifiers.contains($0.request.identifier) } }
    public func removeAllDeliveredNotifications() { deliveredNotifications.removeAll() }
    /// Sets the app's badge (0 clears it): the browser's app badge where an installed web app
    /// has one; the count is kept either way and `UIApplication` reads the same one.
    public func setBadgeCount(_ newBadgeCount: Int) async throws { _UserNotificationsHost.showBadge(newBadgeCount) }
    public func setBadgeCount(_ newBadgeCount: Int, withCompletionHandler completionHandler: (@Sendable (Error?) -> Void)? = nil) {
        _UserNotificationsHost.showBadge(newBadgeCount)
        completionHandler?(nil)
    }

    /// Tests: the host-less permission back to never asked.
    public static func _resetWithoutHost() { permissionWithoutHost = .notDetermined }
}

extension UNNotificationCategory: Hashable {
    public static func == (lhs: UNNotificationCategory, rhs: UNNotificationCategory) -> Bool { lhs.identifier == rhs.identifier }
    public func hash(into hasher: inout Hasher) { hasher.combine(identifier) }
}

/// The domain of UserNotifications' errors.
public let UNErrorDomain = "UNErrorDomain"

/// An error UserNotifications reports: notifications not allowed, an attachment it can't use,
/// a request it can't schedule, content it can't update.
public struct UNError: CustomNSError, Hashable, Sendable, CustomStringConvertible {
    /// The codes of UserNotifications' errors.
    public enum Code: Int, Hashable, Sendable {
        case notificationsNotAllowed = 1
        case attachmentInvalidURL = 100
        case attachmentUnrecognizedType = 101
        case attachmentInvalidFileSize = 102
        case attachmentNotInDataStore = 103
        case attachmentMoveIntoDataStoreFailed = 104
        case attachmentCorrupt = 105
        case notificationInvalidNoDate = 1400
        case notificationInvalidNoContent = 1401
        case contentProvidingObjectNotAllowed = 1500
        case contentProvidingInvalid = 1501
        case badgeInputInvalid = 1600
    }

    public let code: Code
    public init(_ code: Code, userInfo: [String: Any] = [:]) { self.code = code }

    public static var errorDomain: String { UNErrorDomain }
    public var errorCode: Int { code.rawValue }
    public var errorUserInfo: [String: Any] { [:] }
    public var description: String { "UNErrorDomain error \(code.rawValue)" }

    public static var notificationsNotAllowed: Code { .notificationsNotAllowed }
    public static var attachmentInvalidURL: Code { .attachmentInvalidURL }
    public static var attachmentUnrecognizedType: Code { .attachmentUnrecognizedType }
    public static var attachmentInvalidFileSize: Code { .attachmentInvalidFileSize }
    public static var attachmentNotInDataStore: Code { .attachmentNotInDataStore }
    public static var attachmentMoveIntoDataStoreFailed: Code { .attachmentMoveIntoDataStoreFailed }
    public static var attachmentCorrupt: Code { .attachmentCorrupt }
    public static var notificationInvalidNoDate: Code { .notificationInvalidNoDate }
    public static var notificationInvalidNoContent: Code { .notificationInvalidNoContent }
    public static var contentProvidingObjectNotAllowed: Code { .contentProvidingObjectNotAllowed }
    public static var contentProvidingInvalid: Code { .contentProvidingInvalid }
    public static var badgeInputInvalid: Code { .badgeInputInvalid }
}

/// `catch UNError.notificationsNotAllowed`: an error that is a UserNotifications error with the code.
public func ~= (code: UNError.Code, error: any Error) -> Bool {
    (error as? UNError)?.code == code
}

// MARK: - Service extensions

/// The extension that edits a remote notification's content before it shows (decrypting it,
/// adding an attachment). A page receives no push notifications, so the system never calls one;
/// an app's subclass builds, and its methods run when the app calls them itself.
open class UNNotificationServiceExtension: @unchecked Sendable {
    public init() {}

    /// Edits the request's content and passes the result to the handler. By default, the
    /// content unchanged.
    open func didReceive(_ request: UNNotificationRequest, withContentHandler contentHandler: @escaping (UNNotificationContent) -> Void) {
        contentHandler(request.content)
    }

    /// Called when the time to edit the content runs out, for the subclass to deliver what it
    /// has. By default, nothing.
    open func serviceExtensionTimeWillExpire() {}
}

// MARK: - Localized notification strings

extension NSString {
    /// The app's localized string for `key`, with `arguments` put in its `%@` (and `%d`,
    /// `%1$@`, ...) placeholders, as iOS formats a notification's text when it is shown.
    public class func localizedUserNotificationString(forKey key: String, arguments: [Any]?) -> String {
        let format = Bundle.main.localizedString(forKey: key, value: key, table: nil)
        return _UNNotificationFormat.fill(format, arguments ?? [])
    }
}

/// The placeholders notification strings use, each argument written as its description.
enum _UNNotificationFormat {
    static func fill(_ format: String, _ arguments: [Any]) -> String {
        var out = ""
        var next = 0
        let characters = Array(format)
        var i = 0
        while i < characters.count {
            guard characters[i] == "%", i + 1 < characters.count else { out.append(characters[i]); i += 1; continue }
            var j = i + 1
            if characters[j] == "%" { out.append("%"); i = j + 1; continue }
            var position: Int?
            var digits = ""
            while j < characters.count, characters[j].isNumber { digits.append(characters[j]); j += 1 }
            if !digits.isEmpty, j < characters.count, characters[j] == "$" { position = Int(digits); j += 1 } else { j = i + 1 }
            while j < characters.count, "lhqzt".contains(characters[j]) { j += 1 }
            guard j < characters.count, "@dius".contains(characters[j]) else { out.append(characters[i]); i += 1; continue }
            let index: Int
            if let position { index = position - 1 } else { index = next; next += 1 }
            if arguments.indices.contains(index) { out += String(describing: arguments[index]) }
            i = j + 1
        }
        return out
    }
}

// MARK: - Identity

// Apple's notification objects are NSObjects, equal and hashed by identity: an app keeps the
// responses it has yet to handle in a `Set` (Harbour's app state).
extension UNNotificationRequest: Hashable {
    public static func == (lhs: UNNotificationRequest, rhs: UNNotificationRequest) -> Bool { lhs === rhs }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}
extension UNNotification: Hashable {
    public static func == (lhs: UNNotification, rhs: UNNotification) -> Bool { lhs === rhs }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}
extension UNNotificationResponse: Hashable {
    public static func == (lhs: UNNotificationResponse, rhs: UNNotificationResponse) -> Bool { lhs === rhs }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}
