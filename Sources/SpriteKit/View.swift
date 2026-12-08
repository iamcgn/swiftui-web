// SpriteKit's scene, its view and SpriteView. The view maps the scene's y-up space into its
// bounds by the scene's scale mode (and camera), paints the nodes back to front by zPosition,
// and each frame while it's in a window calls the scene's update methods and steps its actions,
// repainting when something changed. Touches go to the frontmost node under them that takes
// user interaction, or to the scene. Transitions present the new scene at once.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import SwiftUI
import UIKit

/// How a scene is fitted into a view whose size differs from it.
public enum SKSceneScaleMode: Int, Sendable { case fill = 0, aspectFill, aspectFit, resizeFill }

/// Methods a scene's delegate implements to take part in its frame.
@preconcurrency @MainActor
public protocol SKSceneDelegate: AnyObject {
    func update(_ currentTime: TimeInterval, for scene: SKScene)
    func didEvaluateActions(for scene: SKScene)
    func didSimulatePhysics(for scene: SKScene)
    func didApplyConstraints(for scene: SKScene)
    func didFinishUpdate(for scene: SKScene)
}

extension SKSceneDelegate {
    public func update(_ currentTime: TimeInterval, for scene: SKScene) {}
    public func didEvaluateActions(for scene: SKScene) {}
    public func didSimulatePhysics(for scene: SKScene) {}
    public func didApplyConstraints(for scene: SKScene) {}
    public func didFinishUpdate(for scene: SKScene) {}
}

/// The root node of the content an SKView shows.
@preconcurrency @MainActor
open class SKScene: SKEffectNode {
    public init(size: CGSize) {
        self.size = size
        super.init()
        isUserInteractionEnabled = true
        sceneDidLoad()
    }

    public override init() {
        size = CGSize(width: 1, height: 1)
        super.init()
        isUserInteractionEnabled = true
        sceneDidLoad()
    }

    public required init?(coder aDecoder: NSCoder) {
        size = CGSize(width: 1, height: 1)
        super.init(coder: aDecoder)
        isUserInteractionEnabled = true
    }

    open var size: CGSize {
        didSet {
            guard size != oldValue else { return }
            _SpriteGeneration.touch()
            didChangeSize(oldValue)
        }
    }
    open var scaleMode: SKSceneScaleMode = .fill { didSet { view?.sceneLayoutChanged() } }
    /// The point in the view's rectangle (0...1 each way) where the scene's origin sits.
    open var anchorPoint: CGPoint = .zero { didSet { _SpriteGeneration.touch() } }
    open var backgroundColor = UIColor(red: 0.15, green: 0.15, blue: 0.15, alpha: 1) { didSet { _SpriteGeneration.touch() } }
    open var camera: SKCameraNode? { didSet { _SpriteGeneration.touch() } }
    open weak var delegate: (any SKSceneDelegate)?
    open var listener: SKNode?
    public internal(set) weak var view: SKView?

    open func sceneDidLoad() {}
    open func didMove(to view: SKView) {}
    open func willMove(from view: SKView) {}
    open func didChangeSize(_ oldSize: CGSize) {}
    open func update(_ currentTime: TimeInterval) {}
    open func didEvaluateActions() {}
    open func didSimulatePhysics() {}
    open func didApplyConstraints() {}
    open func didFinishUpdate() {}

    open override var frame: CGRect {
        CGRect(x: -anchorPoint.x * size.width, y: -anchorPoint.y * size.height, width: size.width, height: size.height)
    }

    /// A point in the view's space, in the scene's.
    open func convertPoint(fromView point: CGPoint) -> CGPoint {
        guard let view else { return point }
        return point.applying(view.sceneToView(self).inverted())
    }

    /// A point in the scene's space, in the view's.
    open func convertPoint(toView point: CGPoint) -> CGPoint {
        guard let view else { return point }
        return point.applying(view.sceneToView(self))
    }

    /// One frame: the update methods around the actions, as SpriteKit runs them.
    func runFrame(at time: TimeInterval, dt: Double) {
        update(time)
        delegate?.update(time, for: self)
        stepActions(dt)
        didEvaluateActions()
        delegate?.didEvaluateActions(for: self)
        didSimulatePhysics()
        delegate?.didSimulatePhysics(for: self)
        didApplyConstraints()
        delegate?.didApplyConstraints(for: self)
        didFinishUpdate()
        delegate?.didFinishUpdate(for: self)
    }
}

// MARK: - Transitions

public enum SKTransitionDirection: Int, Sendable { case up = 0, down, right, left }

