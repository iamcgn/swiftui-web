// SpriteKit's actions: changes to a node's position, rotation, scale, alpha and visibility
// spread over a duration and stepped a frame at a time by the view that shows the scene, with
// sequences, groups, repeats, waits, blocks and custom actions. Sounds, textures and physics
// actions run for their duration and change nothing.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import UIKit

public enum SKActionTimingMode: Int, Sendable { case linear = 0, easeIn, easeOut, easeInEaseOut }
public typealias SKActionTimingFunction = @Sendable (Float) -> Float

/// A change a node makes over time.
@preconcurrency @MainActor
open class SKAction {
    indirect enum Kind {
        case wait
        case run(@MainActor () -> Void)
        case runOn(SKAction)
        case custom(@MainActor (SKNode, CGFloat) -> Void)
        case moveBy(CGVector)
        case moveTo(x: CGFloat?, y: CGFloat?)
        case rotateBy(CGFloat)
        case rotateTo(CGFloat)
        case scaleBy(x: CGFloat, y: CGFloat)
        case scaleTo(x: CGFloat?, y: CGFloat?)
        case fadeBy(CGFloat)
        case fadeTo(CGFloat)
        case resizeTo(width: CGFloat?, height: CGFloat?)
        case colorize(UIColor?, CGFloat)
        case hidden(Bool)
        case remove
        case sequence([SKAction])
        case group([SKAction])
        case repeatCount(SKAction, Int)
        case forever(SKAction)
        case speedTo(CGFloat)
        case speedBy(CGFloat)
    }

    let kind: Kind
    /// Seconds; a sequence's is the sum of its actions', a group's the longest.
    open var duration: TimeInterval
    open var timingMode: SKActionTimingMode = .linear
    open var timingFunction: SKActionTimingFunction?
    open var speed: CGFloat = 1

    init(_ kind: Kind, duration: TimeInterval) {
        self.kind = kind
        self.duration = max(duration, 0)
    }

    public init() {
        kind = .wait
        duration = 0
    }

    /// A named action from a file (none on the web).
    public convenience init?(named name: String) { return nil }

    // MARK: Moving

    public static func move(by delta: CGVector, duration: TimeInterval) -> SKAction { SKAction(.moveBy(delta), duration: duration) }
    public static func moveBy(x deltaX: CGFloat, y deltaY: CGFloat, duration: TimeInterval) -> SKAction {
        SKAction(.moveBy(CGVector(dx: deltaX, dy: deltaY)), duration: duration)
    }
    public static func move(to location: CGPoint, duration: TimeInterval) -> SKAction { SKAction(.moveTo(x: location.x, y: location.y), duration: duration) }
    public static func moveTo(x: CGFloat, duration: TimeInterval) -> SKAction { SKAction(.moveTo(x: x, y: nil), duration: duration) }
    public static func moveTo(y: CGFloat, duration: TimeInterval) -> SKAction { SKAction(.moveTo(x: nil, y: y), duration: duration) }

    /// Moves along a path (its end point, here).
    public static func follow(_ path: CGPath, duration: TimeInterval) -> SKAction {
        let end = path.currentPoint
        return SKAction(.moveBy(CGVector(dx: end.x, dy: end.y)), duration: duration)
    }
    public static func follow(_ path: CGPath, asOffset offset: Bool, orientToPath orient: Bool, duration: TimeInterval) -> SKAction {
        let end = path.currentPoint
        return offset ? SKAction(.moveBy(CGVector(dx: end.x, dy: end.y)), duration: duration) : SKAction(.moveTo(x: end.x, y: end.y), duration: duration)
    }

    // MARK: Rotating

    public static func rotate(byAngle radians: CGFloat, duration: TimeInterval) -> SKAction { SKAction(.rotateBy(radians), duration: duration) }
    public static func rotate(toAngle radians: CGFloat, duration: TimeInterval) -> SKAction { SKAction(.rotateTo(radians), duration: duration) }
    public static func rotate(toAngle radians: CGFloat, duration: TimeInterval, shortestUnitArc: Bool) -> SKAction {
        SKAction(.rotateTo(radians), duration: duration)
    }

