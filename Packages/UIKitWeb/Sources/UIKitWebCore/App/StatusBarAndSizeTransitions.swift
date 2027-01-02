// The status bar and size transitions (Docs/elements/UIKit/UIViewController.md). A page has no
// status bar: its styles and the scene's status bar manager answer for the strip above the
// safe area, which is what an app positions content against. A window resize is a size
// transition: the root controller hears `viewWillTransition(to:with:)` before the new size is
// laid out, and the coordinator runs the app's alongside blocks and completions after.

import WebFoundation

#if canImport(ObjectiveC)
/// The status bar's look.
@objc public enum UIStatusBarStyle: Int, Sendable {
    case `default` = 0, lightContent = 1, darkContent = 3
}
/// How the status bar animates showing or hiding.
@objc public enum UIStatusBarAnimation: Int, Sendable {
    case none = 0, fade, slide
}
#else
/// The status bar's look.
public enum UIStatusBarStyle: Int, Sendable {
    case `default` = 0, lightContent = 1, darkContent = 3
}
/// How the status bar animates showing or hiding.
public enum UIStatusBarAnimation: Int, Sendable {
    case none = 0, fade, slide
}
#endif

/// The scene's status bar: the strip above the safe area (empty on a page with no inset).
@preconcurrency @MainActor
public final class UIStatusBarManager {
    unowned let scene: UIWindowScene
    init(scene: UIWindowScene) { self.scene = scene }
    public var statusBarFrame: CGRect {
        CGRect(x: 0, y: 0, width: scene.screen.bounds.width, height: scene.screen.safeAreaInsets.top)
    }
    public var statusBarStyle: UIStatusBarStyle { .default }
    public var isStatusBarHidden: Bool { statusBarFrame.height == 0 }
}

extension UIWindowScene {
    /// The scene's status bar manager.
    public var statusBarManager: UIStatusBarManager? {
        if let manager = _statusBarManagers[ObjectIdentifier(self)] { return manager }
        let manager = UIStatusBarManager(scene: self)
        _statusBarManagers[ObjectIdentifier(self)] = manager
        return manager
    }
}

@MainActor private var _statusBarManagers: [ObjectIdentifier: UIStatusBarManager] = [:]

// MARK: Size transitions

/// What a coordinator tells the blocks it runs about the transition.
@preconcurrency @MainActor
public protocol UIViewControllerTransitionCoordinatorContext: AnyObject {
    var isAnimated: Bool { get }
    var presentationStyle: UIModalPresentationStyle { get }
    var initiallyInteractive: Bool { get }
    var isInterruptible: Bool { get }
    var isInteractive: Bool { get }
    var isCancelled: Bool { get }
    var transitionDuration: TimeInterval { get }
    var percentComplete: CGFloat { get }
    var completionVelocity: CGFloat { get }
    var targetTransform: CGAffineTransform { get }
    var containerView: UIView { get }
    func viewController(forKey key: UITransitionContextViewControllerKey) -> UIViewController?
    func view(forKey key: UITransitionContextViewKey) -> UIView?
}

/// Runs work alongside a transition and after it.
@preconcurrency @MainActor
public protocol UIViewControllerTransitionCoordinator: UIViewControllerTransitionCoordinatorContext {
    @discardableResult
    func animate(alongsideTransition animation: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?,
                 completion: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?) -> Bool
    @discardableResult
    func animateAlongsideTransition(in view: UIView?,
                                    animation: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?,
                                    completion: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?) -> Bool
    func notifyWhenInteractionChanges(_ handler: @escaping (any UIViewControllerTransitionCoordinatorContext) -> Void)
}

/// A window resize as a size transition, never interactive or cancelled. The scene makes one per
/// resize (`UIKitScene.layout(in:)`). A rotation, where the screen turns between wider and
/// taller, animates for `rotationDuration` as an iPhone's does: the new layout, the trait change
/// and the alongside blocks run in one animation, and the completions when it ends. The
/// direction of the turn isn't known on a page, so `targetTransform` turns a quarter clockwise
/// into landscape (UIDevice reports `.landscapeLeft`) and back the other way. Any other resize
/// (a browser window dragged wider) follows the window at once, not animated.
@preconcurrency @MainActor
final class _UISizeTransitionCoordinator: UIViewControllerTransitionCoordinator {
    /// The coordinator of the resize under way (`UIViewController.transitionCoordinator`).
    static var current: _UISizeTransitionCoordinator?

    let containerView: UIView
    private var alongside: [(any UIViewControllerTransitionCoordinatorContext) -> Void] = []
    private var completions: [(any UIViewControllerTransitionCoordinatorContext) -> Void] = []

    /// How long a rotation's size transition lasts, as on an iPhone.
    static let rotationDuration: TimeInterval = 0.3

    let transitionDuration: TimeInterval
    let targetTransform: CGAffineTransform

    init(containerView: UIView, duration: TimeInterval = 0, targetTransform: CGAffineTransform = .identity) {
        self.containerView = containerView
        self.transitionDuration = duration
        self.targetTransform = targetTransform
    }

    var isAnimated: Bool { transitionDuration > 0 }
    var presentationStyle: UIModalPresentationStyle { .none }
    var initiallyInteractive: Bool { false }
    var isInterruptible: Bool { false }
    var isInteractive: Bool { false }
    var isCancelled: Bool { false }
    var percentComplete: CGFloat { 0 }
    var completionVelocity: CGFloat { 1 }
    func viewController(forKey key: UITransitionContextViewControllerKey) -> UIViewController? { nil }
    func view(forKey key: UITransitionContextViewKey) -> UIView? { nil }

    @discardableResult
    func animate(alongsideTransition animation: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?,
                 completion: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?) -> Bool {
        if let animation { alongside.append(animation) }
        if let completion { completions.append(completion) }
        return true
    }

    @discardableResult
    func animateAlongsideTransition(in view: UIView?,
                                    animation: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?,
                                    completion: ((any UIViewControllerTransitionCoordinatorContext) -> Void)?) -> Bool {
        animate(alongsideTransition: animation, completion: completion)
    }

    func notifyWhenInteractionChanges(_ handler: @escaping (any UIViewControllerTransitionCoordinatorContext) -> Void) {}

    /// The new size is set: the alongside blocks run (each may add more).
    func runAlongside() {
        Self.current = self
        defer { Self.current = nil }
        while !alongside.isEmpty {
            let blocks = alongside
            alongside = []
            for block in blocks { block(self) }
        }
    }

    /// The transition is over: the completions run.
    func runCompletions() {
        Self.current = self
        defer { Self.current = nil }
        let blocks = completions
        completions = []
        for block in blocks { block(self) }
    }

    /// The alongside blocks, then the completions, for a transition that isn't animated.
    func finish() {
        runAlongside()
        runCompletions()
    }
}
