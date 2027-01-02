// Scenes and the app lifecycle (uk-scenes): one `UIWindowScene` stands for the host's page or
// window; its windows are the scene's. The host's visibility and focus drive the application
// state and the scene's activation state, the delegates' lifecycle callbacks and the
// `UIApplication`/`UIScene` notifications. A scene delegate class registered with
// `UIApplication.sceneDelegateType` (what the scene manifest names in UIKit) is created and
// connected at launch; `UIWindow(windowScene:)` joins the scene. Feedback generators are no-ops:
// a page has no haptics.
import WebFoundation   // and _WebStub's console line
#if !os(WASI)
import Foundation
#endif

/// An object that represents one instance of the app's UI.
@preconcurrency @MainActor
open class UIScene: UIResponder {
    public let session: UISceneSession
    public weak var delegate: (any UISceneDelegate)?
    public internal(set) var activationState: ActivationState = .foregroundActive
    open var title: String = ""
    open var subtitle: String = ""

    public init(session: UISceneSession) {
        self.session = session
        super.init()
    }

    public enum ActivationState: Int, Sendable {
        case unattached = -1, foregroundActive, foregroundInactive, background
    }

    nonisolated public static let didActivateNotification = Notification.Name("UISceneDidActivateNotification")
    nonisolated public static let willDeactivateNotification = Notification.Name("UISceneWillDeactivateNotification")
    nonisolated public static let willEnterForegroundNotification = Notification.Name("UISceneWillEnterForegroundNotification")
    nonisolated public static let didEnterBackgroundNotification = Notification.Name("UISceneDidEnterBackgroundNotification")
    nonisolated public static let didDisconnectNotification = Notification.Name("UISceneDidDisconnectNotification")
    nonisolated public static let willConnectNotification = Notification.Name("UISceneWillConnectNotification")

    /// The options the system hands a scene when it connects.
    public final class ConnectionOptions {
        public let urlContexts: Set<UIOpenURLContext>
        public init(urlContexts: Set<UIOpenURLContext> = []) { self.urlContexts = urlContexts }
    }
}

/// A scene that manages one or more windows.
@preconcurrency @MainActor
open class UIWindowScene: UIScene {
    public var screen: UIScreen { UIScreen.main }
    /// The scene's coordinate space: the screen's, as the page's window fills it (Dime's
    /// scene delegate measures the scene's bounds with it).
    public var coordinateSpace: any UICoordinateSpace { screen.coordinateSpace }
    /// The windows attached to the scene (every window of the host).
    public var windows: [UIWindow] { UIKitScene.shared.windows.filter { $0.windowScene === self } }
    public var keyWindow: UIWindow? { windows.first { $0.isKeyWindow } }
    public var interfaceOrientation: UIInterfaceOrientation { screen.bounds.width > screen.bounds.height ? .landscapeLeft : .portrait }
    public var traitCollection: UITraitCollection { screen.traitCollection }
    public var sizeRestrictions: UISceneSizeRestrictions? { nil }
    /// The scene's geometry now: its orientation.
    public var effectiveGeometry: Geometry { Geometry(interfaceOrientation: interfaceOrientation) }

    /// A window scene's geometry.
    @preconcurrency @MainActor
    public final class Geometry {
        public let interfaceOrientation: UIInterfaceOrientation
        /// Whether the person is resizing the window (a browser window's resize is not reported as one).
        public var isInteractivelyResizing: Bool { false }
        init(interfaceOrientation: UIInterfaceOrientation) { self.interfaceOrientation = interfaceOrientation }
    }

    /// What a scene asks of its geometry; each platform's preferences are a subclass.
    @preconcurrency @MainActor
    open class GeometryPreferences {
        public init() {}

        /// An iPhone or iPad scene's preferences: the orientations it may take.
        @preconcurrency @MainActor
        public final class iOS: GeometryPreferences {
            public var interfaceOrientations: UIInterfaceOrientationMask
            public init(interfaceOrientations: UIInterfaceOrientationMask) {
                self.interfaceOrientations = interfaceOrientations
                super.init()
            }
            public convenience override init() { self.init(interfaceOrientations: .all) }
        }
    }