    // MARK: Scaling and resizing

    public static func scale(by scale: CGFloat, duration: TimeInterval) -> SKAction { SKAction(.scaleBy(x: scale, y: scale), duration: duration) }
    public static func scaleX(by xScale: CGFloat, y yScale: CGFloat, duration: TimeInterval) -> SKAction { SKAction(.scaleBy(x: xScale, y: yScale), duration: duration) }
    public static func scale(to scale: CGFloat, duration: TimeInterval) -> SKAction { SKAction(.scaleTo(x: scale, y: scale), duration: duration) }
    public static func scaleX(to xScale: CGFloat, y yScale: CGFloat, duration: TimeInterval) -> SKAction { SKAction(.scaleTo(x: xScale, y: yScale), duration: duration) }
    public static func scaleX(to scale: CGFloat, duration: TimeInterval) -> SKAction { SKAction(.scaleTo(x: scale, y: nil), duration: duration) }
    public static func scaleY(to scale: CGFloat, duration: TimeInterval) -> SKAction { SKAction(.scaleTo(x: nil, y: scale), duration: duration) }
    public static func resize(toWidth width: CGFloat, height: CGFloat, duration: TimeInterval) -> SKAction {
        SKAction(.resizeTo(width: width, height: height), duration: duration)
    }
    public static func resize(toWidth width: CGFloat, duration: TimeInterval) -> SKAction { SKAction(.resizeTo(width: width, height: nil), duration: duration) }
    public static func resize(toHeight height: CGFloat, duration: TimeInterval) -> SKAction { SKAction(.resizeTo(width: nil, height: height), duration: duration) }

    // MARK: Fading, colour and visibility

    public static func fadeIn(withDuration duration: TimeInterval) -> SKAction { SKAction(.fadeTo(1), duration: duration) }
    public static func fadeOut(withDuration duration: TimeInterval) -> SKAction { SKAction(.fadeTo(0), duration: duration) }
    public static func fadeAlpha(by factor: CGFloat, duration: TimeInterval) -> SKAction { SKAction(.fadeBy(factor), duration: duration) }
    public static func fadeAlpha(to alpha: CGFloat, duration: TimeInterval) -> SKAction { SKAction(.fadeTo(alpha), duration: duration) }
    public static func colorize(with color: UIColor, colorBlendFactor: CGFloat, duration: TimeInterval) -> SKAction {
        SKAction(.colorize(color, colorBlendFactor), duration: duration)
    }
    public static func colorize(withColorBlendFactor colorBlendFactor: CGFloat, duration: TimeInterval) -> SKAction {
        SKAction(.colorize(nil, colorBlendFactor), duration: duration)
    }
    public static func hide() -> SKAction { SKAction(.hidden(true), duration: 0) }
    public static func unhide() -> SKAction { SKAction(.hidden(false), duration: 0) }
    public static func removeFromParent() -> SKAction { SKAction(.remove, duration: 0) }

    // MARK: Time and blocks

    public static func wait(forDuration duration: TimeInterval) -> SKAction { SKAction(.wait, duration: duration) }
    public static func wait(forDuration duration: TimeInterval, withRange durationRange: TimeInterval) -> SKAction {
        SKAction(.wait, duration: duration + Double.random(in: -durationRange / 2...durationRange / 2))
    }
    public static func run(_ block: @escaping @MainActor () -> Void) -> SKAction { SKAction(.run(block), duration: 0) }
    public static func run(_ block: @escaping @MainActor () -> Void, queue: DispatchQueue) -> SKAction { run(block) }
    public static func run(_ action: SKAction, onChildWithName name: String) -> SKAction {
        SKAction(.runOn(action), duration: 0).named(child: name)
    }
    public static func customAction(withDuration seconds: TimeInterval, actionBlock block: @escaping @MainActor (SKNode, CGFloat) -> Void) -> SKAction {
        SKAction(.custom(block), duration: seconds)
    }
    public static func speed(to speed: CGFloat, duration: TimeInterval) -> SKAction { SKAction(.speedTo(speed), duration: duration) }
    public static func speed(by speed: CGFloat, duration: TimeInterval) -> SKAction { SKAction(.speedBy(speed), duration: duration) }