/// How one scene replaces another (at once here).
@preconcurrency @MainActor
open class SKTransition {
    public let duration: TimeInterval
    open var pausesIncomingScene = true
    open var pausesOutgoingScene = true

    init(duration: TimeInterval) { self.duration = duration }

    public static func crossFade(withDuration sec: TimeInterval) -> SKTransition { SKTransition(duration: sec) }
    public static func fade(withDuration sec: TimeInterval) -> SKTransition { SKTransition(duration: sec) }
    public static func fade(with color: UIColor, duration sec: TimeInterval) -> SKTransition { SKTransition(duration: sec) }
    public static func flipHorizontal(withDuration sec: TimeInterval) -> SKTransition { SKTransition(duration: sec) }
    public static func flipVertical(withDuration sec: TimeInterval) -> SKTransition { SKTransition(duration: sec) }
    public static func reveal(with direction: SKTransitionDirection, duration sec: TimeInterval) -> SKTransition { SKTransition(duration: sec) }
    public static func moveIn(with direction: SKTransitionDirection, duration sec: TimeInterval) -> SKTransition { SKTransition(duration: sec) }
    public static func push(with direction: SKTransitionDirection, duration sec: TimeInterval) -> SKTransition { SKTransition(duration: sec) }
    public static func doorsOpenHorizontal(withDuration sec: TimeInterval) -> SKTransition { SKTransition(duration: sec) }
    public static func doorsOpenVertical(withDuration sec: TimeInterval) -> SKTransition { SKTransition(duration: sec) }
    public static func doorsCloseHorizontal(withDuration sec: TimeInterval) -> SKTransition { SKTransition(duration: sec) }
    public static func doorsCloseVertical(withDuration sec: TimeInterval) -> SKTransition { SKTransition(duration: sec) }
    public static func doorway(withDuration sec: TimeInterval) -> SKTransition { SKTransition(duration: sec) }
}

// MARK: - The view

/// What an SKView asks its delegate.
@preconcurrency @MainActor
public protocol SKViewDelegate: AnyObject {
    func view(_ view: SKView, shouldRenderAtTime time: TimeInterval) -> Bool
}

extension SKViewDelegate {
    public func view(_ view: SKView, shouldRenderAtTime time: TimeInterval) -> Bool { true }
}

