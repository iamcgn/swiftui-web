import WebFoundation   // LocalizedStringResource

/// A control for selecting from a set of mutually exclusive values.
///
/// macOS geometry measured in `Docs/elements/Picker.md`: the default style is a pop-up button
/// (24 pt, the widest option plus 47.5), `.segmented` a row of equal segments (the widest option
/// plus 21, 24 pt tall), `.radioGroup` and `.inline` a column of 16 pt radio circles with
/// body-font labels; the label sits 8 pt before the control in the body font.
public struct Picker<Label: View, SelectionValue: Hashable, Content: View>: View {
    nonisolated(unsafe) package let label: Label
    nonisolated(unsafe) package let selection: Binding<SelectionValue>
    nonisolated(unsafe) package let content: Content
    /// `Picker(sources:)`: whether the sources disagree, read in `body` so a change to any
    /// source re-evaluates it; then no option is selected and the pop-up shows no value.
    package var mixed: _MixedCheck?
    /// What a menu picker shows for its value in place of the selected option
    /// (`currentValueLabel:`), nil to show the option.
    nonisolated(unsafe) package var currentValue: AnyView?

    /// The selection a mixed picker reports: matches no option.
    package struct _MixedSelection: Hashable, Sendable { package init() {} }

    /// The live check (a class so the runtime's field reflection ignores it).
    package final class _MixedCheck {
        package let isMixed: @MainActor () -> Bool
        package init(_ isMixed: @escaping @MainActor () -> Bool) { self.isMixed = isMixed }
    }

    /// Creates a picker that displays a custom label (nonisolated, as Apple's is, so an app's own
    /// `nonisolated` convenience initializer can call it).
    nonisolated public init(selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.label = label()
        self.selection = selection
        self.content = content()
    }

    /// Creates a picker with a label view given first (deprecated on Apple platforms, still in
    /// use).
    public init(selection: Binding<SelectionValue>, label: Label, @ViewBuilder content: () -> Content) {
        self.label = label
        self.selection = selection
        self.content = content()
    }

    @Environment(\.pickerStyle) private var style
    @Environment(\.labelsHidden) private var labelsHidden
    @Environment(\._formStyle) private var formStyle
    @Environment(\.platformProfile) private var profile
    @Environment(\._inMenu) private var inMenu
    @Environment(\._inListRow) private var inListRow
    @Environment(\._inSection) private var inSection

    public var body: some View {
        let selected = mixed?.isMixed() == true ? AnyHashable(_MixedSelection()) : AnyHashable(selection.wrappedValue)   // read here so observation tracks it
        let binding = selection
        let select = _PickerSelection { if let value = $0.base as? SelectionValue { binding.wrappedValue = value } }
        if inMenu {
            // Inside a menu the options are rows, the selected one checked (Docs/elements/Menu.md).
            _MenuPickerRows(content: AnyView(content), selected: selected, select: select)
        } else if profile.isIOS, inListRow, style is InlinePickerStyle {
            // iOS (ios/picker/form): in a form or list the options are rows, the selected one
            // checked. In a section the label is a row above them; outside one the picker is
            // a section of its own with the label as its header.
            if inSection {
                if !labelsHidden { label }
                _IOSInlinePickerRows(content: AnyView(content), selected: selected, select: select)
            } else if labelsHidden {
                Section { _IOSInlinePickerRows(content: AnyView(content), selected: selected, select: select) }
            } else {
                Section { _IOSInlinePickerRows(content: AnyView(content), selected: selected, select: select) } header: { label }
            }
        } else if profile.isIOS, inListRow, style is NavigationLinkPickerStyle {
            // iOS (ios/picker/form, ios/picker/link): a link row with the label, the selected
            // option in the secondary colour and the chevron; it pushes the options as a list
            // of checkable rows. With no stack to push onto the row is a disabled link's.
            NavigationLink {
                _IOSPickerPage(content: AnyView(content), selected: selected, select: select, label: AnyView(label))
            } label: {
                HStack(spacing: 0) {
                    label   // also under `labelsHidden` (iOS 27.2)
                    Spacer(minLength: PlatformMetrics.pickerLinkValueSpacing)
                    Group {
                        if let currentValue { currentValue } else { _PickerSelectedOption(content: AnyView(content), selected: selected) }
                    }
                    .foregroundStyle(.secondary)
                }
            }
        } else if formStyle == .grouped, !labelsHidden {
            _FormLabeledRow(label: AnyView(_ControlLabel(label: label, dimsWhenDisabled: false)),
                            content: AnyView(_PickerHost(label: nil, content: AnyView(content), selected: selected, select: select, style: style._kind, currentValue: currentValue,
                                                         spokenLabel: style._kind == .menu ? nil : AnyView(label))),
                            // macOS (form/grouped-controls): a segmented control sits on the label's baseline.
                            mode: style._kind == .segmented && !profile.isIOS ? .groupedBaseline : .grouped)
        } else {
            // Also a grouped form's picker without its label: it leads in the row (macOS 27.0.1).
            _PickerHost(label: labelsHidden ? nil : AnyView(label), content: AnyView(content), selected: selected, select: select, style: style._kind, currentValue: currentValue,
                        spokenLabel: labelsHidden && style._kind != .menu ? AnyView(label) : nil)
        }
    }
}