    /// Plays a sound file (no sound here: the action takes no time).
    public static func playSoundFileNamed(_ soundFile: String, waitForCompletion wait: Bool) -> SKAction { SKAction(.wait, duration: 0) }
    /// Shows textures in turn (the sprite keeps its texture here; the action takes its time).
    public static func animate(with textures: [SKTexture], timePerFrame sec: TimeInterval) -> SKAction {
        SKAction(.wait, duration: sec * Double(textures.count))
    }
    public static func animate(with textures: [SKTexture], timePerFrame sec: TimeInterval, resize: Bool, restore: Bool) -> SKAction {
        animate(with: textures, timePerFrame: sec)
    }
    public static func setTexture(_ texture: SKTexture) -> SKAction { SKAction(.wait, duration: 0) }
    public static func setTexture(_ texture: SKTexture, resize: Bool) -> SKAction { SKAction(.wait, duration: 0) }

    // MARK: Combining

    public static func sequence(_ actions: [SKAction]) -> SKAction {
        SKAction(.sequence(actions), duration: actions.reduce(0) { $0 + $1.duration / Double(max($1.speed, 0.0001)) })
    }
    public static func group(_ actions: [SKAction]) -> SKAction {
        SKAction(.group(actions), duration: actions.map { $0.duration / Double(max($0.speed, 0.0001)) }.max() ?? 0)
    }
    public static func `repeat`(_ action: SKAction, count: Int) -> SKAction {
        SKAction(.repeatCount(action, count), duration: action.duration * Double(max(count, 0)))
    }
    public static func repeatForever(_ action: SKAction) -> SKAction { SKAction(.forever(action), duration: .infinity) }

    /// The action played backwards: the relative ones undone, the absolute ones as they are.
    open func reversed() -> SKAction {
        let reversed: SKAction
        switch kind {
        case .moveBy(let v): reversed = SKAction(.moveBy(CGVector(dx: -v.dx, dy: -v.dy)), duration: duration)
        case .rotateBy(let angle): reversed = SKAction(.rotateBy(-angle), duration: duration)
        case .scaleBy(let x, let y): reversed = SKAction(.scaleBy(x: x != 0 ? 1 / x : 1, y: y != 0 ? 1 / y : 1), duration: duration)
        case .fadeBy(let f): reversed = SKAction(.fadeBy(-f), duration: duration)
        case .sequence(let actions): reversed = .sequence(actions.reversed().map { $0.reversed() })
        case .group(let actions): reversed = .group(actions.map { $0.reversed() })
        case .repeatCount(let action, let n): reversed = SKAction.`repeat`(action.reversed(), count: n)
        case .forever(let action): reversed = .repeatForever(action.reversed())
        default: reversed = SKAction(kind, duration: duration)
        }
        reversed.timingMode = timingMode
        reversed.timingFunction = timingFunction
        reversed.speed = speed
        reversed.childName = childName
        return reversed
    }

    open func copy() -> Any {
        let copy = SKAction(kind, duration: duration)
        copy.timingMode = timingMode
        copy.timingFunction = timingFunction
        copy.speed = speed
        copy.childName = childName
        return copy
    }

    /// For `run(_:onChildWithName:)`: the child the inner action runs on.
    var childName: String?
    private func named(child name: String) -> SKAction {
        childName = name
        return self
    }