    /// Asks for new geometry. A page cannot turn its own window, so the request is declined:
    /// the error handler, when given, hears `UISceneError.geometryRequestUnsupported`, as on
    /// an iPhone asked for an orientation it doesn't support (EhPanda's reader asks for portrait).
    public func requestGeometryUpdate(_ geometryPreferences: GeometryPreferences, errorHandler: ((any Error) -> Void)? = nil) {
        errorHandler?(UISceneError(.geometryRequestUnsupported))
    }
}

/// An error a scene reports.
public struct UISceneError: Error, Hashable, Sendable {
    public enum Code: Int, Hashable, Sendable {
        case multipleScenesNotSupported = 0
        case requestDenied = 1
        case geometryRequestUnsupported = 100
        case geometryRequestDenied = 101
    }
    public static let errorDomain = "UISceneErrorDomain"
    public let code: Code
    public init(_ code: Code) { self.code = code }
    public static var multipleScenesNotSupported: Code { .multipleScenesNotSupported }
    public static var requestDenied: Code { .requestDenied }
    public static var geometryRequestUnsupported: Code { .geometryRequestUnsupported }
    public static var geometryRequestDenied: Code { .geometryRequestDenied }
}

/// A scene's session: its role and identity, and what the scene saved to be restored with.
public final class UISceneSession: @unchecked Sendable {
    public let persistentIdentifier: String
    public let role: UISceneSession.Role
    public let configuration: UISceneConfiguration
    /// The activity the scene's delegate last gave to restore the scene with
    /// (`UISceneDelegate.stateRestorationActivity(for:)`), kept with the page's defaults, so a
    /// scene that connects after the page reloads finds it here.
    public internal(set) var stateRestorationActivity: NSUserActivity?
    /// What the app keeps with the session.
    public var userInfo: [String: Any]?

    public init(persistentIdentifier: String = "main", role: Role = .windowApplication, configuration: UISceneConfiguration = UISceneConfiguration(name: "Default Configuration")) {
        self.persistentIdentifier = persistentIdentifier
        self.role = role
        self.configuration = configuration
    }

    public struct Role: Hashable, Sendable, RawRepresentable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let windowApplication = Role(rawValue: "UIWindowSceneSessionRoleApplication")
        public static let windowExternalDisplay = Role(rawValue: "UIWindowSceneSessionRoleExternalDisplay")
    }
}

/// The scene configuration a session connects with: its name, role and delegate class
/// (`application(_:configurationForConnecting:options:)` sets `delegateClass` and the launch
/// connects the scene to an instance of it, decision 0021).
public final class UISceneConfiguration: @unchecked Sendable {
    public let name: String?
    public let role: UISceneSession.Role
    public var delegateClass: AnyClass?
    public var sceneClass: AnyClass?
    public var storyboard: UIStoryboard?
    public init(name: String?, sessionRole: UISceneSession.Role = .windowApplication) {
        self.name = name
        self.role = sessionRole
    }
}

/// What the app delegate answers for a remote notification it was given to fetch for.
public enum UIBackgroundFetchResult: UInt, Sendable {
    case newData = 0
    case noData = 1
    case failed = 2
}

/// A URL the scene opened with.
public final class UIOpenURLContext: Hashable, @unchecked Sendable {
    public let url: URL
    public init(url: URL) { self.url = url }
    public static func == (lhs: UIOpenURLContext, rhs: UIOpenURLContext) -> Bool { lhs.url == rhs.url }
    public func hash(into hasher: inout Hasher) { hasher.combine(url) }
}

public struct UISceneSizeRestrictions: Sendable {
    public var minimumSize = CGSize.zero
    public var maximumSize = CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
}

