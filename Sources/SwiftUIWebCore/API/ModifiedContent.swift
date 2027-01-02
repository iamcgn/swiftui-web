import WebFoundation   // IndexSet on wasm
#if !os(WASI)
import Foundation
#endif
/// A value with a modifier applied to it.
@frozen
public struct ModifiedContent<Content, Modifier> {
    /// The content that the modifier transforms into a new view or new view modifier.
    public var content: Content

    /// The view modifier.
    public var modifier: Modifier

    /// A structure that the defines the content and modifier needed to produce a new view or view
    /// modifier.
    @inlinable
    public init(content: Content, modifier: Modifier) {
        self.content = content
        self.modifier = modifier
    }
}

extension ModifiedContent: View where Content: View, Modifier: ViewModifier {
    public typealias Body = Never
}

extension ModifiedContent: ViewModifier where Content: ViewModifier, Modifier: ViewModifier {
    public typealias Body = Never
}

extension ModifiedContent: Equatable where Content: Equatable, Modifier: Equatable {}

/// A modified `ForEach` is still dynamic content, as SwiftUI's is: its data is the content's, and
/// an edit action set on it (`ForEach(...) { }.modifier(M()).onDelete { }`) goes to the content,
/// where a list reads it through the modifier.
extension ModifiedContent: DynamicViewContent where Content: DynamicViewContent, Modifier: ViewModifier {
    public var data: Content.Data { content.data }

    public func _droppingBetweenRows(_ drop: _ForEachDrop) -> ModifiedContent<Content, Modifier> {
        ModifiedContent(content: content._droppingBetweenRows(drop), modifier: modifier)
    }

    public func _deletingRows(_ action: ((IndexSet) -> Void)?) -> ModifiedContent<Content, Modifier> {
        ModifiedContent(content: content._deletingRows(action), modifier: modifier)
    }

    public func _movingRows(_ action: ((IndexSet, Int) -> Void)?) -> ModifiedContent<Content, Modifier> {
        ModifiedContent(content: content._movingRows(action), modifier: modifier)
    }

    public func _reordering(in collection: AnyHashable) -> ModifiedContent<Content, Modifier> {
        ModifiedContent(content: content._reordering(in: collection), modifier: modifier)
    }
}
