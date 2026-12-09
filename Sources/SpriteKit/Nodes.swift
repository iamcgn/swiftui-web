// SpriteKit's node tree: nodes placed by position, rotation and scale in their parent's space
// (y up, as SpriteKit's is), and the shape, sprite and label nodes an SKView paints. A scene is
// the root; the view it's presented in steps its actions and calls `update(_:)` each frame.
#if os(WASI)
@_exported import WebFoundation
#else
@_exported import Foundation
#endif
@_exported import UIKit
#if canImport(CoreGraphics) && canImport(ImageIO) && !os(WASI)
import ImageIO
#endif

/// How a node mixes its colours with what's below it (every mode draws as `.alpha` here).
public enum SKBlendMode: Int, Sendable {
    case alpha = 0, add, subtract, multiply, multiplyX2, screen, replace, multiplyAlpha
}

/// Bumped by every change that alters what a scene draws, so a view repaints only then.
@MainActor
enum _SpriteGeneration {
    static var value = 0
    static func touch() { value &+= 1 }
}

/// The base class of everything in a SpriteKit scene.
@preconcurrency @MainActor
open class SKNode: UIResponder {
    public override init() { super.init() }
    /// No archive to read on the web: an empty node, as SpriteKit gives for a node without one.
    public required init?(coder aDecoder: NSCoder) { super.init() }

    /// Reads the node a scene file names (no scene files on the web: nil).
    public convenience init?(fileNamed filename: String) { return nil }

    open var name: String?
    open var position: CGPoint = .zero { didSet { _SpriteGeneration.touch() } }
    open var zPosition: CGFloat = 0 { didSet { _SpriteGeneration.touch() } }
    /// Radians, anticlockwise.
    open var zRotation: CGFloat = 0 { didSet { _SpriteGeneration.touch() } }
    open var xScale: CGFloat = 1 { didSet { _SpriteGeneration.touch() } }
    open var yScale: CGFloat = 1 { didSet { _SpriteGeneration.touch() } }
    open var alpha: CGFloat = 1 { didSet { _SpriteGeneration.touch() } }
    open var isHidden = false { didSet { _SpriteGeneration.touch() } }
    open var isPaused = false
    open var speed: CGFloat = 1
    open var isUserInteractionEnabled = false
    open var userData: [AnyHashable: Any]?

    public private(set) weak var parent: SKNode?
    public private(set) var children: [SKNode] = []

    /// The scene the node is in.
    public var scene: SKScene? {
        var node: SKNode? = self
        while let current = node {
            if let scene = current as? SKScene { return scene }
            node = current.parent
        }
        return nil
    }

    open func setScale(_ scale: CGFloat) {
        xScale = scale
        yScale = scale
    }

    /// The node's own content, in its parent's space (a plain node has none).
    open var frame: CGRect { CGRect(origin: position, size: .zero) }

    /// The frame of the node and its subtree, in its parent's space.
    open func calculateAccumulatedFrame() -> CGRect {
        var rect = frame
        for child in children where !child.isHidden {
            let childFrame = child.calculateAccumulatedFrame().applying(localTransform)
            rect = rect.isEmpty && rect.size == .zero ? childFrame.union(CGRect(origin: position, size: .zero)) : rect.union(childFrame)
        }
        return rect
    }

    // MARK: The tree

    open func addChild(_ node: SKNode) { insertChild(node, at: children.count) }

    open func insertChild(_ node: SKNode, at index: Int) {
        precondition(node.parent == nil, "Attemped to add a SKNode which already has a parent")
        node.parent = self
        children.insert(node, at: min(max(index, 0), children.count))
        _SpriteGeneration.touch()
    }

    open func removeFromParent() {
        guard let parent else { return }
        parent.children.removeAll { $0 === self }
        self.parent = nil
        _SpriteGeneration.touch()
    }

    open func removeAllChildren() {
        for child in children { child.parent = nil }
        children.removeAll()
        _SpriteGeneration.touch()
    }

    open func removeChildren(in nodes: [SKNode]) {
        for node in nodes where node.parent === self { node.removeFromParent() }
    }

    open func move(toParent parent: SKNode) {
        let point = convert(.zero, to: parent)
        removeFromParent()
        position = point
        parent.addChild(self)
    }

