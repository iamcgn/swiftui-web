/// View content that shows one of two possible children.
///
/// Produced by `ViewBuilder.buildEither` for `if`/`else` and `switch`. As in SwiftUI, the branch
/// is part of the view's identity: switching branches tears down the state of the old one.
@frozen
public struct _ConditionalContent<TrueContent, FalseContent> {
    @frozen
    @usableFromInline
    package enum Storage {
        case trueContent(TrueContent)
        case falseContent(FalseContent)
    }

    @usableFromInline
    package let storage: Storage

    @inlinable
    package init(storage: Storage) {
        self.storage = storage
    }
}

extension _ConditionalContent: View where TrueContent: View, FalseContent: View {
    public typealias Body = Never
}

/// `Optional` is a view when its wrapped type is, so `if` without `else` works in a builder.
/// A `nil` contributes nothing to the enclosing layout.
extension Optional: View where Wrapped: View {
    public typealias Body = Never
}

// Toolbar content and commands, as SwiftUI's `_ConditionalContent` and `Optional` are when their
// branches are: a custom toolbar content or commands type can return an optional item, or one of
// two, from its `body`, and either passes through the builders as any other content. The
// builders here erase an `if` to the items themselves, so these only change what a value of the
// type contributes: the branch it holds, or nothing for `nil`.

extension _ConditionalContent: ToolbarContent where TrueContent: ToolbarContent, FalseContent: ToolbarContent {
    public var body: Never { return fatalError("_ConditionalContent has no body") }
    nonisolated public var _toolbarItems: [_ToolbarItemData] {
        switch storage {
        case .trueContent(let content): return content._toolbarItems
        case .falseContent(let content): return content._toolbarItems
        }
    }
}

extension _ConditionalContent: CustomizableToolbarContent where TrueContent: CustomizableToolbarContent, FalseContent: CustomizableToolbarContent {}

extension _ConditionalContent: Commands where TrueContent: Commands, FalseContent: Commands {
    public var body: Never { fatalError("_ConditionalContent has no body") }
    nonisolated public var _commandMenus: [_CommandMenuData] {
        switch storage {
        case .trueContent(let content): return content._commandMenus
        case .falseContent(let content): return content._commandMenus
        }
    }
}

extension Optional: ToolbarContent where Wrapped: ToolbarContent {
    public var body: Never { return fatalError("Optional has no body") }
    nonisolated public var _toolbarItems: [_ToolbarItemData] {
        switch self {
        case .some(let content): return content._toolbarItems
        case .none: return []
        }
    }
}

extension Optional: CustomizableToolbarContent where Wrapped: CustomizableToolbarContent {}

extension Optional: Commands where Wrapped: Commands {
    public var body: Never { fatalError("Optional has no body") }
    nonisolated public var _commandMenus: [_CommandMenuData] {
        switch self {
        case .some(let content): return content._commandMenus
        case .none: return []
        }
    }
}
