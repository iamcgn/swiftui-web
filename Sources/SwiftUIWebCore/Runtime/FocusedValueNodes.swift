// Focused values runtime (API/FocusedValues.swift): `focusedValue` nodes register their writers;
// the runtime composes the values for the focused node's ancestry (scene values first, then the
// ancestors from the outermost in) and invalidates the views that read them when focus or a
// writer changes.

@MainActor
package final class FocusedValueNode<Content: View>: TypedNode<ModifiedContent<Content, _FocusedValueModifier>> {
    package private(set) var child: TypedNode<Content>!

    init(_ context: _NodeContext<ModifiedContent<Content, _FocusedValueModifier>>) {
        super.init(view: context.view, parent: context.parent, runtime: context.runtime, environment: context.environment)
        child = Content._makeNode(_NodeContext(view: context.view.content, parent: self, environment: context.environment))
        runtime.focusedValueNodes.append(WeakNode(node: self))
        runtime.focusedValuesDidChange()
    }

    override package func update(view: ModifiedContent<Content, _FocusedValueModifier>, environment: EnvironmentValues, force: Bool) {
        var before = FocusedValues()
        write(into: &before)
        let wasScene = isScene
        self.view = view
        self.environment = environment
        clearNeedsUpdate()
        child.update(view: view.content, environment: environment, force: force)
        var after = FocusedValues()
        write(into: &after)
        // Observers rebuild only when what this view publishes changed: an observer that is an
        // ancestor re-publishes the same value each time it updates, which must not loop.
        if wasScene != isScene || !before._hasSameValues(as: after) { runtime.focusedValuesDidChange() }
    }

    package var isScene: Bool { view.modifier.scene }
    package func write(into values: inout FocusedValues) { view.modifier.writer.write(&values) }

    override package func unmount() {
        runtime.focusedValueNodes.removeAll { $0.node === self || $0.node == nil }
        super.unmount()
        runtime.focusedValuesDidChange()
    }

    override package var structuralChildren: [ViewNode] { [child] }
    override package var layoutChildren: [ViewNode] { child.layoutChildren }
    override package var nodeDescription: String { "FocusedValue" }
}

@MainActor package protocol _FocusedValueProviding: AnyObject {
    var isScene: Bool { get }
    func write(into values: inout FocusedValues)
}
extension FocusedValueNode: _FocusedValueProviding {}

extension Runtime {
    /// The values the focused view and its ancestors export, under the scene values.
    public var focusedValues: FocusedValues {
        var values = FocusedValues()
        let providers = focusedValueNodes.compactMap { $0.node as? (ViewNode & _FocusedValueProviding) }
        for provider in providers where provider.isScene { provider.write(into: &values) }
        guard let focusedIdentifier, let focused = interactiveNode(semanticsIdentifier: focusedIdentifier) else { return values }
        var chain: [ViewNode & _FocusedValueProviding] = []
        var node: ViewNode? = focused
        while let current = node {
            if let provider = current as? (ViewNode & _FocusedValueProviding), !provider.isScene { chain.append(provider) }
            node = current.parent
        }
        for provider in chain.reversed() { provider.write(into: &values) }
        return values
    }

    /// A view reading focused values: invalidated when focus or a writer changes.
    package func registerFocusedValueObserver(_ node: ViewNode) {
        if !focusedValueObservers.contains(where: { $0.node === node }) { focusedValueObservers.append(WeakNode(node: node)) }
    }

    package func focusedValuesDidChange() {
        focusedValueObservers.removeAll { $0.node == nil }
        for entry in focusedValueObservers { entry.node?.invalidate() }
    }
}

extension FocusedValues {
    /// Whether both hold the same keys with equal values: Equatable values by `==`, objects by
    /// identity. Any other value counts as changed.
    package func _hasSameValues(as other: FocusedValues) -> Bool {
        guard values.count == other.values.count else { return false }
        for (key, value) in values {
            guard let otherValue = other.values[key], _focusedValueEqual(value, otherValue) else { return false }
        }
        return true
    }
}

private func _focusedValueEqual(_ lhs: Any, _ rhs: Any) -> Bool {
    if let lhs = lhs as? any Equatable { return lhs._focusedValueIsEqual(to: rhs) }
    if type(of: lhs) is AnyClass, type(of: rhs) is AnyClass { return (lhs as AnyObject) === (rhs as AnyObject) }
    return false
}

private extension Equatable {
    func _focusedValueIsEqual(to other: Any) -> Bool { (other as? Self).map { $0 == self } ?? false }
}
