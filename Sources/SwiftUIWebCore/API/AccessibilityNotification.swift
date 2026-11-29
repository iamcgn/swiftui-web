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
    /// Speaks a string (`AccessibilityNotification.Announcement("Saved").post()`).
    public struct Announcement: Sendable {
        package let text: String
        public init(_ announcement: String) { text = announcement }
        public init(_ attributedAnnouncement: AttributedString) { text = String(attributedAnnouncement.characters) }
        public func post() { _AccessibilityNotificationQueue.post(.announce(text)) }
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