    /// The eased fraction for a linear one.
    func eased(_ t: Double) -> Double {
        let t = min(max(t, 0), 1)
        if let timingFunction { return Double(timingFunction(Float(t))) }
        switch timingMode {
        case .linear: return t
        case .easeIn: return t * t
        case .easeOut: return 1 - (1 - t) * (1 - t)
        case .easeInEaseOut: return t < 0.5 ? 2 * t * t : 1 - 2 * (1 - t) * (1 - t)
        }
    }
}

/// Plays one action on one node: the time gone, and the values an absolute action starts from.
@MainActor
final class _SKActionRunner {
    let action: SKAction
    private var elapsed: Double = 0
    private var started = false
    private var startPosition = CGPoint.zero, startRotation: CGFloat = 0, startXScale: CGFloat = 1, startYScale: CGFloat = 1
    private var startAlpha: CGFloat = 1, startSize = CGSize.zero, startBlend: CGFloat = 0, startSpeed: CGFloat = 1
    private var children: [_SKActionRunner] = []
    private var doneChildren = Set<Int>()
    private var index = 0
    private var iteration = 0

    init(_ action: SKAction) { self.action = action }

    /// Advances by `dt` seconds; the time left over once the action has finished, or nil while it runs.
    func step(_ node: SKNode, _ dt: Double) -> Double? {
        let dt = dt * Double(action.speed)
        switch action.kind {
        case .sequence(let actions):
            var left = dt
            while index < actions.count {
                if children.count <= index { children.append(_SKActionRunner(actions[index])) }
                guard let rest = children[index].step(node, left) else { return nil }
                left = rest
                index += 1
            }
            return left
        case .group(let actions):
            if children.isEmpty { children = actions.map { _SKActionRunner($0) } }
            var finished = true, left = dt
            for (i, child) in children.enumerated() where !doneChildren.contains(i) {
                if let rest = child.step(node, dt) { doneChildren.insert(i); left = min(left, rest) } else { finished = false }
            }
            return finished ? left : nil
        case .repeatCount(let inner, let count):
            var left = dt
            var passes = 0
            while iteration < count {
                if children.isEmpty { children = [_SKActionRunner(inner)] }
                guard let rest = children[0].step(node, left) else { return nil }
                children.removeAll()
                iteration += 1
                passes += 1
                left = rest
                if inner.duration <= 0, passes > 1000 { break }
            }
            return left
        case .forever(let inner):
            var left = dt
            var passes = 0
            while true {
                if children.isEmpty { children = [_SKActionRunner(inner)] }
                guard let rest = children[0].step(node, left) else { return nil }
                children.removeAll()
                passes += 1
                // An action that takes no time runs once a frame.
                if inner.duration <= 0 || passes > 1000 { return nil }
                left = rest
            }
        case .runOn(let inner):
            guard let name = action.childName, let child = node.childNode(withName: name) else { return dt }
            child.run(inner)
            return dt
        default:
            return stepLeaf(node, dt)
        }
    }

