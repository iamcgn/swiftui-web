extension IDView where Content: View {
    @MainActor
    public static func _makeNode(_ context: _NodeContext<IDView<Content, ID>>) -> TypedNode<IDView<Content, ID>> {
        IDNode(context)
    }
}

/// Rebuilds its content when the identifier changes, transitioning the old content out and the
/// new in under an animation. Transparent to layout.
@MainActor
package final class IDNode<Content: View, ID: Hashable>: TypedNode<IDView<Content, ID>> {
    package private(set) var child: TypedNode<Content>!

    init(_ context: _NodeContext<IDView<Content, ID>>) {
        super.init(view: context.view, parent: context.parent, runtime: context.runtime,
                   environment: context.environment)
        child = Content._makeNode(_NodeContext(view: context.view.content, parent: self, environment: context.environment))
    }

    override package func update(view: IDView<Content, ID>, environment: EnvironmentValues, force: Bool) {
        let idChanged = self.view.id != view.id
        self.view = view
        self.environment = environment
        clearNeedsUpdate()
        if idChanged {
            // A new identity is a new view: SwiftUI removes the old one and inserts the new one,
            // so under an animation the old one runs its removal transition and the new one its
            // insertion transition, as the branches of an `if` do; with none the old one goes at
            // once. The new content is made (and a representable in it updated) before the old
            // one is unmounted, as SwiftUI does (ios/representable/lifecycle `swap`:
            // coordinator2, make2, update2, then dismantle1).
            let old = child
            child = Content._makeNode(_NodeContext(view: view.content, parent: self, environment: environment))
            if let old { retire(old) }
            noteInserted(child)
        } else {
            child.update(view: view.content, environment: environment, force: force)
        }
    }

    override package var structuralChildren: [ViewNode] { [child] }
    override package var layoutChildren: [ViewNode] { child.layoutChildren }
    override package var nodeDescription: String { "ID(\(view.id))" }
}