/// The scene delegate's callbacks (every one optional).
@preconcurrency @MainActor
public protocol UISceneDelegate: AnyObject {
    #if !canImport(ObjectiveC)
    /// Without an Objective-C runtime the launch cannot instantiate the delegate class from its
    /// metatype otherwise; with one it does through `NSObject`'s initializer, as UIKit does, so
    /// a delegate may be a non-final `NSObject` subclass (IceCubes' `SceneDelegate`).
    init()
    #endif
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions)
    func sceneDidDisconnect(_ scene: UIScene)
    func sceneDidBecomeActive(_ scene: UIScene)
    func sceneWillResignActive(_ scene: UIScene)
    func sceneWillEnterForeground(_ scene: UIScene)
    func sceneDidEnterBackground(_ scene: UIScene)
    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>)
    /// The activity to restore the scene with, asked when the scene goes to the background.
    func stateRestorationActivity(for scene: UIScene) -> NSUserActivity?
    /// The scene connected with a saved activity: the app restores what it was showing.
    func scene(_ scene: UIScene, restoreInteractionStateWith stateRestorationActivity: NSUserActivity)
}

extension UISceneDelegate {
    public func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {}
    public func sceneDidDisconnect(_ scene: UIScene) {}
    public func sceneDidBecomeActive(_ scene: UIScene) {}
    public func sceneWillResignActive(_ scene: UIScene) {}
    public func sceneWillEnterForeground(_ scene: UIScene) {}
    public func sceneDidEnterBackground(_ scene: UIScene) {}
    public func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {}
    public func stateRestorationActivity(for scene: UIScene) -> NSUserActivity? { nil }
    public func scene(_ scene: UIScene, restoreInteractionStateWith stateRestorationActivity: NSUserActivity) {}
}

/// A window scene's delegate keeps the scene's window (optional, as UIKit's: a delegate that
/// declares none keeps it on the scene, decision 0021).
@preconcurrency @MainActor
public protocol UIWindowSceneDelegate: UISceneDelegate {
    var window: UIWindow? { get set }
}

extension UIWindowSceneDelegate {
    public var window: UIWindow? {
        get { UIKitScene.shared.sceneDelegateWindow }
        set { UIKitScene.shared.sceneDelegateWindow = newValue }
    }
}

/// A delegate that is both the app's and a window scene's (Mlem's `AppDelegate`) keeps one window
/// for both roles, so neither protocol's default is ambiguous: the scene's, read by the app role
/// too (as UIKit's, where such a delegate declares one `window` property).
extension UIWindowSceneDelegate where Self: UIApplicationDelegate {
    public var window: UIWindow? {
        get { UIKitScene.shared.sceneDelegateWindow ?? UIKitScene.shared.delegateWindow }
        set { UIKitScene.shared.sceneDelegateWindow = newValue; UIKitScene.shared.delegateWindow = newValue }
    }
}

extension UIApplication {
    nonisolated public static let didFinishLaunchingNotification = Notification.Name("UIApplicationDidFinishLaunchingNotification")
    nonisolated public static let didBecomeActiveNotification = Notification.Name("UIApplicationDidBecomeActiveNotification")
    nonisolated public static let willResignActiveNotification = Notification.Name("UIApplicationWillResignActiveNotification")
    nonisolated public static let didEnterBackgroundNotification = Notification.Name("UIApplicationDidEnterBackgroundNotification")
    nonisolated public static let willEnterForegroundNotification = Notification.Name("UIApplicationWillEnterForegroundNotification")
    nonisolated public static let willTerminateNotification = Notification.Name("UIApplicationWillTerminateNotification")
    nonisolated public static let didReceiveMemoryWarningNotification = Notification.Name("UIApplicationDidReceiveMemoryWarningNotification")
    /// Posted when the device unlocks or locks and files under data protection open or close;
    /// a page has no lock, so its data is always available and neither is posted.
    nonisolated public static let protectedDataDidBecomeAvailableNotification = Notification.Name("UIApplicationProtectedDataDidBecomeAvailable")
    nonisolated public static let protectedDataWillBecomeUnavailableNotification = Notification.Name("UIApplicationProtectedDataWillBecomeUnavailable")
    /// Posted at midnight and when the clock or time zone changes; the page posts none.
    nonisolated public static let significantTimeChangeNotification = Notification.Name("UIApplicationSignificantTimeChangeNotification")

