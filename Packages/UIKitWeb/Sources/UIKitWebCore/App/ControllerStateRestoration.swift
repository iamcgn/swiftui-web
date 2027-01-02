// The older, per-controller state restoration (UIKit before scenes, still there for an app with
// no scene delegate): controllers and views with a `restorationIdentifier` save what they show
// when the app goes to the background, if the app delegate answers yes to
// `application(_:shouldSaveSecureApplicationState:)`, and after a reload the launch puts it
// back, if it answers yes to `application(_:shouldRestoreSecureApplicationState:)`.
//
// As on iOS, a controller's restoration path is the identifiers from the window's root down
// through children and presented controllers, every one of them identified. Saving calls
// `encodeRestorableState(with:)` on each, and on each identified view in its loaded view.
// Restoring finds each controller by its `restorationClass`, else the app delegate's
// `application(_:viewControllerWithRestorationIdentifierPath:coder:)`, else the controller the
// launch already made at the same path, between `willFinishLaunchingWithOptions` and
// `didFinishLaunchingWithOptions`; each found controller then decodes (and its views),
// the delegate hears `didDecodeRestorableStateWith`, and each controller
// `applicationFinishedRestoringState()`.
//
// The state is kept with the page's defaults as property list values: what a coder is given
// that is not a property list value (an archived object) is left out. A scroll view keeps its
// content offset. What is not done: presenting a restored presented controller again, and
// UIStateRestoring objects.
import WebFoundation
#if !os(WASI)
import Foundation
#endif

/// A class that makes a view controller again from its restoration path.
@preconcurrency @MainActor
public protocol UIViewControllerRestoration {
    static func viewController(withRestorationIdentifierPath identifierComponents: [String], coder: NSCoder) -> UIViewController?
}

extension UIApplication {
    /// The app coder's keys UIKit fills in when it saves.
    public static let stateRestorationViewControllerStoryboardKey = "UIStateRestorationViewControllerStoryboard"
    public static let stateRestorationBundleVersionKey = "UIApplicationStateRestorationBundleVersion"
    public static let stateRestorationUserInterfaceIdiomKey = "UIApplicationStateRestorationUserInterfaceIdiom"
    public static let stateRestorationTimestampKey = "UIApplicationStateRestorationTimestamp"
    public static let stateRestorationSystemVersionKey = "UIApplicationStateRestorationSystemVersion"

    /// Asks for more time to restore: restoring here ends when the launch's does.
    public func extendStateRestoration() {}
    public func completeStateRestoration() {}
    /// There is no launch snapshot in a page.
    public func ignoreSnapshotOnNextApplicationLaunch() {}
}

/// A keyed coder of property list values, which the restoration state is kept as.
final class _UIRestorationCoder: NSCoder {
    var values: [String: Any]

    init(values: [String: Any] = [:]) {
        self.values = values
        super.init()
    }

    override var allowsKeyedCoding: Bool { true }
    override func containsValue(forKey key: String) -> Bool { values[key] != nil }

    override func encode(_ object: Any?, forKey key: String) {
        guard let object else { values[key] = nil; return }
        // An archived object has no property list form here; it is left out.
        guard PropertyListSerialization.propertyList(object, isValidFor: .binary) else { return }
        values[key] = object
    }
    override func encodeConditionalObject(_ object: Any?, forKey key: String) { encode(object, forKey: key) }
    override func encode(_ value: Bool, forKey key: String) { values[key] = value }
    override func encode(_ value: Int, forKey key: String) { values[key] = value }
    override func encode(_ value: Double, forKey key: String) { values[key] = value }
    override func encode(_ value: Float, forKey key: String) { values[key] = Double(value) }
    override func encode(_ value: Int32, forKey key: String) { values[key] = Int(value) }
    override func encode(_ value: Int64, forKey key: String) { values[key] = Double(value) }

    override func decodeObject(forKey key: String) -> Any? { values[key] }
    override func decodeBool(forKey key: String) -> Bool { (number(key) ?? 0) != 0 }
    override func decodeInteger(forKey key: String) -> Int { Int(number(key) ?? 0) }
    override func decodeDouble(forKey key: String) -> Double { number(key) ?? 0 }
    override func decodeFloat(forKey key: String) -> Float { Float(number(key) ?? 0) }
    override func decodeInt32(forKey key: String) -> Int32 { Int32(truncatingIfNeeded: Int(number(key) ?? 0)) }
    override func decodeInt64(forKey key: String) -> Int64 { Int64(number(key) ?? 0) }

    /// A stored number, whichever form it came back in.
    private func number(_ key: String) -> Double? {
        switch values[key] {
        case let value as Int: return Double(value)
        case let value as Double: return value
        case let value as Int64: return Double(value)
        case let value as Bool: return value ? 1 : 0
        default: return nil
        }
    }
}

extension UIKitScene {
    /// The defaults key the per-controller state is kept under.
    static let controllerRestorationKey = "UIApplication.restorableControllerState"

    /// The identified controllers from every window's root down, each with its path, parents
    /// before children.
    func restorableControllers() -> [(path: [String], controller: UIViewController)] {
        var found: [(path: [String], controller: UIViewController)] = []
        var seen = Set<ObjectIdentifier>()
        func visit(_ controller: UIViewController, _ parent: [String]) {
            guard let identifier = controller.restorationIdentifier, seen.insert(ObjectIdentifier(controller)).inserted else { return }
            let path = parent + [identifier]
            found.append((path, controller))
            for child in controller.children { visit(child, path) }
            if let presented = controller.presentedViewController, presented.presentingViewController === controller { visit(presented, path) }
        }
        var roots = windows.compactMap(\.rootViewController)
        for root in [delegateWindow?.rootViewController, UIApplication.shared.delegate?.window?.rootViewController].compactMap({ $0 })
        where !roots.contains(where: { $0 === root }) { roots.insert(root, at: 0) }
        for root in roots { visit(root, []) }
        return found
    }

