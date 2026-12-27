// Preferences flow bottom-up: a node's value for a key is what it writes, else the reduction
// of its structural children's values. Observers are evaluated after every layout pass.

extension ViewNode {
    /// The nearest ancestor (including self) that names `space`, if any.
    package func ancestorCoordinateSpace(_ space: CoordinateSpace) -> ViewNode? {
        // `.scrollView`: the nearest scroll view, whose frame is its visible area; with an axis,
        // the nearest that scrolls along it.
        var scrollName: _ScrollViewCoordinateSpaceName?
        if case .named(let name) = space { scrollName = name.base as? _ScrollViewCoordinateSpaceName }
        var node: ViewNode? = scrollName != nil ? parent : self
        while let current = node {
            if let scrollName {
                if let scroll = current as? any _ScrollViewport {
                    guard let axis = scrollName.axis else { return current }
                    if scroll.axes.contains(axis == .horizontal ? .horizontal : .vertical) { return current }
                }
            } else if let named = current as? _NamedCoordinateSpace, named.coordinateSpace == space { return current }
            node = current.parent
        }
        return nil
    }

    /// This node's frame expressed in `space`.
    package func frame(in space: CoordinateSpace) -> CGRect {
        switch space {
        case .local:
            return CGRect(origin: .zero, size: frame.size)
        case .global:
            return CGRect(origin: .zero, size: frame.size).applying(transformToRoot)
        case .named:
            let mine = transformToRoot
            guard let ancestor = ancestorCoordinateSpace(space) else { return CGRect(origin: .zero, size: frame.size).applying(mine) }
            let theirs = ancestor.transformToRoot
            guard theirs.a * theirs.d - theirs.b * theirs.c != 0 else { return CGRect(origin: .zero, size: frame.size).applying(mine) }
            return CGRect(origin: .zero, size: frame.size).applying(mine.concatenating(theirs.inverted()))
        }
    }

    /// What takes a point in this node's own coordinates to the root's: its placers' origins
    /// and the geometry effects above it (an offset, a scale, a turn, an affine projection), so
    /// a frame read in a space outside an effect is the box of where the view is drawn, as
    /// SwiftUI reports it (measured, position/geometry-forms). The node's own effect does not
    /// count: the frame of a scaled view is the unscaled one. A projection with perspective is
    /// left out.
    package var transformToRoot: CGAffineTransform {
        var result = CGAffineTransform(translationX: frame.minX, y: frame.minY)
        var ancestor = layoutParent
        while let node = ancestor, node.parent != nil || node.layoutParent != nil {
            if let projection = node.hitTestProjection {
                if projection.isAffine {
                    result = result.concatenating(CGAffineTransform(a: projection.m11, b: projection.m12, c: projection.m21, d: projection.m22,
                                                                    tx: projection.m31, ty: projection.m32))
                }
            } else {
                result = result.concatenating(node.hitTestTransform)
            }
            let shift = node.hitTestOffset
            result = result.concatenating(CGAffineTransform(translationX: node.frame.minX + shift.x, y: node.frame.minY + shift.y))
            ancestor = node.layoutParent
        }
        return result
    }
}

@MainActor
package protocol _NamedCoordinateSpace: AnyObject {
    var coordinateSpace: CoordinateSpace { get }
}

@MainActor
package final class PreferenceWritingNode<Content: View, K: PreferenceKey>: UnaryLayoutModifierNode<Content, _PreferenceWritingModifier<K>> {
    override package func transformPreference<Key: PreferenceKey>(_ key: Key.Type, _ value: Key.Value?) -> Key.Value? {
        if Key.self == K.self { return modifier.value as? Key.Value }
        return value
    }
}

@MainActor
package final class PreferenceTransformNode<Content: View, K: PreferenceKey>: UnaryLayoutModifierNode<Content, _PreferenceTransformModifier<K>> {
    override package func transformPreference<Key: PreferenceKey>(_ key: Key.Type, _ value: Key.Value?) -> Key.Value? {
        guard Key.self == K.self else { return value }
        var current = (value as? K.Value) ?? K.defaultValue
        modifier.transform(&current)
        return current as? Key.Value
    }
}

/// Observes a subtree's preference value after each layout pass.
@MainActor
package protocol _PreferenceObserver: AnyObject {
    var isMounted: Bool { get }
    func evaluatePreference()
}

@MainActor
package final class PreferenceActionNode<Content: View, K: PreferenceKey>:
    UnaryLayoutModifierNode<Content, _PreferenceActionModifier<K>>, _PreferenceObserver where K.Value: Equatable
{
    private var lastValue: K.Value?

    override package init(_ context: _NodeContext<ModifiedContent<Content, _PreferenceActionModifier<K>>>) {
        super.init(context)
        runtime.preferenceObservers.append(WeakObserver(self))
    }

    package func evaluatePreference() {
        let value = child.preferenceValue(for: K.self) ?? K.defaultValue
        guard value != lastValue else { return }
        lastValue = value
        modifier.action(value)
    }
}

package struct WeakObserver {
    package weak var node: (any _PreferenceObserver)?
    package init(_ node: any _PreferenceObserver) { self.node = node }
}

/// Transparent modifier node that names a coordinate space.
@MainActor
package final class CoordinateSpaceNode<Content: View, Name: Hashable>:
    UnaryLayoutModifierNode<Content, _CoordinateSpaceModifier<Name>>, _NamedCoordinateSpace
{
    package var coordinateSpace: CoordinateSpace {
        if let space = modifier.name as? CoordinateSpace { return space }
        return .named(AnyHashable(modifier.name))
    }
}