    /// The scenes connected to the app: the host's one window scene.
    /// The page's window scene and the scenes a hosting scene delegate connected.
    public var connectedScenes: Set<UIScene> { Set([UIKitScene.shared.windowScene] + UIKitScene.shared.hostedScenes.map(\.scene)) }
    public var openSessions: Set<UISceneSession> { Set(connectedScenes.map(\.session)) }
    public var supportsMultipleScenes: Bool { false }

    /// The scene delegate class the app's scene manifest would name: set it before launch (in
    /// `main` or the app delegate's `willFinishLaunching`); the launch connects the scene to it.
    public var sceneDelegateType: (any UISceneDelegate.Type)? {
        get { UIKitScene.shared.sceneDelegateType }
        set { UIKitScene.shared.sceneDelegateType = newValue }
    }

    /// The configuration for a connecting scene (`application(_:configurationForConnecting:options:)`'s answer, kept for API compatibility).
    public func requestSceneSessionActivation(_ session: UISceneSession?, userActivity: Any?, options: Any?, errorHandler: ((Error) -> Void)? = nil) {}
    public func requestSceneSessionDestruction(_ session: UISceneSession, options: Any?, errorHandler: ((Error) -> Void)? = nil) {}
}

// A scene is Hashable by identity through its root (UIResponderBase, or NSObject with the
// Objective-C runtime).

extension UISceneSession: Hashable {
    public static func == (lhs: UISceneSession, rhs: UISceneSession) -> Bool { lhs === rhs }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

extension UIKitScene {
    /// The launch sequence with a delegate the caller made (a SwiftUI app's
    /// `@UIApplicationDelegateAdaptor`; `main()` makes its own): the launch callbacks and
    /// notification, the delegate's window shown, then the scene: the delegate's
    /// `configurationForConnecting` names the scene delegate class (`delegateClass`), else the
    /// registered `sceneDelegateType`; with one, the scene connects and activates through it,
    /// without one the app becomes active directly.
    public func launchApplication(delegate: any UIApplicationDelegate, launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) {
        let application = UIApplication.shared
        application.delegate = delegate
        _ = delegate.application(application, willFinishLaunchingWithOptions: launchOptions)
        // The per-controller state comes back between the two launch callbacks, as on iOS.
        if sceneDelegateType == nil { restoreControllerState() }
        _ = delegate.application(application, didFinishLaunchingWithOptions: launchOptions)
        NotificationCenter.default.post(name: UIApplication.didFinishLaunchingNotification, object: application)
        // The main menu (Containers/MenuBuilder.swift): the delegate's `buildMenu(with:)` runs once the app is up.
        UIMenuSystem.main.setNeedsRebuild()
        if let window = delegate.window, !windows.contains(where: { $0 === window }) {
            window.makeKeyAndVisible()
        }
        let contexts: Set<UIOpenURLContext> = lastOpenedURL.flatMap { URL(string: $0) }.map { [UIOpenURLContext(url: $0)] } ?? []
        let configuration = delegate.application(application, configurationForConnecting: windowScene.session, options: UIScene.ConnectionOptions(urlContexts: contexts))
        if let named = configuration.delegateClass as? any UISceneDelegate.Type {
            sceneDelegateType = named
        } else if sceneDelegateType == nil, let named = Self.manifestSceneDelegate(configuration: configuration.name, appDelegate: delegate) {
            sceneDelegateType = named
        }
        if sceneDelegateType != nil {
            connectWindowScene()
        } else {
            delegate.applicationDidBecomeActive(application)
            NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: application)
        }
        if windows.isEmpty {
            // On a device the screen would stay black too; a page says where the launch stopped.
            _WebStub.log("SwiftUI Web: the app launched and made no window visible (app delegate \(String(reflecting: Swift.type(of: delegate))), scene delegate \(sceneDelegateType.map { String(reflecting: $0) } ?? "none"))")
        }
    }

