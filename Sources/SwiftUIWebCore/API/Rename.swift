/// Renaming: `RenameButton` runs the environment's `rename` action, which `renameAction(_:)`
/// sets and an iOS navigation bar sets for its title menu when the title is a binding
/// (`navigationTitle(_: Binding<String>)`): the title turns into a field that edits the binding.

/// An action that starts renaming something, read from the environment as `rename`.
public struct RenameAction {
    package let action: @MainActor () -> Void
    package init(_ action: @escaping @MainActor () -> Void) { self.action = action }

    /// Starts the rename.
    @MainActor public func callAsFunction() { action() }
}

package struct RenameActionKey: EnvironmentKey {
    package nonisolated(unsafe) static let defaultValue: RenameAction? = nil
}

extension EnvironmentValues {
    /// The rename action that `RenameButton` runs (nil: the button is disabled).
    public package(set) var rename: RenameAction? {
        get { self[RenameActionKey.self] }
        set { self[RenameActionKey.self] = newValue }
    }
}

/// A button that triggers a standard rename action: it runs the environment's `rename` and is
/// disabled where none is set.
public struct RenameButton<Label: View>: View {
    @Environment(\.rename) private var rename
    private let label: Label

    public var body: some View {
        let rename = rename
        Button { rename?() } label: { label }
            .disabled(rename == nil)
    }
}

extension RenameButton where Label == SwiftUIWebCore.Label<Text, Image> {
    /// Creates a rename button titled "Rename" with a pencil.
    public init() {
        label = SwiftUIWebCore.Label("Rename", systemImage: "pencil")
    }
}

extension View {
    /// Sets a closure to run for the rename action.
    nonisolated public func renameAction(_ action: @escaping () -> Void) -> some View {
        nonisolated(unsafe) let action = action
        return environment(\.rename, RenameAction { action() })
    }

    /// Sets the rename action in the environment to update focus state: renaming focuses the
    /// view bound to `isFocused`.
    nonisolated public func renameAction(_ isFocused: FocusState<Bool>.Binding) -> some View {
        nonisolated(unsafe) let isFocused = isFocused
        return environment(\.rename, RenameAction { isFocused.wrappedValue = true })
    }
}