extension Picker where Label == SwiftUIWebCore.Label<Text, Image> {
    /// Creates a picker whose label is a title from a localized string key and a system symbol.
    nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content) { SwiftUIWebCore.Label(titleKey, systemImage: systemImage) }
    }

    /// Creates a picker whose label is a title from a string and a system symbol.
    @_disfavoredOverload
    nonisolated public init<S: StringProtocol>(_ title: S, systemImage: String, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content) { SwiftUIWebCore.Label(title, systemImage: systemImage) }
    }

    /// Creates a picker whose label is a title from a localized string resource and a system symbol.
    @_disfavoredOverload
    nonisolated public init(_ titleResource: LocalizedStringResource, systemImage: String, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content) { SwiftUIWebCore.Label(titleResource, systemImage: systemImage) }
    }
}

extension Picker where Label == Text {
    /// Creates a picker that generates its label from a localized string key.
    public init(_ titleKey: LocalizedStringKey, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content) { Text(titleKey) }
    }

    /// Creates a picker that generates its label from a string.
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content) { Text(title) }
    }

    /// Creates a picker whose label is a localized string resource (Mlem's search tab picker).
    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content) { Text(titleResource) }
    }
}

/// Type-erased selection setter (a class so the runtime's field reflection ignores it).
@MainActor
/// An inline picker's options as rows of an iOS form or list (ios/picker/form, iOS 27.2):
/// each option at the leading edge and, on the selected one, a checkmark in the accent at
/// the trailing edge; pressing a row selects it.
package struct _IOSInlinePickerRows: View {
    package let content: AnyView
    package let selected: AnyHashable
    package let select: _PickerSelection

    package var body: some View {
        let selected = selected, select = select
        ForEach(subviews: content) { option in
            let tag = option.containerValues.tag
            Button(action: { if let tag { select.select(tag) } }) {
                HStack(spacing: 0) {
                    option
                    Spacer(minLength: 0)
                    if let tag, tag == selected {
                        // The row's selected trait says it; the symbol isn't read as a word of its title.
                        Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(Color.accentColor)
                            .padding(.trailing, PlatformMetrics.pickerInlineCheckmarkInset)
                            .accessibilityHidden(true)
                    }
                }
            }
            .buttonStyle(.plain)
            // The checked row has the selected trait (iOS 27.2: VoiceOver reads "Selected").
            .accessibilityAddTraits(tag != nil && tag == selected ? .isSelected : [])
        }
    }
}