    open func isEqual(to node: SKNode) -> Bool { self === node }
    open func inParentHierarchy(_ parent: SKNode) -> Bool {
        var node: SKNode? = self
        while let current = node {
            if current === parent { return true }
            node = current.parent
        }
        return false
    }

    /// The first child with `name` (a `//` prefix searches the whole subtree).
    open func childNode(withName name: String) -> SKNode? {
        var found: SKNode?
        enumerateChildNodes(withName: name) { node, stop in
            found = node
            stop.pointee = true
        }
        return found
    }

    /// Calls `block` for each child named `name`; a `//` prefix searches the whole subtree, and
    /// `*` matches any name.
    open func enumerateChildNodes(withName name: String, using block: (SKNode, UnsafeMutablePointer<ObjCBool>) -> Void) {
        let deep = name.hasPrefix("//")
        let wanted = deep ? String(name.dropFirst(2)) : name
        var stop = ObjCBool(false)
        func visit(_ node: SKNode) -> Bool {
            for child in node.children {
                if wanted == "*" || child.name == wanted {
                    block(child, &stop)
                    if stop.boolValue { return false }
                }
                if deep, !visit(child) { return false }
            }
            return true
        }
        _ = visit(self)
    }

    public subscript(name: String) -> [SKNode] {
        var nodes: [SKNode] = []
        enumerateChildNodes(withName: name) { node, _ in nodes.append(node) }
        return nodes
    }

    // MARK: Space

    /// The node's own space to its parent's: scale, then rotate, then move.
    var localTransform: CGAffineTransform {
        CGAffineTransform(scaleX: xScale, y: yScale)
            .concatenating(CGAffineTransform(rotationAngle: zRotation))
            .concatenating(CGAffineTransform(translationX: position.x, y: position.y))
    }

    /// The node's own space to the scene's.
    var sceneTransform: CGAffineTransform {
        var transform = CGAffineTransform.identity
        var node: SKNode? = self
        while let current = node, !(current is SKScene) {
            transform = transform.concatenating(current.localTransform)
            node = current.parent
        }
        return transform
    }

    open func convert(_ point: CGPoint, from node: SKNode) -> CGPoint {
        point.applying(node.sceneTransform).applying(sceneTransform.inverted())
    }

    open func convert(_ point: CGPoint, to node: SKNode) -> CGPoint {
        point.applying(sceneTransform).applying(node.sceneTransform.inverted())
    }

    /// Whether `point` (in the parent's space) falls inside the node's frame.
    open func contains(_ point: CGPoint) -> Bool { frame.contains(point) }

    /// The deepest, frontmost node under `point` (in this node's space), or this node.
    open func atPoint(_ p: CGPoint) -> SKNode { nodes(at: p).first ?? self }

    /// The descendants under `point` (in this node's space), frontmost first.
    open func nodes(at p: CGPoint) -> [SKNode] {
        var found: [SKNode] = []
        for child in sortedChildren.reversed() where !child.isHidden {
            let local = p.applying(child.localTransform.inverted())
            found += child.nodes(at: local)
            if child.contains(p) { found.append(child) }
        }
        return found
    }

    open func intersects(_ node: SKNode) -> Bool {
        let mine = calculateAccumulatedFrame().applying(parent?.sceneTransform ?? .identity)
        let theirs = node.calculateAccumulatedFrame().applying(node.parent?.sceneTransform ?? .identity)
        return mine.intersects(theirs)
    }

    /// Children in drawing order: by zPosition, then the order they were added.
    var sortedChildren: [SKNode] {
        children.enumerated().sorted { a, b in
            a.element.zPosition != b.element.zPosition ? a.element.zPosition < b.element.zPosition : a.offset < b.offset
        }.map(\.element)
    }

    // MARK: Actions (Actions.swift runs them)

    final var actions: [_SKRunningAction] = []

    /// Paints the node's own content in its own space (the context's y is up).
    func paintContent(in context: UIGraphicsRecordingContext, alpha: CGFloat) {}
}