    /// The scene delegate class the app's Info.plist names for its window scenes
    /// (`UIApplicationSceneManifest`'s configuration called `name`, else its first), as UIKit
    /// finds it when `configurationForConnecting` gives no class: SwiftUITodo's
    /// `$(PRODUCT_MODULE_NAME).SceneDelegate`. A class the name doesn't find in its module is
    /// looked for in the app delegate's, since a web build can name the app's module otherwise.
    static func manifestSceneDelegate(configuration name: String?, appDelegate: AnyObject) -> (any UISceneDelegate.Type)? {
        guard let manifest = Bundle.main.object(forInfoDictionaryKey: "UIApplicationSceneManifest") as? [String: Any],
              let roles = manifest["UISceneConfigurations"] as? [String: Any],
              let entries = roles[UISceneSession.Role.windowApplication.rawValue] as? [[String: Any]] else { return nil }
        let entry = entries.first { $0["UISceneConfigurationName"] as? String == name } ?? entries.first
        guard let className = entry?["UISceneDelegateClassName"] as? String, !className.isEmpty else { return nil }
        let module = String(reflecting: type(of: appDelegate)).split(separator: ".").first.map(String.init)
        let local = className.split(separator: ".").last.map(String.init) ?? className
        // Swift's own type metadata knows "Module.Class" with or without the Objective-C runtime.
        for candidate in [className, module.map { "\($0).\(local)" }].compactMap({ $0 }) {
            if let type = _typeByName(candidate) as? any UISceneDelegate.Type { return type }
        }
        // UIKit would stop here; a page says why its window stays empty.
        _WebStub.log("SwiftUI Web: the scene manifest names \(className), and no scene delegate type answers to it\(module.map { " or to \($0).\(local)" } ?? ""): the app gets no window scene delegate")
        return nil
    }

    /// A new instance of the scene delegate class: through `NSObject`'s initializer with the
    /// Objective-C runtime (UIKit's scene delegates are `NSObject`s), else the protocol's `init()`.
    static func makeSceneDelegate(_ type: any UISceneDelegate.Type) -> (any UISceneDelegate)? {
        #if canImport(ObjectiveC)
        return (type as? NSObject.Type)?.init() as? any UISceneDelegate
        #else
        return type.init()
        #endif
    }

    /// Connects the scene to the registered delegate class (the launch sequence), with the
    /// URL the page opened with when there is one.
    public func connectWindowScene() {
        let scene = windowScene
        guard sceneDelegate == nil, let type = sceneDelegateType else { return }
        guard let delegate = Self.makeSceneDelegate(type) else {
            _WebStub.log("SwiftUI Web: the scene delegate class \(String(reflecting: type)) could not be made: the app gets no window scene delegate")
            return
        }
        sceneDelegate = delegate
        scene.delegate = delegate
        let contexts: Set<UIOpenURLContext> = lastOpenedURL.flatMap { URL(string: $0) }.map { [UIOpenURLContext(url: $0)] } ?? []
        // What the scene saved before the page last went away (App/StateRestoration.swift).
        if scene.session.stateRestorationActivity == nil {
            scene.session.stateRestorationActivity = Self.savedRestorationActivity(for: scene.session)
        }
        NotificationCenter.default.post(name: UIScene.willConnectNotification, object: scene)
        delegate.scene(scene, willConnectTo: scene.session, options: UIScene.ConnectionOptions(urlContexts: contexts))
        if let activity = scene.session.stateRestorationActivity {
            delegate.scene(scene, restoreInteractionStateWith: activity)
        }
        if let windowed = delegate as? any UIWindowSceneDelegate, let window = windowed.window, !windows.contains(where: { $0 === window }) {
            window.makeKeyAndVisible()
        }
        if hostIsVisible && hostIsFocused { activateScene() }
    }

    /// A new instance of a scene delegate class, as the launch makes one (SwiftUI's hosting
    /// scene delegates are made this way when their scene is activated).
    public static func _makeSceneDelegate(_ type: any UISceneDelegate.Type) -> (any UISceneDelegate)? {
        makeSceneDelegate(type)
    }