/// The page a navigation link picker pushes (iOS 27.2): the options as rows of a list, in the
/// sections they are written in, under the first text of the picker's label as an inline title.
/// Choosing an option goes back; the selected one again leaves the page as it is.
package struct _IOSPickerPage: View {
    package let content: AnyView
    package let selected: AnyHashable
    package let select: _PickerSelection
    package let label: AnyView
    @Environment(\.dismiss) private var dismiss

    package var body: some View {
        let selected = selected, select = select, dismiss = dismiss
        let choose = _PickerSelection { tag in
            guard tag != selected else { return }
            select.select(tag)
            dismiss()
        }
        List {
            ForEach(sections: content) { section in
                if section.header.isEmpty {
                    Section { _IOSInlinePickerRows(content: AnyView(section.content), selected: selected, select: choose) }
                } else {
                    Section { _IOSInlinePickerRows(content: AnyView(section.content), selected: selected, select: choose) } header: { section.header }
                }
            }
        }
        .modifier(_NavigationTitleModifier(title: "", label: label))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The selected option's view.
package struct _PickerSelectedOption: View {
    package let content: AnyView
    package let selected: AnyHashable

    package var body: some View {
        let selected = selected
        ForEach(subviews: content) { option in
            if option.containerValues.tag == selected { option }
        }
    }
}

package final class _PickerSelection {
    package let select: (AnyHashable) -> Void
    package init(_ select: @escaping (AnyHashable) -> Void) { self.select = select }
}

// MARK: - Picker(sources:)

extension Picker {
    /// Creates a picker that displays a custom label and manages the selection of several
    /// sources at once: the picker shows the value every source shares, or nothing when they
    /// differ, and a choice writes to every source.
    public init<C: RandomAccessCollection>(sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>,
                                           @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.init(selection: Self.shared(sources, selection), content: content, label: label)
    }

    /// The binding over several sources: their common value (the first's when they agree), and
    /// a write to all of them. Sources that disagree read as the first source's value with the
    /// `_mixed` flag set, so no option is marked selected.
    private static func shared<C: RandomAccessCollection>(_ sources: C, _ selection: KeyPath<C.Element, Binding<SelectionValue>>) -> Binding<SelectionValue> {
        let bindings = sources.map { $0[keyPath: selection] }
        return Binding(get: { bindings.first?.wrappedValue ?? bindings[0].wrappedValue },
                       set: { value in for binding in bindings { binding.wrappedValue = value } })
    }

    package static func isMixed<C: RandomAccessCollection>(_ sources: C, _ selection: KeyPath<C.Element, Binding<SelectionValue>>) -> _MixedCheck {
        let bindings = sources.map { $0[keyPath: selection] }
        return _MixedCheck {
            let values = bindings.map(\.wrappedValue)
            guard let first = values.first else { return false }
            return values.contains { $0 != first }
        }
    }
}

extension Picker where Label == Text {
    /// Creates a picker that manages the selection of several sources at once, labelled by a key.
    public init<C: RandomAccessCollection>(_ titleKey: LocalizedStringKey, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>,
                                           @ViewBuilder content: () -> Content) {
        self.init(sources: sources, selection: selection, content: content) { Text(titleKey) }
        mixed = Self.isMixed(sources, selection)
    }

    @_disfavoredOverload
    public init<S: StringProtocol, C: RandomAccessCollection>(_ title: S, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>,
                                                               @ViewBuilder content: () -> Content) {
        self.init(sources: sources, selection: selection, content: content) { Text(title) }
        mixed = Self.isMixed(sources, selection)
    }
}

/// The primitive a `Picker` resolves to (`PickerNode`).
public struct _PickerHost: View {
    package let label: AnyView?
    package let content: AnyView
    package let selected: AnyHashable
    package let select: _PickerSelection
    package let style: _PickerStyleKind
    /// The view a menu picker shows for its value in place of the selected option.
    package let currentValue: AnyView?
    /// The label assistive technology reads when `label` isn't shown.
    package let spokenLabel: AnyView?

    package init(label: AnyView?, content: AnyView, selected: AnyHashable, select: _PickerSelection, style: _PickerStyleKind, currentValue: AnyView? = nil, spokenLabel: AnyView? = nil) {
        self.label = label
        self.spokenLabel = spokenLabel
        self.content = content
        self.selected = selected
        self.select = select
        self.style = style
        self.currentValue = currentValue
    }

    public typealias Body = Never

    public static func _makeNode(_ context: _NodeContext<_PickerHost>) -> TypedNode<_PickerHost> {
        PickerNode(context)
    }
}

// MARK: - Current value labels and image labels

extension Picker {
    /// Creates a picker with a custom label that shows `currentValueLabel` as its value (a menu
    /// picker's button) in place of the selected option.
    nonisolated public init(selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label,
                            @ViewBuilder currentValueLabel: () -> some View) {
        self.init(selection: selection, content: content, label: label)
        currentValue = AnyView(currentValueLabel())
    }

    /// Creates a picker over several sources with a custom label and a current value label.
    public init<C: RandomAccessCollection>(sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>,
                                           @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label,
                                           @ViewBuilder currentValueLabel: () -> some View) {
        self.init(sources: sources, selection: selection, content: content, label: label)
        mixed = Self.isMixed(sources, selection)
        currentValue = AnyView(currentValueLabel())
    }
}

extension Picker where Label == Text {
    /// Creates a picker titled by a localized string key with a current value label.
    public init(_ titleKey: LocalizedStringKey, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content,
                @ViewBuilder currentValueLabel: () -> some View) {
        self.init(selection: selection, content: content, label: { Text(titleKey) }, currentValueLabel: currentValueLabel)
    }

    /// Creates a picker titled by a string with a current value label.
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content,
                                   @ViewBuilder currentValueLabel: () -> some View) {
        self.init(selection: selection, content: content, label: { Text(title) }, currentValueLabel: currentValueLabel)
    }

    /// Creates a picker titled by a localized string resource with a current value label.
    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content,
                @ViewBuilder currentValueLabel: () -> some View) {
        self.init(selection: selection, content: content, label: { Text(titleResource) }, currentValueLabel: currentValueLabel)
    }

    /// Creates a picker over several sources titled by a localized string key with a current value label.
    public init<C: RandomAccessCollection>(_ titleKey: LocalizedStringKey, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>,
                                           @ViewBuilder content: () -> Content, @ViewBuilder currentValueLabel: () -> some View) {
        self.init(sources: sources, selection: selection, content: content, label: { Text(titleKey) }, currentValueLabel: currentValueLabel)
    }

    /// Creates a picker over several sources titled by a string with a current value label.
    @_disfavoredOverload
    public init<S: StringProtocol, C: RandomAccessCollection>(_ title: S, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>,
                                                               @ViewBuilder content: () -> Content, @ViewBuilder currentValueLabel: () -> some View) {
        self.init(sources: sources, selection: selection, content: content, label: { Text(title) }, currentValueLabel: currentValueLabel)
    }
}