    /// The controller already made at `path`, if any.
    func existingController(at path: [String]) -> UIViewController? {
        // The launch's window may not be shown yet: the delegate's window counts too.
        var candidates = windows.compactMap(\.rootViewController)
        for root in [delegateWindow?.rootViewController, UIApplication.shared.delegate?.window?.rootViewController].compactMap({ $0 })
        where !candidates.contains(where: { $0 === root }) { candidates.insert(root, at: 0) }
        var matched: UIViewController?
        for identifier in path {
            guard let next = candidates.first(where: { $0.restorationIdentifier == identifier }) else { return nil }
            matched = next
            candidates = next.children + (next.presentedViewController.map { [$0] } ?? [])
        }
        return matched
    }

    /// Saves the identified controllers' and views' state, if the app delegate agrees. Called
    /// as the app goes to the background; an app with a scene delegate restores through its
    /// scene instead.
    func saveControllerRestoration() {
        guard sceneDelegate == nil, let delegate = UIApplication.shared.delegate else { return }
        let application = UIApplication.shared
        let appCoder = _UIRestorationCoder()
        appCoder.encode(Double(Date().timeIntervalSince1970), forKey: UIApplication.stateRestorationTimestampKey)
        appCoder.encode(UIScreen.main.traitCollection.userInterfaceIdiom.rawValue, forKey: UIApplication.stateRestorationUserInterfaceIdiomKey)
        guard delegate.application(application, shouldSaveSecureApplicationState: appCoder)
                || delegate.application(application, shouldSaveApplicationState: appCoder) else {
            UserDefaults.standard.removeObject(forKey: Self.controllerRestorationKey)
            return
        }
        delegate.application(application, willEncodeRestorableStateWith: appCoder)
        var entries: [[String: Any]] = []
        for (path, controller) in restorableControllers() {
            let coder = _UIRestorationCoder()
            controller.encodeRestorableState(with: coder)
            var entry: [String: Any] = ["path": path, "state": coder.values]
            if let view = controller.viewIfLoaded {
                var views: [String: Any] = [:]
                Self.encodeViews(in: view, into: &views)
                if !views.isEmpty { entry["views"] = views }
            }
            // The class by its mangled name, which the runtime finds again after a reload.
            if let restorationClass = controller.restorationClass, let name = _mangledTypeName(restorationClass) { entry["class"] = name }
            entries.append(entry)
        }
        let record: [String: Any] = ["app": appCoder.values, "controllers": entries]
        guard PropertyListSerialization.propertyList(record, isValidFor: .binary) else { return }
        UserDefaults.standard.set(record, forKey: Self.controllerRestorationKey)
    }

    /// Each identified view under `view`, by identifier, with what it encoded.
    private static func encodeViews(in view: UIView, into views: inout [String: Any]) {
        for subview in view.subviews {
            if let identifier = subview.restorationIdentifier, views[identifier] == nil {
                let coder = _UIRestorationCoder()
                subview.encodeRestorableState(with: coder)
                views[identifier] = coder.values
            }
            encodeViews(in: subview, into: &views)
        }
    }

    /// The first view under `view` with `identifier`.
    private static func view(withRestorationIdentifier identifier: String, in view: UIView) -> UIView? {
        for subview in view.subviews {
            if subview.restorationIdentifier == identifier { return subview }
            if let found = Self.view(withRestorationIdentifier: identifier, in: subview) { return found }
        }
        return nil
    }

    /// Puts back what `saveControllerRestoration` kept, if the app delegate agrees: called by the
    /// launch between `willFinishLaunchingWithOptions` and `didFinishLaunchingWithOptions`.
    func restoreControllerState() {
        guard let delegate = UIApplication.shared.delegate,
              let record = UserDefaults.standard.dictionary(forKey: Self.controllerRestorationKey),
              let entries = record["controllers"] as? [[String: Any]] else { return }
        let application = UIApplication.shared
        let appCoder = _UIRestorationCoder(values: record["app"] as? [String: Any] ?? [:])
        guard delegate.application(application, shouldRestoreSecureApplicationState: appCoder)
                || delegate.application(application, shouldRestoreApplicationState: appCoder) else { return }
        var restored: [(controller: UIViewController, coder: _UIRestorationCoder, views: [String: Any])] = []
        for entry in entries {
            guard let path = entry["path"] as? [String], !path.isEmpty else { continue }
            let coder = _UIRestorationCoder(values: entry["state"] as? [String: Any] ?? [:])
            let controller: UIViewController?
            if let name = entry["class"] as? String, let type = _typeByName(name) as? any UIViewControllerRestoration.Type {
                // A restoration class decides: nil means the controller is not restored.
                controller = type.viewController(withRestorationIdentifierPath: path, coder: coder)
            } else if let made = delegate.application(application, viewControllerWithRestorationIdentifierPath: path, coder: coder) {
                controller = made
            } else {
                controller = existingController(at: path)
            }
            guard let controller else { continue }
            restored.append((controller, coder, entry["views"] as? [String: Any] ?? [:]))
        }
        for item in restored { item.controller.decodeRestorableState(with: item.coder) }
        for item in restored where !item.views.isEmpty {
            guard let root = item.controller.view else { continue }
            for (identifier, values) in item.views {
                guard let values = values as? [String: Any], let view = Self.view(withRestorationIdentifier: identifier, in: root) else { continue }
                view.decodeRestorableState(with: _UIRestorationCoder(values: values))
            }
        }
        delegate.application(application, didDecodeRestorableStateWith: appCoder)
        for item in restored { item.controller.applicationFinishedRestoringState() }
    }
}