    private func stepLeaf(_ node: SKNode, _ dt: Double) -> Double? {
        if !started {
            started = true
            startPosition = node.position; startRotation = node.zRotation
            startXScale = node.xScale; startYScale = node.yScale; startAlpha = node.alpha; startSpeed = node.speed
            if let sprite = node as? SKSpriteNode { startSize = sprite.size; startBlend = sprite.colorBlendFactor }
        }
        let duration = action.duration
        let before = duration > 0 ? action.eased(elapsed / duration) : 0
        let total = elapsed + dt
        elapsed = min(total, duration)
        let after = duration > 0 ? action.eased(elapsed / duration) : 1
        let delta = CGFloat(after - before)
        let f = CGFloat(after)
        switch action.kind {
        case .wait: break
        case .run(let block): block()
        case .custom(let block): block(node, CGFloat(elapsed))
        case .moveBy(let v): node.position = CGPoint(x: node.position.x + v.dx * delta, y: node.position.y + v.dy * delta)
        case .moveTo(let x, let y):
            node.position = CGPoint(x: x.map { startPosition.x + ($0 - startPosition.x) * f } ?? node.position.x,
                                    y: y.map { startPosition.y + ($0 - startPosition.y) * f } ?? node.position.y)
        case .rotateBy(let angle): node.zRotation += angle * delta
        case .rotateTo(let angle): node.zRotation = startRotation + (angle - startRotation) * f
        case .scaleBy(let x, let y):
            node.xScale = startXScale * (1 + (x - 1) * f)
            node.yScale = startYScale * (1 + (y - 1) * f)
        case .scaleTo(let x, let y):
            if let x { node.xScale = startXScale + (x - startXScale) * f }
            if let y { node.yScale = startYScale + (y - startYScale) * f }
        case .fadeBy(let amount): node.alpha += amount * delta
        case .fadeTo(let alpha): node.alpha = startAlpha + (alpha - startAlpha) * f
        case .resizeTo(let width, let height):
            if let sprite = node as? SKSpriteNode {
                sprite.size = CGSize(width: width.map { startSize.width + ($0 - startSize.width) * f } ?? sprite.size.width,
                                     height: height.map { startSize.height + ($0 - startSize.height) * f } ?? sprite.size.height)
            }
        case .colorize(let color, let factor):
            if let sprite = node as? SKSpriteNode {
                if let color, before == 0 { sprite.color = color }
                sprite.colorBlendFactor = startBlend + (factor - startBlend) * f
            }
        case .speedTo(let speed): node.speed = startSpeed + (speed - startSpeed) * f
        case .speedBy(let speed): node.speed += speed * delta
        case .hidden(let hidden): node.isHidden = hidden
        case .remove: node.removeFromParent()
        case .sequence, .group, .repeatCount, .forever, .runOn: break
        }
        return total >= duration ? total - duration : nil
    }
}

extension SKNode {
    public func run(_ action: SKAction) { run(action, withKey: nil, completion: nil) }
    public func run(_ action: SKAction, completion block: @escaping @MainActor () -> Void) { run(action, withKey: nil, completion: block) }
    public func run(_ action: SKAction, withKey key: String) { run(action, withKey: key, completion: nil) }

    /// Runs `action` and returns once it finishes.
    public func run(_ action: SKAction) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            run(action) { continuation.resume() }
        }
    }

    private func run(_ action: SKAction, withKey key: String?, completion: (@MainActor () -> Void)?) {
        if let key { actions.removeAll { $0.key == key } }
        actions.append(_SKRunningAction(key: key, runner: _SKActionRunner(action), completion: completion))
        _SpriteGeneration.touch()
    }

    public func action(forKey key: String) -> SKAction? { actions.first { $0.key == key }?.runner.action }
    public func removeAction(forKey key: String) { actions.removeAll { $0.key == key } }
    public func removeAllActions() { actions.removeAll() }
    public func hasActions() -> Bool { !actions.isEmpty }

    /// Steps this node's actions and its subtree's by `dt` seconds (scaled by each node's speed;
    /// a paused node and what's below it wait).
    func stepActions(_ dt: Double) {
        guard !isPaused else { return }
        let dt = dt * Double(speed)
        if !actions.isEmpty {
            let running = actions
            var finished: [ObjectIdentifier] = []
            for entry in running where actions.contains(where: { $0.runner === entry.runner }) {
                if entry.runner.step(self, dt) != nil {
                    finished.append(ObjectIdentifier(entry.runner))
                    entry.completion?()
                }
            }
            if !finished.isEmpty { actions.removeAll { finished.contains(ObjectIdentifier($0.runner)) } }
        }
        for child in children { child.stepActions(dt) }
    }

    /// Whether anything below runs an action.
    var isRunningActions: Bool { !actions.isEmpty || children.contains { $0.isRunningActions } }
}

/// An action a node is running, with its key and what to call when it ends.
@MainActor
struct _SKRunningAction {
    let key: String?
    let runner: _SKActionRunner
    let completion: (@MainActor () -> Void)?
}