extension Picker where Label == SwiftUIWebCore.Label<Text, Image> {
    /// Creates a picker titled by a localized string key and a system symbol with a current value label.
    public init(_ titleKey: LocalizedStringKey, systemImage: String, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content,
                @ViewBuilder currentValueLabel: () -> some View) {
        self.init(selection: selection, content: content, label: { SwiftUIWebCore.Label(titleKey, systemImage: systemImage) }, currentValueLabel: currentValueLabel)
    }

    /// Creates a picker titled by a string and a system symbol with a current value label.
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, systemImage: String, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content,
                                   @ViewBuilder currentValueLabel: () -> some View) {
        self.init(selection: selection, content: content, label: { SwiftUIWebCore.Label(title, systemImage: systemImage) }, currentValueLabel: currentValueLabel)
    }

    /// Creates a picker titled by a localized string resource and a system symbol with a current value label.
    @_disfavoredOverload
    public init(_ titleResource: LocalizedStringResource, systemImage: String, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content,
                @ViewBuilder currentValueLabel: () -> some View) {
        self.init(selection: selection, content: content, label: { SwiftUIWebCore.Label(titleResource, systemImage: systemImage) }, currentValueLabel: currentValueLabel)
    }

    /// Creates a picker over several sources titled by a localized string key and a system symbol.
    public init<C: RandomAccessCollection>(_ titleKey: LocalizedStringKey, systemImage: String, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>,
                                           @ViewBuilder content: () -> Content) {
        self.init(sources: sources, selection: selection, content: content) { SwiftUIWebCore.Label(titleKey, systemImage: systemImage) }
        mixed = Self.isMixed(sources, selection)
    }

    /// Creates a picker over several sources titled by a string and a system symbol.
    @_disfavoredOverload
    public init<S: StringProtocol, C: RandomAccessCollection>(_ title: S, systemImage: String, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>,
                                                               @ViewBuilder content: () -> Content) {
        self.init(sources: sources, selection: selection, content: content) { SwiftUIWebCore.Label(title, systemImage: systemImage) }
        mixed = Self.isMixed(sources, selection)
    }

    /// Creates a picker over several sources titled by a localized string key and a system symbol, with a current value label.
    public init<C: RandomAccessCollection>(_ titleKey: LocalizedStringKey, systemImage: String, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>,
                                           @ViewBuilder content: () -> Content, @ViewBuilder currentValueLabel: () -> some View) {
        self.init(sources: sources, selection: selection, content: content, label: { SwiftUIWebCore.Label(titleKey, systemImage: systemImage) }, currentValueLabel: currentValueLabel)
    }

    /// Creates a picker over several sources titled by a string and a system symbol, with a current value label.
    @_disfavoredOverload
    public init<S: StringProtocol, C: RandomAccessCollection>(_ title: S, systemImage: String, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>,
                                                               @ViewBuilder content: () -> Content, @ViewBuilder currentValueLabel: () -> some View) {
        self.init(sources: sources, selection: selection, content: content, label: { SwiftUIWebCore.Label(title, systemImage: systemImage) }, currentValueLabel: currentValueLabel)
    }

    /// Creates a picker titled by a localized string key and an image of the app's asset catalogs.
    public init(_ titleKey: LocalizedStringKey, image: ImageResource, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content) { SwiftUIWebCore.Label(titleKey, image: image) }
    }

    /// Creates a picker titled by a string and an image of the app's asset catalogs.
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, image: ImageResource, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content) {
        self.init(selection: selection, content: content) { SwiftUIWebCore.Label(title, image: image) }
    }

    /// Creates a picker titled by a localized string key and an asset image, with a current value label.
    public init(_ titleKey: LocalizedStringKey, image: ImageResource, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content,
                @ViewBuilder currentValueLabel: () -> some View) {
        self.init(selection: selection, content: content, label: { SwiftUIWebCore.Label(titleKey, image: image) }, currentValueLabel: currentValueLabel)
    }

    /// Creates a picker titled by a string and an asset image, with a current value label.
    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, image: ImageResource, selection: Binding<SelectionValue>, @ViewBuilder content: () -> Content,
                                   @ViewBuilder currentValueLabel: () -> some View) {
        self.init(selection: selection, content: content, label: { SwiftUIWebCore.Label(title, image: image) }, currentValueLabel: currentValueLabel)
    }

    /// Creates a picker over several sources titled by a localized string key and an asset image.
    public init<C: RandomAccessCollection>(_ titleKey: LocalizedStringKey, image: ImageResource, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>,
                                           @ViewBuilder content: () -> Content) {
        self.init(sources: sources, selection: selection, content: content) { SwiftUIWebCore.Label(titleKey, image: image) }
        mixed = Self.isMixed(sources, selection)
    }

    /// Creates a picker over several sources titled by a string and an asset image.
    @_disfavoredOverload
    public init<S: StringProtocol, C: RandomAccessCollection>(_ title: S, image: ImageResource, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>,
                                                               @ViewBuilder content: () -> Content) {
        self.init(sources: sources, selection: selection, content: content) { SwiftUIWebCore.Label(title, image: image) }
        mixed = Self.isMixed(sources, selection)
    }

    /// Creates a picker over several sources titled by a localized string key and an asset image, with a current value label.
    public init<C: RandomAccessCollection>(_ titleKey: LocalizedStringKey, image: ImageResource, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>,
                                           @ViewBuilder content: () -> Content, @ViewBuilder currentValueLabel: () -> some View) {
        self.init(sources: sources, selection: selection, content: content, label: { SwiftUIWebCore.Label(titleKey, image: image) }, currentValueLabel: currentValueLabel)
    }

    /// Creates a picker over several sources titled by a string and an asset image, with a current value label.
    @_disfavoredOverload
    public init<S: StringProtocol, C: RandomAccessCollection>(_ title: S, image: ImageResource, sources: C, selection: KeyPath<C.Element, Binding<SelectionValue>>,
                                                               @ViewBuilder content: () -> Content, @ViewBuilder currentValueLabel: () -> some View) {
        self.init(sources: sources, selection: selection, content: content, label: { SwiftUIWebCore.Label(title, image: image) }, currentValueLabel: currentValueLabel)
    }
}

