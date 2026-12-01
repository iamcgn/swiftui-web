// The notifications an app posts to assistive technology (iOS 17's `AccessibilityNotification`):
// an announcement, a layout or screen change, or a page scrolled. On the web each one joins the
// queue the page's host drains every frame, where an announcement is spoken through a live region.
#if os(WASI)
import WebFoundation   // never full Foundation on wasm: it links ICU (decisions 0006, 0017)
#else
import Foundation
#endif
import WebGraphics

/// The kinds of notification an app can post to assistive technology.
public enum AccessibilityNotification {
    /// Speaks a string (`AccessibilityNotification.Announcement("Saved").post()`). An attributed
    /// announcement's `accessibilitySpeechAnnouncementPriority` (its first character's) reaches
    /// the host: a high one is spoken at once through an assertive live region, a low one only
    /// when nothing else was announced in the same frame. A browser can't promise more: a screen
    /// reader decides itself whether an assertive region cuts off what it is saying.
    public struct Announcement: Sendable {
        package let text: String
        package let priority: _AccessibilitySpeechAnnouncementPriorityAttribute.Priority
        public init(_ announcement: String) { text = announcement; priority = .default }
        public init(_ attributedAnnouncement: AttributedString) {
            text = String(attributedAnnouncement.characters)
            priority = attributedAnnouncement.runs.first?[_AccessibilitySpeechAnnouncementPriorityAttribute.self] ?? .default
        }
        /// UIKit's form: the priority is the string's `UIAccessibilitySpeechAttributeAnnouncementPriority`.
        public init(_ attributedAnnouncement: NSAttributedString) {
            text = attributedAnnouncement.string
            let value = attributedAnnouncement.length == 0 ? nil
                : attributedAnnouncement.attribute(NSAttributedString.Key(_AccessibilitySpeechAnnouncementPriorityAttribute.name), at: 0, effectiveRange: nil)
            priority = _AccessibilitySpeechAnnouncementPriorityAttribute.Priority(value) ?? .default
        }
        public func post() {
            switch priority {
            case .high: _AccessibilityNotificationQueue.post(.urgentAnnouncement(text))
            case .default: _AccessibilityNotificationQueue.post(.announce(text))
            case .low: _AccessibilityNotificationQueue.post(.quietAnnouncement(text))
            }
        }
    }

    /// Part of the screen changed; assistive technology reads the layout again.
    public struct LayoutChanged: Sendable {
        public init() {}
        public func post() { _AccessibilityNotificationQueue.post(.layoutChanged) }
    }

    /// A new screen appeared.
    public struct ScreenChanged: Sendable {
        public init() {}
        public func post() { _AccessibilityNotificationQueue.post(.screenChanged) }
    }

    /// A page scrolled; the text says where to (`"Page 2 of 5"`).
    public struct PageScrolled: Sendable {
        package let text: String
        public init(_ text: String) { self.text = text }
        public func post() { _AccessibilityNotificationQueue.post(.announce(text)) }
    }
}

/// The notifications posted since the host last drained them (`Runtime.takeAccessibilityEvents`).
package enum _AccessibilityNotificationQueue {
    @MainActor private static var pending: [AccessibilityEvent] = []

    nonisolated package static func post(_ event: AccessibilityEvent) {
        MainActor.assumeIsolated { pending.append(event) }
    }

    @MainActor package static func take() -> [AccessibilityEvent] {
        defer { pending = [] }
        return pending
    }
}

// MARK: - Speech priority

/// How urgently an announcement is spoken (`text.accessibilitySpeechAnnouncementPriority = .high`).
public enum _AccessibilitySpeechAnnouncementPriorityAttribute: AttributedStringKey {
    public enum Priority: String, Hashable, Codable, Sendable {
        /// Spoken at once, cutting off other speech.
        case high
        /// Spoken at once, but cut off by later speech.
        case `default`
        /// Spoken once other speech ends, unless more is announced first.
        case low

        /// A priority from UIKit's attribute value (`UIAccessibilityPriority`, whose raw values end
        /// in "High", "Default" or "Low"), or from this enum's own.
        init?(_ value: Any?) {
            if let own = value as? Priority { self = own; return }
            guard let raw = (value as? any RawRepresentable)?.rawValue as? String else { return nil }
            if raw.hasSuffix("High") || raw == "high" { self = .high }
            else if raw.hasSuffix("Low") || raw == "low" { self = .low }
            else if raw.hasSuffix("Default") || raw == "default" { self = .default }
            else { return nil }
        }
    }
    public typealias Value = Priority
    public static let name = "UIAccessibilitySpeechAttributeAnnouncementPriority"
}

/// The speech attributes an announcement reads. Key paths name the keys; it is never made.
public struct _AccessibilitySpeechAttributes {
    public typealias AnnouncementPriorityAttribute = _AccessibilitySpeechAnnouncementPriorityAttribute
    public let accessibilitySpeechAnnouncementPriority: AnnouncementPriorityAttribute
}

extension AttributeDynamicLookup {
    public subscript<T: AttributedStringKey>(dynamicMember keyPath: KeyPath<_AccessibilitySpeechAttributes, T>) -> T { self[T.self] }
}
