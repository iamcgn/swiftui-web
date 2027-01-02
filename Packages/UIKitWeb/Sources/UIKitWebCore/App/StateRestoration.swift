// Scene state restoration (Docs/support.json, UIApplication and scenes): when the page's scene
// goes to the background (the tab hidden, or the page going away), its delegate is asked for
// `stateRestorationActivity(for:)`, and the activity is kept with the page's defaults. The next
// time the scene connects, after a reload, the session's `stateRestorationActivity` holds it
// during `scene(_:willConnectTo:options:)`, and `scene(_:restoreInteractionStateWith:)` hears
// it, as UIKit does after a relaunch. An activity is kept as property list values, as UIKit
// keeps it: its type, title, web page URL and identifiers, and the `userInfo` entries with
// string keys and property list values (others are left out). A delegate that answers nil
// clears what was kept.
import WebFoundation
#if !os(WASI)
import Foundation
#endif

extension UIKitScene {
    /// The defaults key a session's activity is kept under.
    static func restorationKey(for session: UISceneSession) -> String {
        "UISceneSession.stateRestorationActivity.\(session.persistentIdentifier)"
    }

    /// Asks the scene's delegate for the activity to restore with and keeps it.
    func saveStateRestorationActivity() {
        guard let delegate = sceneDelegate else { return }
        let session = windowScene.session
        let key = Self.restorationKey(for: session)
        guard let activity = delegate.stateRestorationActivity(for: windowScene) else {
            session.stateRestorationActivity = nil
            UserDefaults.standard.removeObject(forKey: key)
            return
        }
        session.stateRestorationActivity = activity
        var record: [String: Any] = ["activityType": activity.activityType]
        if let title = activity.title { record["title"] = title }
        if let url = activity.webpageURL { record["webpageURL"] = url.absoluteString }
        if let identifier = activity.persistentIdentifier { record["persistentIdentifier"] = identifier }
        if let identifier = activity.targetContentIdentifier { record["targetContentIdentifier"] = identifier }
        var info: [String: Any] = [:]
        for (key, value) in activity.userInfo ?? [:] {
            guard let key = key as? String, PropertyListSerialization.propertyList(value, isValidFor: .binary) else { continue }
            info[key] = value
        }
        if !info.isEmpty { record["userInfo"] = info }
        UserDefaults.standard.set(record, forKey: key)
    }

    /// The activity kept for the session, if the scene saved one.
    static func savedRestorationActivity(for session: UISceneSession) -> NSUserActivity? {
        guard let record = UserDefaults.standard.dictionary(forKey: restorationKey(for: session)),
              let type = record["activityType"] as? String else { return nil }
        let activity = NSUserActivity(activityType: type)
        activity.title = record["title"] as? String
        activity.webpageURL = (record["webpageURL"] as? String).flatMap { URL(string: $0) }
        activity.persistentIdentifier = record["persistentIdentifier"] as? String
        activity.targetContentIdentifier = record["targetContentIdentifier"] as? String
        if let info = record["userInfo"] as? [String: Any] {
            var entries: [AnyHashable: Any] = [:]
            for (key, value) in info { entries[key] = value }
            activity.userInfo = entries
        }
        return activity
    }
}
