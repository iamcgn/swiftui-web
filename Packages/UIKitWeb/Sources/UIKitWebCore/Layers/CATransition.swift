// Core Animation's transitions (Docs/elements/UIKit/Animation.md, "Transitions"): a
// `CATransition` added to a layer keeps a picture of the layer as it shows at that moment, and
// while it runs the layer is drawn passing from that picture to how its changes leave it. A
// fade dissolves the old picture into the new; a move-in slides the new content in over the
// old, a push slides the old out as the new comes in, and a reveal slides the old out from on
// top of the new. Each slide runs from the side the subtype names, by the layer's width or
// height, and is not clipped to the layer (its superlayer's mask clips it, as on iOS).
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// The key a transition is kept under when it is added without one.
public let kCATransition = "transition"

/// A transition's kind.
public struct CATransitionType: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public static let fade = CATransitionType(rawValue: "fade")
    public static let moveIn = CATransitionType(rawValue: "moveIn")
    public static let push = CATransitionType(rawValue: "push")
    public static let reveal = CATransitionType(rawValue: "reveal")
}

/// The side a sliding transition comes from.
public struct CATransitionSubtype: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public static let fromRight = CATransitionSubtype(rawValue: "fromRight")
    public static let fromLeft = CATransitionSubtype(rawValue: "fromLeft")
    public static let fromTop = CATransitionSubtype(rawValue: "fromTop")
    public static let fromBottom = CATransitionSubtype(rawValue: "fromBottom")
}

/// An animation between a layer's old look and its new one. `startProgress` and `endProgress`
/// pick the part of the transition that plays (0 and 1, the whole of it). Kinds other than the
/// four public ones (the private "cube" or "pageCurl" some apps name) play as a fade, and
/// `filter` is kept but draws nothing of its own.
@preconcurrency @MainActor
open class CATransition: CAAnimation {
    open var type: CATransitionType = .fade
    open var subtype: CATransitionSubtype?
    open var startProgress: Float = 0
    open var endProgress: Float = 1
    open var filter: Any?

    public override init() { super.init() }

    override func _blankCopy() -> CAAnimation { CATransition() }
    override func _takeSettings(from other: CAAnimation) {
        super._takeSettings(from: other)
        guard let other = other as? CATransition else { return }
        type = other.type
        subtype = other.subtype
        startProgress = other.startProgress
        endProgress = other.endProgress
        filter = other.filter
    }

    override func entries(for layer: CALayer, window: ClosedRange<Double>) -> [UIViewAnimationGroup.Entry] {
        var entry = UIViewAnimationGroup.Entry(layer: layer, property: .transitionProgress,
                                               from: .scalar(Double(startProgress)), to: .scalar(Double(endProgress)))
        entry.start = window.lowerBound
        entry.end = window.upperBound
        entry.curve = window == 0...1 ? nil : curve
        return [entry]
    }

    /// The direction the new content arrives from, as a fraction of the layer's size along
    /// each axis (no subtype: from the left).
    var arrival: CGPoint {
        switch subtype {
        case .fromRight?: return CGPoint(x: 1, y: 0)
        case .fromTop?: return CGPoint(x: 0, y: -1)
        case .fromBottom?: return CGPoint(x: 0, y: 1)
        default: return CGPoint(x: -1, y: 0)
        }
    }
}

extension CALayer {
    /// The transition running on the layer, with its progress now (the latest added wins).
    func runningTransition() -> (transition: CATransition, picture: [DisplayCommand], progress: Double)? {
        guard !animatingGroups.isEmpty else { return nil }
        for group in animatingGroups.reversed() {
            guard let progress = group.presented(self, .transitionProgress)?.scalar,
                  let transition = explicitAnimations.values.first(where: { $0.group === group })?.animation as? CATransition else { continue }
            return (transition, group.transitionPicture, min(1, max(0, progress)))
        }
        return nil
    }

    /// The layer as it shows now, in its own space without its own transform: the picture a
    /// transition starts from.
    func transitionPicture() -> [DisplayCommand] {
        let committed = isCommitted
        defer { isCommitted = committed }
        let position = presented(.position, model: .point(self.position)).point
        let bounds = presented(.bounds, model: .rect(self.bounds)).rect
        let origin = CGPoint(x: position.x - bounds.width * anchorPoint.x, y: position.y - bounds.height * anchorPoint.y)
        var list = DisplayList()
        paint(into: &list, context: PaintContext(origin: CGPoint(x: -origin.x, y: -origin.y), scale: UIScreen.main.scale),
              style: view?.traitCollection.userInterfaceStyle ?? .light, untransformed: true)
        return list.commands
    }

    /// Paints the layer's body (`body`) as a running transition shows it at `rect`: the old
    /// picture and the new content, faded or slid by the progress. Without one, just the body.
    func paintTransition(into list: inout DisplayList, rect: CGRect, body: (inout DisplayList) -> Void) {
        guard let running = runningTransition() else { body(&list); return }
        let transition = running.transition, picture = running.picture, progress = running.progress
        let size = CGPoint(x: rect.width * transition.arrival.x, y: rect.height * transition.arrival.y)
        func old(at offset: CGPoint, opacity: Double) {
            guard !picture.isEmpty, opacity > 0 else { return }
            list.append(.save)
            list.append(.concat(CGAffineTransform(translationX: rect.minX + offset.x, y: rect.minY + offset.y)))
            if opacity < 1 { list.append(.beginGroup(opacity: opacity)) }
            list.commands.append(contentsOf: picture)
            if opacity < 1 { list.append(.endGroup) }
            list.append(.restore)
        }
        func new(at offset: CGPoint, opacity: Double) {
            guard opacity > 0 else { return }
            let moved = offset != .zero
            if moved {
                list.append(.save)
                list.append(.concat(CGAffineTransform(translationX: offset.x, y: offset.y)))
            }
            if opacity < 1 { list.append(.beginGroup(opacity: opacity)) }
            body(&list)
            if opacity < 1 { list.append(.endGroup) }
            if moved { list.append(.restore) }
        }
        let incoming = CGPoint(x: size.x * (1 - progress), y: size.y * (1 - progress))
        let outgoing = CGPoint(x: -size.x * progress, y: -size.y * progress)
        switch transition.type {
        case .moveIn:
            old(at: .zero, opacity: 1)
            new(at: incoming, opacity: 1)
        case .push:
            old(at: outgoing, opacity: 1)
            new(at: incoming, opacity: 1)
        case .reveal:
            new(at: .zero, opacity: 1)
            old(at: outgoing, opacity: 1)
        default:
            // A dissolve: the old picture and the new content add up (plus lighter) in a
            // group of their own, so each part shows at its share and nothing doubles.
            if progress >= 1 { body(&list); return }
            if progress <= 0 { old(at: .zero, opacity: 1); return }
            var inner = DisplayList()
            body(&inner)
            var oldList = DisplayList()
            oldList.commands = picture
            let extent = rect.union(inner.paintedExtent()).union(oldList.paintedExtent().offsetBy(dx: rect.minX, dy: rect.minY))
            list.append(.beginGroup(opacity: 1))
            old(at: .zero, opacity: 1 - progress)
            list.append(.beginBlend(.plusLighter, bounds: extent))
            list.append(.beginGroup(opacity: progress))
            list.commands.append(contentsOf: inner.commands)
            list.append(.endGroup)
            list.append(.endGroup)
            list.append(.endGroup)
        }
    }
}