// MARK: - Tags

package struct TagKey: LayoutValueKey {
    package nonisolated(unsafe) static let defaultValue: AnyHashable? = nil
}

extension View {
    /// Sets the unique tag value of this view (the selection value of a picker option).
    /// Sets the unique tag value of this view, as an optional of its type too when
    /// `includeOptional` is set (so a `Picker` with an optional selection matches it).
    nonisolated public func tag<V: Hashable>(_ tag: V, includeOptional: Bool) -> some View {
        layoutValue(key: TagKey.self, value: includeOptional ? AnyHashable(Optional(tag)) : AnyHashable(tag))
    }

    nonisolated public func tag<V: Hashable>(_ tag: V) -> some View {
        layoutValue(key: TagKey.self, value: AnyHashable(tag))
    }
}

// MARK: - Styles

/// How a picker lays out and paints its options.
public enum _PickerStyleKind: Sendable {
    case menu, segmented, radioGroup
}

/// A type that specifies the appearance and interaction of all pickers within a view hierarchy.
public protocol PickerStyle: Sendable {
    var _kind: _PickerStyleKind { get }
}

/// The default picker style, based on the picker's context (a pop-up button on macOS).
public struct DefaultPickerStyle: PickerStyle {
    public init() {}
    public var _kind: _PickerStyleKind { .menu }
}

