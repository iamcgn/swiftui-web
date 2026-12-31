// The browser's Notification API as UserNotifications reads it (decision 0021,
// pf-usernotifications): the hook SwiftUIWebCanvas installs (NotificationsHost.swift) and
// UserNotifications uses. A module of its own, depending on nothing, so installing the hook
// links only this into an app that never posts a notification (decision 0006).

// MARK: - The host

public enum _UserNotificationsHost {
    /// The browser's current permission, when the host is in place.
    nonisolated(unsafe) public static var permission: (() -> UNAuthorizationStatus)?
    /// Asks the browser (a prompt the first time); the answer on the main actor.
    nonisolated(unsafe) public static var requestPermission: ((@escaping @MainActor (UNAuthorizationStatus) -> Void) -> Void)?
    /// Shows a notification; `onClick` is the user opening it.
    nonisolated(unsafe) public static var show: ((_ title: String, _ body: String, _ identifier: String, _ onClick: @escaping @MainActor () -> Void) -> Void)?
    /// Shows the app's badge: a count, or 0 to clear it (the browser's Badging API, which an
    /// installed web app has).
    nonisolated(unsafe) public static var setBadge: ((Int) -> Void)?
    /// The app's badge count, which `UIApplication.applicationIconBadgeNumber` and
    /// `UNUserNotificationCenter.setBadgeCount` share.
    nonisolated(unsafe) public private(set) static var badgeCount = 0

    /// Sets the badge count (never below 0) and shows it through the host.
    public static func showBadge(_ count: Int) {
        badgeCount = max(count, 0)
        setBadge?(badgeCount)
    }
}

public enum UNAuthorizationStatus: Int, Sendable {
    case notDetermined = 0
    case denied = 1
    case authorized = 2
    case provisional = 3
    case ephemeral = 4
}