/// A point that keeps the scene's y-up space when a node is drawn (for text and images, which
/// draw y-down).
@MainActor
func _uprightDraw(in context: UIGraphicsRecordingContext, at point: CGPoint, _ draw: () -> Void) {
    context.saveGState()
    context.translateBy(x: point.x, y: point.y)
    context.scaleBy(x: 1, y: -1)
    draw()
    context.restoreGState()
}

// MARK: - Shapes

/// A node that draws a path, filled and stroked.
@preconcurrency @MainActor
open class SKShapeNode: SKNode {
    open var path: CGPath? { didSet { _SpriteGeneration.touch() } }
    open var fillColor: UIColor = .clear { didSet { _SpriteGeneration.touch() } }
    open var strokeColor: UIColor = .white { didSet { _SpriteGeneration.touch() } }
    open var lineWidth: CGFloat = 1 { didSet { _SpriteGeneration.touch() } }
    open var glowWidth: CGFloat = 0
    open var lineCap: CGLineCap = .butt { didSet { _SpriteGeneration.touch() } }
    open var lineJoin: CGLineJoin = .miter { didSet { _SpriteGeneration.touch() } }
    open var miterLimit: CGFloat = 10
    open var isAntialiased = true
    open var blendMode: SKBlendMode = .alpha
    open var fillTexture: SKTexture?
    open var strokeTexture: SKTexture?

    public override init() { super.init() }
    public required init?(coder aDecoder: NSCoder) { super.init(coder: aDecoder) }

    public convenience init(path: CGPath) {
        self.init()
        self.path = path
    }

    /// A path moved so its bounding box is centred on the node's position.
    public convenience init(path: CGPath, centered: Bool) {
        self.init()
        if centered {
            let box = path.boundingBox
            var transform = CGAffineTransform(translationX: -box.midX, y: -box.midY)
            self.path = path.copy(using: &transform) ?? path
        } else {
            self.path = path
        }
    }

    public convenience init(rect: CGRect) { self.init(path: CGPath(rect: rect, transform: nil)) }
    public convenience init(rect: CGRect, cornerRadius: CGFloat) {
        self.init(path: CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil))
    }
    public convenience init(rectOf size: CGSize) { self.init(rect: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)) }
    public convenience init(rectOf size: CGSize, cornerRadius: CGFloat) {
        self.init(rect: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height), cornerRadius: cornerRadius)
    }
    public convenience init(circleOfRadius radius: CGFloat) {
        self.init(path: CGPath(ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2), transform: nil))
    }
    public convenience init(ellipseIn rect: CGRect) { self.init(path: CGPath(ellipseIn: rect, transform: nil)) }
    public convenience init(ellipseOf size: CGSize) {
        self.init(ellipseIn: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height))
    }
    public convenience init(points: UnsafeMutablePointer<CGPoint>, count numPoints: Int) {
        let path = CGMutablePath()
        path.addLines(between: Array(UnsafeBufferPointer(start: points, count: numPoints)))
        self.init(path: path)
    }
    public convenience init(splinePoints points: UnsafeMutablePointer<CGPoint>, count numPoints: Int) {
        self.init(points: points, count: numPoints)
    }

    open override var frame: CGRect {
        guard let path else { return CGRect(origin: position, size: .zero) }
        let box = path.boundingBox.insetBy(dx: -lineWidth / 2, dy: -lineWidth / 2)
        return box.applying(localTransform)
    }

    override func paintContent(in context: UIGraphicsRecordingContext, alpha: CGFloat) {
        guard let path else { return }
        context.setAlpha(alpha)
        if _SKColor.alpha(of: fillColor) > 0 {
            context.addPath(path)
            context.setFillColor(fillColor.cgColor)
            context.fillPath()
        }
        if lineWidth > 0, _SKColor.alpha(of: strokeColor) > 0 {
            context.addPath(path)
            context.setStrokeColor(strokeColor.cgColor)
            context.setLineWidth(lineWidth)
            context.setLineCap(lineCap)
            context.setLineJoin(lineJoin)
            context.strokePath()
        }
    }
}

/// Reads a colour's alpha.
enum _SKColor {
    @MainActor static func alpha(of color: UIColor) -> CGFloat {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        _ = color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return alpha
    }
}

// MARK: - Textures and sprites