/// A picker style that presents the options as a menu when the user presses a button.
public struct MenuPickerStyle: PickerStyle {
    public init() {}
    public var _kind: _PickerStyleKind { .menu }
}

/// A picker style that presents the options in a segmented control.
public struct SegmentedPickerStyle: PickerStyle {
    public init() {}
    public var _kind: _PickerStyleKind { .segmented }
}

/// A picker style that presents the options as a group of radio buttons.
public struct RadioGroupPickerStyle: PickerStyle {
    public init() {}
    public var _kind: _PickerStyleKind { .radioGroup }
}

/// A picker style that presents the options in a row or column (radio buttons on macOS).
public struct InlinePickerStyle: PickerStyle {
    public init() {}
    public var _kind: _PickerStyleKind { .radioGroup }
}

/// A picker style that presents the options as a compact row. Outside a menu Apple draws it
/// as the segmented control on both platforms (picker/palette, macOS 27.0.1;
/// ios/picker/palette, iOS 27.2: the same frames and pixels as `.segmented`).
public struct PalettePickerStyle: PickerStyle {
    public init() {}
    public var _kind: _PickerStyleKind { .segmented }
}

/// A picker style that shows the selected option in a row that opens a list of the options
/// (iOS); here the options open as a menu from the row, as `menu` shows them.
public struct NavigationLinkPickerStyle: PickerStyle {
    public init() {}
    public var _kind: _PickerStyleKind { .menu }
}

/// A picker style that shows the options in a scrolling wheel (iOS); the options open as a
/// menu here, as `menu` shows them.
public struct WheelPickerStyle: PickerStyle {
    public init() {}
    public var _kind: _PickerStyleKind { .menu }
}

extension PickerStyle where Self == WheelPickerStyle {
    public static var wheel: WheelPickerStyle { WheelPickerStyle() }
}

extension PickerStyle where Self == DefaultPickerStyle {
    public static var automatic: DefaultPickerStyle { DefaultPickerStyle() }
}
extension PickerStyle where Self == MenuPickerStyle {
    public static var menu: MenuPickerStyle { MenuPickerStyle() }
}
extension PickerStyle where Self == SegmentedPickerStyle {
    public static var segmented: SegmentedPickerStyle { SegmentedPickerStyle() }
}
extension PickerStyle where Self == RadioGroupPickerStyle {
    public static var radioGroup: RadioGroupPickerStyle { RadioGroupPickerStyle() }
}
extension PickerStyle where Self == InlinePickerStyle {
    public static var inline: InlinePickerStyle { InlinePickerStyle() }
}
extension PickerStyle where Self == NavigationLinkPickerStyle {
    public static var navigationLink: NavigationLinkPickerStyle { NavigationLinkPickerStyle() }
}
extension PickerStyle where Self == PalettePickerStyle {
    public static var palette: PalettePickerStyle { PalettePickerStyle() }
}

package struct PickerStyleKey: EnvironmentKey {
    package static let defaultValue: any PickerStyle = DefaultPickerStyle()
}

extension EnvironmentValues {
    package var pickerStyle: any PickerStyle {
        get { self[PickerStyleKey.self] }
        set { self[PickerStyleKey.self] = newValue }
    }
}

extension View {
    /// Sets the style for pickers within this view.
    nonisolated public func pickerStyle<S: PickerStyle>(_ style: S) -> some View {
        environment(\.pickerStyle, style)
    }
}