/// A view that shows a SpriteKit scene.
@preconcurrency @MainActor
open class SKView: UIView {
    public required init?(coder: NSCoder) { return nil }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
    }

    public private(set) var scene: SKScene?
    open var isPaused = false { didSet { _SpriteClock.shared.wake() } }
    open var preferredFramesPerSecond = 60
    open var preferredFrameRateRange = CADisplayLink.FrameRateRange.default
    open var showsFPS = false
    open var showsDrawCount = false
    open var showsNodeCount = false
    open var showsQuadCount = false
    open var showsPhysics = false
    open var showsFields = false
    open var ignoresSiblingOrder = false
    open var shouldCullNonVisibleNodes = true
    open var allowsTransparency = false { didSet { setNeedsDisplay() } }
    open var isAsynchronous = true
    open var disableDepthStencilBuffer = false
    open weak var delegate: (any SKViewDelegate)?
    /// What SpriteView's `shouldRender` answers.
    var shouldRender: ((TimeInterval) -> Bool)?

    /// The generation of the scene last painted.
    var drawnGeneration = -1
    private var lastTime: Double?

    open func presentScene(_ scene: SKScene?) {
        guard scene !== self.scene else { return }
        if let old = self.scene {
            old.willMove(from: self)
            old.view = nil
        }
        self.scene = scene
        if let scene {
            scene.view = self
            sizeScene()
            scene.didMove(to: self)
        }
        lastTime = nil
        _SpriteGeneration.touch()
        setNeedsDisplay()
        _SpriteClock.shared.register(self)
    }

    open func presentScene(_ scene: SKScene, transition: SKTransition) { presentScene(scene) }

    open func convert(_ point: CGPoint, to scene: SKScene) -> CGPoint { point.applying(sceneToView(scene).inverted()) }
    open func convert(_ point: CGPoint, from scene: SKScene) -> CGPoint { point.applying(sceneToView(scene)) }

    /// A texture of a node's drawing (none here).
    open func texture(from node: SKNode) -> SKTexture? { nil }
    open func texture(from node: SKNode, crop: CGRect) -> SKTexture? { nil }

    override open func layoutSubviews() {
        super.layoutSubviews()
        sizeScene()
    }

    override open func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { _SpriteClock.shared.register(self) }
    }

    func sceneLayoutChanged() {
        sizeScene()
        _SpriteGeneration.touch()
        setNeedsDisplay()
    }

    /// A resizing scene takes the view's size.
    private func sizeScene() {
        guard let scene, scene.scaleMode == .resizeFill, bounds.width > 0, bounds.height > 0 else { return }
        scene.size = bounds.size
    }

    /// The scene's space to the view's: the camera (or the anchor point), then the scale mode's
    /// fit, then y flipped.
    func sceneToView(_ scene: SKScene) -> CGAffineTransform {
        let size = scene.size
        let viewSize = bounds.size
        var sx: CGFloat = 1, sy: CGFloat = 1
        if size.width > 0, size.height > 0 {
            switch scene.scaleMode {
            case .fill: sx = viewSize.width / size.width; sy = viewSize.height / size.height
            case .aspectFill: sx = max(viewSize.width / size.width, viewSize.height / size.height); sy = sx
            case .aspectFit: sx = min(viewSize.width / size.width, viewSize.height / size.height); sy = sx
            case .resizeFill: break
            }
        }
        let ox = (viewSize.width - size.width * sx) / 2
        let oy = (viewSize.height - size.height * sy) / 2
        let toRect: CGAffineTransform
        if let camera = scene.camera, camera.scene === scene {
            toRect = camera.sceneTransform.inverted().concatenating(CGAffineTransform(translationX: size.width / 2, y: size.height / 2))
        } else {
            toRect = CGAffineTransform(translationX: scene.anchorPoint.x * size.width, y: scene.anchorPoint.y * size.height)
        }
        return toRect.concatenating(CGAffineTransform(a: sx, b: 0, c: 0, d: -sy, tx: ox, ty: oy + size.height * sy))
    }

    /// One frame of the scene, `dt` seconds after the last; repaints if anything changed.
    func step(_ dt: Double, at time: TimeInterval) {
        guard let scene, !isPaused else { return }
        if !scene.isPaused { scene.runFrame(at: time, dt: dt) }
        let render = (delegate?.view(self, shouldRenderAtTime: time) ?? true) && (shouldRender?(time) ?? true)
        if render, drawnGeneration != _SpriteGeneration.value { setNeedsDisplay() }
    }

    /// Steps by the time since the last tick (at most a tenth of a second).
    func tick(at time: Double, frame duration: Double) {
        let dt = lastTime.map { min(max(time - $0, 0), 0.1) } ?? duration
        lastTime = time
        step(dt, at: time)
    }

    override open func draw(_ rect: CGRect) {
        drawnGeneration = _SpriteGeneration.value
        guard let scene, let context = UIGraphicsGetCurrentContext() else { return }
        if _SKColor.alpha(of: scene.backgroundColor) > 0 {
            context.saveGState()
            context.setFillColor(scene.backgroundColor.cgColor)
            context.fill(bounds)
            context.restoreGState()
        }
        context.saveGState()
        context.concatenate(sceneToView(scene))
        Self.paintChildren(of: scene, in: context, alpha: scene.alpha)
        context.restoreGState()
    }

    private static func paintChildren(of node: SKNode, in context: UIGraphicsRecordingContext, alpha: CGFloat) {
        for child in node.sortedChildren where !child.isHidden && child.alpha > 0 {
            let alpha = alpha * child.alpha
            context.saveGState()
            context.concatenate(child.localTransform)
            child.paintContent(in: context, alpha: alpha)
            paintChildren(of: child, in: context, alpha: alpha)
            context.restoreGState()
        }
    }

    // MARK: Touches

    /// The frontmost node under the touch that takes user interaction, or the scene.
    private func target(for touches: Set<UITouch>) -> SKNode? {
        guard let scene, let touch = touches.first else { return nil }
        let point = convert(touch.location(in: self), to: scene)
        return scene.nodes(at: point).first { $0.isUserInteractionEnabled } ?? (scene.isUserInteractionEnabled ? scene : nil)
    }

    private var touchTarget: SKNode?

    override open func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchTarget = target(for: touches)
        if let touchTarget { touchTarget.touchesBegan(touches, with: event) } else { super.touchesBegan(touches, with: event) }
    }

    override open func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touchTarget { touchTarget.touchesMoved(touches, with: event) } else { super.touchesMoved(touches, with: event) }
    }

    override open func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touchTarget { touchTarget.touchesEnded(touches, with: event) } else { super.touchesEnded(touches, with: event) }
        touchTarget = nil
    }

    override open func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touchTarget { touchTarget.touchesCancelled(touches, with: event) } else { super.touchesCancelled(touches, with: event) }
        touchTarget = nil
    }
}