    /// Connects a scene that another framework shows (a SwiftUI window a hosting scene delegate's
    /// request opened) to its delegate: `willConnectTo`, then into the foreground, and active
    /// when the host is. The scene is among the application's connected scenes until
    /// `disconnectHostedScene`. The scene holds the delegate while it is connected.
    public func connectHostedScene(_ scene: UIWindowScene, delegate: any UISceneDelegate) {
        scene.delegate = delegate
        hostedScenes.append((scene, delegate))
        NotificationCenter.default.post(name: UIScene.willConnectNotification, object: scene)
        delegate.scene(scene, willConnectTo: scene.session, options: UIScene.ConnectionOptions())
        scene.activationState = .foregroundInactive
        delegate.sceneWillEnterForeground(scene)
        NotificationCenter.default.post(name: UIScene.willEnterForegroundNotification, object: scene)
        guard hostIsVisible && hostIsFocused else { return }
        scene.activationState = .foregroundActive
        delegate.sceneDidBecomeActive(scene)
        NotificationCenter.default.post(name: UIScene.didActivateNotification, object: scene)
    }

    /// The scene's window closed: it resigns, goes to the background and disconnects.
    public func disconnectHostedScene(_ scene: UIWindowScene) {
        guard let index = hostedScenes.firstIndex(where: { $0.scene === scene }) else { return }
        let delegate = hostedScenes[index].delegate
        if scene.activationState == .foregroundActive {
            delegate.sceneWillResignActive(scene)
            NotificationCenter.default.post(name: UIScene.willDeactivateNotification, object: scene)
        }
        scene.activationState = .background
        delegate.sceneDidEnterBackground(scene)
        NotificationCenter.default.post(name: UIScene.didEnterBackgroundNotification, object: scene)
        scene.activationState = .unattached
        delegate.sceneDidDisconnect(scene)
        NotificationCenter.default.post(name: UIScene.didDisconnectNotification, object: scene)
        hostedScenes.remove(at: index)
        scene.delegate = nil
    }

    /// Disconnects the scene from its delegate (tests; a host closing).
    public func disconnectWindowScene() {
        guard let delegate = sceneDelegate else { return }
        delegate.sceneDidDisconnect(windowScene)
        NotificationCenter.default.post(name: UIScene.didDisconnectNotification, object: windowScene)
        sceneDelegate = nil
        windowScene.delegate = nil
    }

    /// Reports the host's state: the application state, the scene's activation state, the
    /// delegates and the notifications follow (`hostIsVisible`, `hostIsFocused`).
    func applyLifecycle(from previous: (visible: Bool, focused: Bool)) {
        let application = UIApplication.shared
        let wasActive = previous.visible && previous.focused, isActive = hostIsVisible && hostIsFocused
        if previous.visible && !hostIsVisible {
            if wasActive { deactivateScene() }
            application.applicationState = .background
            windowScene.activationState = .background
            sceneDelegate?.sceneDidEnterBackground(windowScene)
            NotificationCenter.default.post(name: UIScene.didEnterBackgroundNotification, object: windowScene)
            saveStateRestorationActivity()
            application.delegate?.applicationDidEnterBackground(application)
            NotificationCenter.default.post(name: UIApplication.didEnterBackgroundNotification, object: application)
            saveControllerRestoration()
            return
        }
        if !previous.visible && hostIsVisible {
            application.delegate?.applicationWillEnterForeground(application)
            NotificationCenter.default.post(name: UIApplication.willEnterForegroundNotification, object: application)
            sceneDelegate?.sceneWillEnterForeground(windowScene)
            NotificationCenter.default.post(name: UIScene.willEnterForegroundNotification, object: windowScene)
            application.applicationState = .inactive
            windowScene.activationState = .foregroundInactive
        }
        if !wasActive && isActive { activateScene() }
        if wasActive && !isActive && hostIsVisible { deactivateScene() }
    }