/// An image a sprite draws.
@preconcurrency @MainActor
open class SKTexture {
    let image: UIImage?
    let color: UIColor?
    public private(set) var size: CGSize
    open var filteringMode: SKTextureFilteringMode = .linear
    open var usesMipmaps = false

    public init(imageNamed name: String) {
        image = UIImage(named: name)
        color = nil
        size = image?.size ?? .zero
    }

    public init(image: UIImage) {
        self.image = image
        color = nil
        size = image.size
    }

    public init(cgImage: CGImage) {
        image = SKTexture.image(of: cgImage)
        color = nil
        size = image?.size ?? .zero
    }

    /// The image a sprite draws for `cgImage`. On Apple platforms CGImage is CoreGraphics's,
    /// which UIKitWeb's UIImage doesn't wrap, so the image is its pixels written as a PNG.
    private static func image(of cgImage: CGImage) -> UIImage? {
        #if !canImport(CoreGraphics) || os(WASI)
        return UIImage(cgImage: cgImage)
        #elseif canImport(ImageIO)
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, cgImage, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return UIImage(data: data as Data)
        #else
        return nil
        #endif
    }

    /// The rectangle of another texture's image (drawn whole here).
    public init(rect: CGRect, in texture: SKTexture) {
        image = texture.image
        color = texture.color
        size = CGSize(width: texture.size.width * rect.width, height: texture.size.height * rect.height)
    }

    open func textureRect() -> CGRect { CGRect(x: 0, y: 0, width: 1, height: 1) }
    open func preload(completionHandler: @escaping @Sendable () -> Void) { completionHandler() }
    public static func preload(_ textures: [SKTexture], withCompletionHandler completionHandler: @escaping @Sendable () -> Void) { completionHandler() }
}

public enum SKTextureFilteringMode: Int, Sendable { case nearest = 0, linear }

/// A node that draws an image or a coloured rectangle.
@preconcurrency @MainActor
open class SKSpriteNode: SKNode {
    open var texture: SKTexture? { didSet { _SpriteGeneration.touch() } }
    open var color: UIColor = .white { didSet { _SpriteGeneration.touch() } }
    open var colorBlendFactor: CGFloat = 0 { didSet { _SpriteGeneration.touch() } }
    open var size: CGSize = .zero { didSet { _SpriteGeneration.touch() } }
    /// The point in the sprite (0...1 each way) that sits at its position.
    open var anchorPoint = CGPoint(x: 0.5, y: 0.5) { didSet { _SpriteGeneration.touch() } }
    open var blendMode: SKBlendMode = .alpha
    open var normalTexture: SKTexture?
    open var centerRect = CGRect(x: 0, y: 0, width: 1, height: 1)

    public override init() { super.init() }
    public required init?(coder aDecoder: NSCoder) { super.init(coder: aDecoder) }

    public init(texture: SKTexture?, color: UIColor, size: CGSize) {
        super.init()
        self.texture = texture
        self.color = color
        self.size = size
    }

    public convenience init(texture: SKTexture?) { self.init(texture: texture, color: .white, size: texture?.size ?? .zero) }
    public convenience init(texture: SKTexture?, size: CGSize) { self.init(texture: texture, color: .white, size: size) }
    public convenience init(color: UIColor, size: CGSize) { self.init(texture: nil, color: color, size: size) }
    public convenience init(imageNamed name: String) { self.init(texture: SKTexture(imageNamed: name)) }

    open var xScaleAdjusted: CGFloat { xScale }

    open func scale(to size: CGSize) {
        guard self.size.width != 0, self.size.height != 0 else { return }
        xScale = size.width / self.size.width
        yScale = size.height / self.size.height
    }

    open override var frame: CGRect {
        CGRect(x: -anchorPoint.x * size.width, y: -anchorPoint.y * size.height, width: size.width, height: size.height).applying(localTransform)
    }

    override func paintContent(in context: UIGraphicsRecordingContext, alpha: CGFloat) {
        let rect = CGRect(x: -anchorPoint.x * size.width, y: -anchorPoint.y * size.height, width: size.width, height: size.height)
        if let image = texture?.image {
            _uprightDraw(in: context, at: CGPoint(x: rect.minX, y: rect.maxY)) {
                image.draw(in: CGRect(origin: .zero, size: rect.size), blendMode: .normal, alpha: alpha)
            }
            if colorBlendFactor > 0 {
                context.setAlpha(alpha * colorBlendFactor * _SKColor.alpha(of: color))
                context.setFillColor(color.cgColor)
                context.fill(rect)
            }
        } else if texture == nil {
            context.setAlpha(alpha)
            context.setFillColor(color.cgColor)
            context.fill(rect)
        }
    }
}