@MainActor
extension UITouch {
    /// The touch's location in a node's space.
    public func location(in node: SKNode) -> CGPoint {
        guard let scene = node.scene, let view = scene.view else { return location(in: nil as UIView?) }
        let point = view.convert(location(in: view), to: scene)
        return node === scene ? point : node.convert(point, from: scene)
    }

    public func previousLocation(in node: SKNode) -> CGPoint {
        guard let scene = node.scene, let view = scene.view else { return previousLocation(in: nil as UIView?) }
        let point = view.convert(previousLocation(in: view), to: scene)
        return node === scene ? point : node.convert(point, from: scene)
    }
}

// MARK: - Frame clock

/// Steps the scenes of the views in windows each frame.
@MainActor
final class _SpriteClock {
    static let shared = _SpriteClock()
    private var views: [WeakView] = []
    private var link: CADisplayLink?

    private struct WeakView { weak var view: SKView? }

    func register(_ view: SKView) {
        views.removeAll { $0.view == nil || $0.view === view }
        views.append(WeakView(view: view))
        wake()
    }

    func wake() {
        guard link == nil, views.contains(where: { $0.view?.scene != nil }) else { return }
        let link = CADisplayLink { [weak self] link in self?.tick(link) }
        self.link = link
        link.add(to: .main, forMode: .common)
    }

    private func tick(_ link: CADisplayLink) {
        let live = views.compactMap(\.view)
        views = live.map { WeakView(view: $0) }
        var running = false
        for view in live where view.window != nil && view.scene != nil {
            if !view.isPaused { running = true }
            view.tick(at: link.timestamp, frame: link.duration)
        }
        if !running {
            link.invalidate()
            self.link = nil
        }
    }
}

// MARK: - SwiftUI

/// A SwiftUI view that shows a SpriteKit scene.
@preconcurrency @MainActor
public struct SpriteView: UIViewRepresentable {
    public struct Options: OptionSet, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let allowsTransparency = Options(rawValue: 1 << 0)
        public static let ignoresSiblingOrder = Options(rawValue: 1 << 1)
        public static let shouldCullNonVisibleNodes = Options(rawValue: 1 << 2)
    }

    public struct DebugOptions: OptionSet, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let showsDrawCount = DebugOptions(rawValue: 1 << 0)
        public static let showsFields = DebugOptions(rawValue: 1 << 1)
        public static let showsFPS = DebugOptions(rawValue: 1 << 2)
        public static let showsNodeCount = DebugOptions(rawValue: 1 << 3)
        public static let showsPhysics = DebugOptions(rawValue: 1 << 4)
        public static let showsQuadCount = DebugOptions(rawValue: 1 << 5)
    }

    let scene: SKScene
    let transition: SKTransition?
    let isPaused: Bool
    let preferredFramesPerSecond: Int
    let options: Options
    let debugOptions: DebugOptions
    let shouldRender: (TimeInterval) -> Bool

    public init(scene: SKScene, transition: SKTransition? = nil, isPaused: Bool = false, preferredFramesPerSecond: Int = 60,
                options: Options = [], debugOptions: DebugOptions = [], shouldRender: @escaping (TimeInterval) -> Bool = { _ in true }) {
        self.scene = scene
        self.transition = transition
        self.isPaused = isPaused
        self.preferredFramesPerSecond = preferredFramesPerSecond
        self.options = options
        self.debugOptions = debugOptions
        self.shouldRender = shouldRender
    }

    public func makeUIView(context: Context) -> SKView {
        let view = SKView(frame: .zero)
        updateUIView(view, context: context)
        return view
    }

    public func updateUIView(_ view: SKView, context: Context) {
        view.allowsTransparency = options.contains(.allowsTransparency)
        view.ignoresSiblingOrder = options.contains(.ignoresSiblingOrder)
        view.shouldCullNonVisibleNodes = options.contains(.shouldCullNonVisibleNodes)
        view.showsFPS = debugOptions.contains(.showsFPS)
        view.showsNodeCount = debugOptions.contains(.showsNodeCount)
        view.showsDrawCount = debugOptions.contains(.showsDrawCount)
        view.showsPhysics = debugOptions.contains(.showsPhysics)
        view.preferredFramesPerSecond = preferredFramesPerSecond
        view.shouldRender = shouldRender
        if view.scene !== scene {
            if let transition { view.presentScene(scene, transition: transition) } else { view.presentScene(scene) }
        }
        if view.isPaused != isPaused { view.isPaused = isPaused }
        view.setNeedsDisplay()
    }

    public func makeCoordinator() {}
}