/// Fills its proposal and builds its content from the resulting size during layout.
@MainActor
package final class GeometryReaderNode<Content: View>: LayoutNode<GeometryReader<Content>> {
    override package var readsGeometry: Bool { true }
    /// A reader takes the whole frame under a safe-area inset and reports the inset
    /// (`proxy.safeAreaInsets`), placing its content in the safe part (`position/safe-area-geometry`).
    override package var extendsIntoSafeArea: Bool { true }
    package private(set) var child: TypedNode<Content>?

    package init(_ context: _NodeContext<GeometryReader<Content>>) {
        super.init(view: context.view, parent: context.parent, runtime: context.runtime, environment: context.environment)
    }

    override package func computeSizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        proposal.replacingUnspecifiedDimensions(by: .unspecifiedIdeal)
    }

    override package func layoutContents(proposal: ProposedViewSize) {
        let proxy = GeometryProxy(node: self, size: frame.size)
        let content = view.content(proxy)
        if let child {
            child.update(view: content, environment: environment, force: true)
        } else {
            child = Content._makeNode(_NodeContext(view: content, parent: self, environment: environment))
        }
        let safe = safeAreaOverlap
        let childProposal = ProposedViewSize(width: max(0, frame.width - safe.leading - safe.trailing), height: max(0, frame.height - safe.top - safe.bottom))
        for node in child!.layoutChildren {
            node.place(at: CGPoint(x: safe.leading, y: safe.top), anchor: .topLeading, proposal: childProposal, by: self)
        }
    }

    override package var structuralChildren: [ViewNode] { child.map { [$0] } ?? [] }
    override package var paintedChildren: [ViewNode] { child?.layoutChildren ?? [] }
    override package var nodeDescription: String { "GeometryReader" }
}

/// Node for `anchorPreference` and `transformAnchorPreference`: the anchor is taken from this
/// node's frame in the root's coordinates when the preference is read (after the content is
/// placed), so a reader converting it with `GeometryProxy` gets the view's current geometry.
@MainActor
package final class AnchorPreferenceNode<Content: View, A, K: PreferenceKey>: UnaryLayoutModifierNode<Content, _AnchorPreferenceModifier<A, K>> {
    override package func transformPreference<Key: PreferenceKey>(_ key: Key.Type, _ value: Key.Value?) -> Key.Value? {
        guard Key.self == K.self else { return value }
        let anchor = modifier.source.make(frame.size, transformToRoot)
        switch modifier.write {
        case .set(let transform):
            return transform(anchor) as? Key.Value
        case .transform(let transform):
            var current = (value as? K.Value) ?? K.defaultValue
            transform(&current, anchor)
            return current as? Key.Value
        }
    }

    override package var nodeDescription: String { "AnchorPreference" }
}

/// Node for `overlayPreferenceValue` and `backgroundPreferenceValue`: once the content is
/// placed, the layer is rebuilt from the content's value of the key (anchors in it resolve
/// against the frames just laid out), proposed the content's size and aligned within it.
@MainActor
package final class PreferenceValueLayerNode<Content: View, K: PreferenceKey, Layer: View>:
    UnaryLayoutModifierNode<Content, _PreferenceValueLayerModifier<K, Layer>>
{
    package private(set) var layer: TypedNode<Layer>!

    override package init(_ context: _NodeContext<ModifiedContent<Content, _PreferenceValueLayerModifier<K, Layer>>>) {
        super.init(context)
        layer = Layer._makeNode(_NodeContext(view: modifier.transform(currentValue), parent: self, environment: context.environment))
    }

    /// The content's value of the key.
    private var currentValue: K.Value { child.preferenceValue(for: K.self) ?? K.defaultValue }

    override package func update(view: ModifiedContent<Content, _PreferenceValueLayerModifier<K, Layer>>, environment: EnvironmentValues, force: Bool) {
        super.update(view: view, environment: environment, force: force)
        layer.update(view: modifier.transform(currentValue), environment: environment, force: force)
    }

    override package func placeTarget(_ target: ViewNode, in bounds: CGRect, proposal: ProposedViewSize, by placer: ViewNode) {
        super.placeTarget(target, in: bounds, proposal: proposal, by: placer)
        guard target === targets.first else { return }
        layer.update(view: modifier.transform(currentValue), environment: environment, force: false)
        let alignment = modifier.alignment
        let own = target.dimensions(in: proposal)
        placer.placeLayerGroup(layer.layoutChildren, in: bounds,
                               container: ViewDimensions(size: bounds.size, explicit: own.explicit, resolver: own.resolver), alignment: alignment)
    }

    override package func paintTarget(_ target: ViewNode, in node: ViewNode, into list: inout DisplayList, context: PaintContext) {
        let layerNodes = target === targets.first ? layer.layoutChildren : []
        if !modifier.isOverlay {
            for layerNode in layerNodes { layerNode.paint(into: &list, context: context.child(at: layerNode.presentedFrame)) }
        }
        super.paintTarget(target, in: node, into: &list, context: context)
        if modifier.isOverlay {
            for layerNode in layerNodes { layerNode.paint(into: &list, context: context.child(at: layerNode.presentedFrame)) }
        }
    }

    override package var structuralChildren: [ViewNode] {
        guard let layer else { return [child] }
        return [child, layer]
    }
    override package var nodeDescription: String { modifier.isOverlay ? "PreferenceOverlay" : "PreferenceBackground" }
}