// MARK: - Labels

public enum SKLabelHorizontalAlignmentMode: Int, Sendable { case center = 0, left, right }
public enum SKLabelVerticalAlignmentMode: Int, Sendable { case baseline = 0, center, top, bottom }

/// A node that draws a line of text.
@preconcurrency @MainActor
open class SKLabelNode: SKNode {
    open var text: String? { didSet { _SpriteGeneration.touch() } }
    open var attributedText: NSAttributedString? { didSet { _SpriteGeneration.touch() } }
    open var fontName: String? = "HelveticaNeue-UltraLight" { didSet { _SpriteGeneration.touch() } }
    open var fontSize: CGFloat = 32 { didSet { _SpriteGeneration.touch() } }
    open var fontColor: UIColor? = .white { didSet { _SpriteGeneration.touch() } }
    open var horizontalAlignmentMode: SKLabelHorizontalAlignmentMode = .center { didSet { _SpriteGeneration.touch() } }
    open var verticalAlignmentMode: SKLabelVerticalAlignmentMode = .baseline { didSet { _SpriteGeneration.touch() } }
    open var numberOfLines = 1
    open var preferredMaxLayoutWidth: CGFloat = 0
    open var lineBreakMode: NSLineBreakMode = .byTruncatingTail
    open var color: UIColor?
    open var colorBlendFactor: CGFloat = 0
    open var blendMode: SKBlendMode = .alpha

    public override init() { super.init() }
    public required init?(coder aDecoder: NSCoder) { super.init(coder: aDecoder) }

    public convenience init(text: String?) {
        self.init()
        self.text = text
    }

    public convenience init(fontNamed fontName: String?) {
        self.init()
        self.fontName = fontName
    }

    public convenience init(attributedText: NSAttributedString?) {
        self.init()
        self.attributedText = attributedText
    }

    private var font: UIFont {
        fontName.flatMap { UIFont(name: $0, size: fontSize) } ?? UIFont.systemFont(ofSize: fontSize)
    }

    private var string: NSAttributedString? {
        if let attributedText { return attributedText }
        guard let text else { return nil }
        return NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: fontColor ?? .white])
    }

    /// The text's box relative to the node's position, in the scene's y-up space.
    private var textBox: CGRect {
        guard let string else { return .zero }
        let size = string.size()
        let x: CGFloat = switch horizontalAlignmentMode {
        case .center: -size.width / 2
        case .left: 0
        case .right: -size.width
        }
        let descent = -font.descender
        let y: CGFloat = switch verticalAlignmentMode {
        case .baseline: -descent
        case .center: -size.height / 2
        case .top: -size.height
        case .bottom: 0
        }
        return CGRect(x: x, y: y, width: size.width, height: size.height)
    }

    open override var frame: CGRect { textBox.applying(localTransform) }

    override func paintContent(in context: UIGraphicsRecordingContext, alpha: CGFloat) {
        guard let string else { return }
        let box = textBox
        context.setAlpha(alpha)
        _uprightDraw(in: context, at: CGPoint(x: box.minX, y: box.maxY)) {
            string.draw(at: .zero)
        }
    }
}

// MARK: - Cameras and effects

/// A node whose position and scale set what part of the scene a view shows.
@preconcurrency @MainActor
open class SKCameraNode: SKNode {
    /// Whether the node is in view (everything counts as in view here).
    open func contains(_ node: SKNode) -> Bool { true }
}

/// A node whose children draw as a group (no filters on the web).
@preconcurrency @MainActor
open class SKEffectNode: SKNode {
    open var shouldEnableEffects = false
    open var shouldRasterize = false
    open var blendMode: SKBlendMode = .alpha
}

/// A node that shows its children only where its mask node draws (drawn unmasked here).
@preconcurrency @MainActor
open class SKCropNode: SKNode {
    open var maskNode: SKNode?
}