    private func activateScene() {
        let application = UIApplication.shared
        application.applicationState = .active
        windowScene.activationState = .foregroundActive
        sceneDelegate?.sceneDidBecomeActive(windowScene)
        NotificationCenter.default.post(name: UIScene.didActivateNotification, object: windowScene)
        // The hosted scenes' windows are the host's too: they become active with it.
        for (scene, delegate) in hostedScenes where scene.activationState == .foregroundInactive {
            scene.activationState = .foregroundActive
            delegate.sceneDidBecomeActive(scene)
            NotificationCenter.default.post(name: UIScene.didActivateNotification, object: scene)
        }
        application.delegate?.applicationDidBecomeActive(application)
        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: application)
    }

    private func deactivateScene() {
        let application = UIApplication.shared
        sceneDelegate?.sceneWillResignActive(windowScene)
        NotificationCenter.default.post(name: UIScene.willDeactivateNotification, object: windowScene)
        for (scene, delegate) in hostedScenes where scene.activationState == .foregroundActive {
            delegate.sceneWillResignActive(scene)
            NotificationCenter.default.post(name: UIScene.willDeactivateNotification, object: scene)
            scene.activationState = .foregroundInactive
        }
        application.delegate?.applicationWillResignActive(application)
        NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: application)
        application.applicationState = .inactive
        windowScene.activationState = .foregroundInactive
    }
}

// MARK: - Feedback generators
// The one motor a page can drive is the browser's vibration call (`navigator.vibrate`, Chrome on
// Android phones; never a desktop or Safari): the host installs `_vibrate` where it has one, and
// each feedback buzzes a short pattern, modelled on the Taptic Engine's as SwiftUI's
// sensoryFeedback is here (one tap, two for success and warning, three for error), not measured.
// `@preconcurrency`, as Apple's UIKit reaches a Swift 6 toolchain: a Swift 5 mode app makes
// and fires one from a nonisolated helper (EnvironmentOverrides' `Haptic`, decision 0021).

@preconcurrency @MainActor
open class UIFeedbackGenerator {
    /// The host's motor, given on and off times in milliseconds (starting with on); nil, or a
    /// closure that does nothing, where the device has none.
    nonisolated(unsafe) public static var _vibrate: ((_ pattern: [Int]) -> Void)?

    /// A tap's length: 10 ms plus 20 for each unit of strength, as CoreHaptics' transient events.
    nonisolated static func _tap(_ strength: Double) -> Int { 10 + Int((20 * min(max(strength, 0), 1)).rounded()) }

    public init() {}
    public init(view: UIView) {}
    open func prepare() {}

    func buzz(_ pattern: [Int]) { Self._vibrate?(pattern) }
}

@preconcurrency @MainActor
open class UIImpactFeedbackGenerator: UIFeedbackGenerator {
    public enum FeedbackStyle: Int, Sendable { case light, medium, heavy, soft, rigid }
    public let style: FeedbackStyle
    public init(style: FeedbackStyle = .medium) { self.style = style; super.init() }
    public init(style: FeedbackStyle, view: UIView) { self.style = style; super.init(view: view) }
    open func impactOccurred() { impactOccurred(intensity: 1) }
    open func impactOccurred(intensity: CGFloat) {
        let strength: Double
        switch style {
        case .light: strength = 0.4
        case .medium: strength = 0.7
        case .heavy, .rigid: strength = 1
        case .soft: strength = 0.5
        }
        buzz([Self._tap(strength * Double(intensity))])
    }
    open func impactOccurred(at location: CGPoint) { impactOccurred() }
    open func impactOccurred(intensity: CGFloat, at location: CGPoint) { impactOccurred(intensity: intensity) }
}

@preconcurrency @MainActor
open class UISelectionFeedbackGenerator: UIFeedbackGenerator {
    open func selectionChanged() { buzz([Self._tap(0.2)]) }
    open func selectionChanged(at location: CGPoint) { selectionChanged() }
}

@preconcurrency @MainActor
open class UINotificationFeedbackGenerator: UIFeedbackGenerator {
    public enum FeedbackType: Int, Sendable { case success, warning, error }
    open func notificationOccurred(_ type: FeedbackType) {
        switch type {
        case .success: buzz([Self._tap(0.5), 80, Self._tap(0.8)])
        case .warning: buzz([Self._tap(0.8), 100, Self._tap(0.5)])
        case .error: buzz([Self._tap(0.7), 60, Self._tap(0.7), 60, Self._tap(1)])
        }
    }
    open func notificationOccurred(_ type: FeedbackType, at location: CGPoint) { notificationOccurred(type) }
}
