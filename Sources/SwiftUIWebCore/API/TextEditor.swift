// TextEditor (Docs/elements/TextEditor.md): the macOS multi-line text view. It fills its
// proposal and paints its text 5 pt in with the text view's tight line pitch; editing happens
// in the host's multi-line input (a `<textarea>` in the browser, typing in the native host).

import WebFoundation

/// The selected text of an editor (`TextEditor(text:selection:)`): a range of the text, or an
/// insertion point (an empty range).
public struct TextSelection: Hashable, Sendable {
    public enum Indices: Hashable, Sendable {
        case selection(Range<String.Index>)
        case multiSelection([Range<String.Index>])
    }
    public var indices: Indices
    /// Which side of a line break an insertion point sits on (kept; the page's input places it).
    public var affinity: TextSelectionAffinity = .automatic

    public init(range: Range<String.Index>) { indices = .selection(range) }
    public init(insertionPoint: String.Index) { indices = .selection(insertionPoint..<insertionPoint) }
    public init(ranges: [Range<String.Index>]) {
        indices = ranges.count == 1 ? .selection(ranges[0]) : .multiSelection(ranges)
    }

    /// Whether the selection is an insertion point.
    public var isInsertion: Bool {
        if case .selection(let range) = indices { return range.isEmpty }
        return false
    }

    /// The first (or only) range.
    package var range: Range<String.Index>? {
        switch indices {
        case .selection(let range): return range
        case .multiSelection(let ranges): return ranges.first
        }
    }
}

/// A view that can display and edit long-form text.
public struct TextEditor: View {
    package let text: Binding<String>
    package var selection: Binding<TextSelection?>?
    /// The attributed string a rich text editor edits, whose runs it paints in their colours.
    package var styled: Binding<AttributedString>?

    /// Creates a plain text editor.
    public init(text: Binding<String>) {
        self.text = text
        selection = nil
    }

    /// Creates an editor for rich text (iOS 26). The editor edits the string's characters: an
    /// edit replaces only the characters that changed, so text that is not edited keeps its
    /// attributes (a link stays on its words) and typed text comes in plain.
    public init(text: Binding<AttributedString>) {
        self.text = Binding(get: { String(text.wrappedValue.characters) },
                            set: { value in
                                guard value != String(text.wrappedValue.characters) else { return }
                                text.wrappedValue = Self.editing(text.wrappedValue, to: value)
                            })
        selection = nil
        styled = text
    }

    /// The runs of `styled` that paint differently from plain text, after `formatting`'s
    /// constraints: their ranges in `plain` (the same characters) and their colour and underline.
    static func styleRuns(_ styled: AttributedString, in plain: String,
                          formatting: _AttributedTextFormattingConstraints?) -> [_EditorStyleRun] {
        var runs: [_EditorStyleRun] = []
        var index = plain.startIndex
        for run in styled.runs {
            let count = styled[run.range].characters.count
            let start = index
            let end = plain.index(index, offsetBy: count, limitedBy: plain.endIndex) ?? plain.endIndex
            index = end
            var attributes = run.attributes
            formatting?.constrain(&attributes)
            let color = attributes[_SwiftUIForegroundColorAttribute.self]
            let underline = attributes[_SwiftUIUnderlineStyleAttribute.self]
            guard start < end, color != nil || underline != nil else { continue }
            runs.append(_EditorStyleRun(range: start..<end, color: color, underline: underline))
        }
        return runs
    }

    /// `styled` with its characters changed to `value`: the characters the two share at the
    /// start and at the end keep their runs, and the ones between become `value`'s, plain.
    static func editing(_ styled: AttributedString, to value: String) -> AttributedString {
        let old = Array(styled.characters), new = Array(value)
        var prefix = 0
        while prefix < old.count, prefix < new.count, old[prefix] == new[prefix] { prefix += 1 }
        var suffix = 0
        while suffix < old.count - prefix, suffix < new.count - prefix,
              old[old.count - 1 - suffix] == new[new.count - 1 - suffix] { suffix += 1 }
        var edited = styled
        let lower = edited.index(edited.startIndex, offsetByCharacters: prefix)
        let upper = edited.index(edited.startIndex, offsetByCharacters: old.count - suffix)
        edited.replaceSubrange(lower..<upper, with: AttributedString(String(new[prefix..<(new.count - suffix)])))
        return edited
    }

    /// Creates an editor whose selection follows (and sets) `selection`.
    public init(text: Binding<String>, selection: Binding<TextSelection?>) {
        self.text = text
        self.selection = selection
    }

    @Environment(\.textEditorStyle) private var style
    @Environment(\._attributedTextFormatting) private var formatting
    @Environment(\._scrollContentBackground) private var contentBackground
    @Environment(\._findNavigatorPresented) private var findPresented
    @Environment(\._findDisabled) private var findDisabled
    @State private var findQuery = ""
    @State private var replaceQuery = ""
    @State private var replacing = false
    @State private var match = 0

    /// Set on the copy a custom style's configuration carries, so it draws the editor itself
    /// instead of asking the style again.
    nonisolated(unsafe) package var _fromStyleConfiguration = false

    public var body: some View {
        if !_fromStyleConfiguration && !style._isSystemStyle {
            _styledBody(style)
        } else {
            _editorBody
        }
    }

    /// The editor drawn through an app's style, which gets the standard editor as its content.
    private func _styledBody(_ style: some TextEditorStyle) -> AnyView {
        var editor = self
        editor._fromStyleConfiguration = true
        return AnyView(style.makeBody(configuration: TextEditorStyleConfiguration(content: AnyView(editor))))
    }

    @ViewBuilder private var _editorBody: some View {
        // Read the text (and the selection) here so observation tracks the model they come from.
        let value = text.wrappedValue
        let selected = selection?.wrappedValue
        let presented = !findDisabled && findPresented?.wrappedValue == true
        let matches = presented ? _FindBar.matches(of: findQuery, in: value) : []
        let runs = styled.map { Self.styleRuns($0.wrappedValue, in: value, formatting: formatting) } ?? []
        ZStack(alignment: .top) {
            _TextEditorHost(text: text, value: value, selection: selection, selected: selected, paintsBackground: contentBackground != .hidden && style._paintsBackground,
                            topInset: presented ? (replacing ? 2 * _FindBar.height : _FindBar.height) : 0,
                            highlights: matches, currentMatch: matches.indices.contains(match) ? match : nil, styleRuns: runs)
            if presented {
                _FindBar(query: $findQuery, replacement: $replaceQuery, replacing: $replacing, match: $match, matchCount: matches.count,
                         done: { findPresented?.wrappedValue = false },
                         replace: { replacement in
                             guard matches.indices.contains(match) else { return }
                             var copy = value
                             copy.replaceSubrange(matches[match], with: replacement)
                             text.wrappedValue = copy
                         })
            }
        }
    }
}

package struct FindNavigatorPresentedKey: EnvironmentKey { package static let defaultValue: Binding<Bool>? = nil }
package struct FindDisabledKey: EnvironmentKey { package static let defaultValue = false }
package struct ReplaceDisabledKey: EnvironmentKey { package static let defaultValue = false }

extension EnvironmentValues {
    package var _findNavigatorPresented: Binding<Bool>? {
        get { self[FindNavigatorPresentedKey.self] }
        set { self[FindNavigatorPresentedKey.self] = newValue }
    }
    package var _findDisabled: Bool {
        get { self[FindDisabledKey.self] }
        set { self[FindDisabledKey.self] = newValue }
    }
    package var _replaceDisabled: Bool {
        get { self[ReplaceDisabledKey.self] }
        set { self[ReplaceDisabledKey.self] = newValue }
    }
}

extension View {
    /// Presents the find navigator of the text editors inside: a bar at the editor's top (32 pt,
    /// measured: a search field, previous/next, Done and a Replace checkbox, 17 pt controls 8 in
    /// from the top) that highlights the matches and steps through them.
    nonisolated public func findNavigator(isPresented: Binding<Bool>) -> some View {
        environment(\._findNavigatorPresented, isPresented)
    }

    /// Prevents the find navigator from being presented (and the Find commands).
    nonisolated public func findDisabled(_ isDisabled: Bool = true) -> some View {
        environment(\._findDisabled, isDisabled)
    }

    /// Hides the Replace part of the find navigator.
    nonisolated public func replaceDisabled(_ isDisabled: Bool = true) -> some View {
        environment(\._replaceDisabled, isDisabled)
    }
}

/// The find navigator's bar over an editor (macOS 27.0.1, read from `texteditor/corners`): a
/// 32 pt band ending in a soft shadow, its controls 20 pt tall, 8 pt from the top, with 11 pt
/// text: a capsule search field 8 → 118 inside a 1 pt border, previous/next 126 → 168.5, Done
/// 176.5 → 224, the Replace checkbox from 232. A Replace row repeats the band below with the
/// replacement field and a button (not measured).
package struct _FindBar: View {
    package static let height: CGFloat = 32
    @Binding var query: String
    @Binding var replacement: String
    @Binding var replacing: Bool
    @Binding var match: Int
    let matchCount: Int
    let done: @MainActor @Sendable () -> Void
    let replace: @MainActor @Sendable (String) -> Void
    @Environment(\._replaceDisabled) private var replaceDisabled

    private static let edge: [(height: CGFloat, alpha: Double)] = [(1.5, 1), (2, 3), (1, 7), (0.5, 15), (0.5, 34), (0.5, 26)]

    /// The small grey buttons' ground: black at 20/255 (235 over white), no edge.
    static var ground: some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color.black.opacity(20.0 / 255))
    }

    /// The capsule field: a 1 pt border of the same grey outside a 20 pt white one.
    static func field(_ title: String, text: Binding<String>, leading: CGFloat) -> some View {
        TextField(title, text: text, prompt: Text(title).foregroundStyle(.secondary)).textFieldStyle(.plain).font(.system(size: 11))
            .padding(.leading, leading).padding(.trailing, 8)
            .frame(width: 110, height: 20)
            .background(Capsule().inset(by: -0.5).stroke(Color.black.opacity(20.0 / 255), lineWidth: 1))
    }

    /// The ranges of `query` in `text` (case-insensitive, as the text view finds; stdlib only,
    /// there is no `range(of:options:)` on wasm).
    package static func matches(of query: String, in text: String) -> [Range<String.Index>] {
        guard !query.isEmpty else { return [] }
        let needle = Array(query.lowercased())
        let haystack = Array(text.lowercased())
        let indices = Array(text.indices) + [text.endIndex]
        guard haystack.count == indices.count - 1, needle.count <= haystack.count else { return [] }
        var result: [Range<String.Index>] = []
        var i = 0
        while i + needle.count <= haystack.count {
            if Array(haystack[i..<(i + needle.count)]) == needle {
                result.append(indices[i]..<indices[i + needle.count])
                i += needle.count
            } else {
                i += 1
            }
        }
        return result
    }

    package var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                Color.white
                Self.field("Find", text: $query, leading: 24).offset(x: 8, y: 8)
                Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(.secondary).frame(width: 12, height: 20).offset(x: 13, y: 8)
                Image(systemName: "chevron.down").font(.system(size: 6, weight: .semibold)).foregroundStyle(.secondary).frame(width: 6, height: 20).offset(x: 23.5, y: 8)
                HStack(spacing: 0) {
                    Button(action: { if matchCount > 0 { match = (match - 1 + matchCount) % matchCount } }) {
                        Image(systemName: "chevron.left").font(.system(size: 11)).foregroundStyle(.tertiary).frame(width: 21.25, height: 20)
                    }
                    .buttonStyle(.plain)
                    Button(action: { if matchCount > 0 { match = (match + 1) % matchCount } }) {
                        Image(systemName: "chevron.right").font(.system(size: 11)).foregroundStyle(.tertiary).frame(width: 21.25, height: 20)
                    }
                    .buttonStyle(.plain)
                }
                .background(Rectangle().fill(Color.black.opacity(55.0 / 235)).frame(width: 1, height: 12).offset(x: 0.75))
                .background(Self.ground)
                .offset(x: 126, y: 8)
                Button(action: done) { Text("Done").font(.system(size: 11)).frame(width: 47.5, height: 20) }
                    .buttonStyle(.plain)
                    .background(Self.ground)
                    .offset(x: 176.5, y: 8)
                if !replaceDisabled {
                    Toggle("Replace", isOn: $replacing).toggleStyle(.checkbox).font(.system(size: 11)).controlSize(.small).offset(x: 232, y: 11)
                }
            }
            .frame(height: Self.height)
            .overlay(alignment: .top) {
                // The band's soft bottom edge, 28.5 → 34.5: greys read from texteditor/corners.
                VStack(spacing: 0) {
                    ForEach(Self.edge.indices, id: \.self) { i in
                        Rectangle().fill(Color.black.opacity(Self.edge[i].alpha / 255)).frame(height: Self.edge[i].height)
                    }
                }
                .offset(y: 28.5)
                .allowsHitTesting(false)
            }
            if replacing && !replaceDisabled {
                ZStack(alignment: .topLeading) {
                    Color.white
                    Self.field("Replace", text: $replacement, leading: 8).offset(x: 8, y: 8)
                    Button(action: { replace(replacement) }) { Text("Replace").font(.system(size: 11)).padding(.horizontal, 10).frame(height: 20) }
                        .buttonStyle(.plain)
                        .background(Self.ground)
                        .offset(x: 126, y: 8)
                }
                .frame(height: Self.height)
            }
        }
    }
}

/// A specification for the appearance and interaction of a text editor.
@MainActor @preconcurrency
public protocol TextEditorStyle {
    /// A view that represents the body of a text editor.
    associatedtype Body: View
    /// The properties of a text editor.
    typealias Configuration = TextEditorStyleConfiguration
    /// Creates a view that represents the body of a text editor.
    @ViewBuilder func makeBody(configuration: Configuration) -> Body
    var _paintsBackground: Bool { get }
    /// Whether this is one of the system styles, which the editor draws itself.
    var _isSystemStyle: Bool { get }
}

extension TextEditorStyle {
    public var _paintsBackground: Bool { true }
    public var _isSystemStyle: Bool { false }
}

/// The properties of a text editor: the standard editor, which a style places in its body.
public struct TextEditorStyleConfiguration {
    package let content: AnyView
    package init(content: AnyView) { self.content = content }
}

/// The default text editor style (a white background on macOS).
public struct AutomaticTextEditorStyle: TextEditorStyle {
    public init() {}
    public var _paintsBackground: Bool { true }
    public var _isSystemStyle: Bool { true }

    public func makeBody(configuration: TextEditorStyleConfiguration) -> Body { Body(configuration: configuration) }

    /// The standard editor drawn in the automatic style.
    public struct Body: View {
        let configuration: TextEditorStyleConfiguration
        public var body: some View { configuration.content.environment(\.textEditorStyle, AutomaticTextEditorStyle()) }
    }
}

/// A text editor style with no decoration.
public struct PlainTextEditorStyle: TextEditorStyle {
    public init() {}
    public var _paintsBackground: Bool { false }
    public var _isSystemStyle: Bool { true }

    public func makeBody(configuration: TextEditorStyleConfiguration) -> Body { Body(configuration: configuration) }

    /// The standard editor drawn with no decoration.
    public struct Body: View {
        let configuration: TextEditorStyleConfiguration
        public var body: some View { configuration.content.environment(\.textEditorStyle, PlainTextEditorStyle()) }
    }
}

extension TextEditorStyle where Self == AutomaticTextEditorStyle {
    public static var automatic: AutomaticTextEditorStyle { AutomaticTextEditorStyle() }
}
extension TextEditorStyle where Self == PlainTextEditorStyle {
    public static var plain: PlainTextEditorStyle { PlainTextEditorStyle() }
}

package struct TextEditorStyleKey: EnvironmentKey {
    package nonisolated(unsafe) static let defaultValue: any TextEditorStyle = MainActor.assumeIsolated { AutomaticTextEditorStyle() }
}

package struct ScrollContentBackgroundKey: EnvironmentKey {
    package static let defaultValue = Visibility.automatic
}

extension EnvironmentValues {
    package var textEditorStyle: any TextEditorStyle {
        get { self[TextEditorStyleKey.self] }
        set { self[TextEditorStyleKey.self] = newValue }
    }

    /// `scrollContentBackground`: whether scrollable content (the text editor here) paints its
    /// default background.
    package var _scrollContentBackground: Visibility {
        get { self[ScrollContentBackgroundKey.self] }
        set { self[ScrollContentBackgroundKey.self] = newValue }
    }
}

extension View {
    /// Sets the style for text editors within this view.
    nonisolated public func textEditorStyle<S: TextEditorStyle>(_ style: S) -> some View {
        environment(\.textEditorStyle, style)
    }

    /// Specifies the visibility of the background for scrollable views within this view (the
    /// text editor honours it; lists and scroll views keep their backgrounds).
    nonisolated public func scrollContentBackground(_ visibility: Visibility) -> some View {
        environment(\._scrollContentBackground, visibility)
    }
}

/// A run of a rich text editor's text that paints in its own colour or with an underline.
package struct _EditorStyleRun: Equatable, @unchecked Sendable {
    package let range: Range<String.Index>
    package let color: Color?
    package let underline: Text.LineStyle?
}

/// The primitive (`TextEditorNode`).
public struct _TextEditorHost: View {
    package let text: Binding<String>
    package let value: String
    package var selection: Binding<TextSelection?>?
    /// The selection's value as the body read it (so a change re-evaluates the node).
    package let selected: TextSelection?
    package let paintsBackground: Bool
    /// The find navigator's bar above the text.
    package let topInset: CGFloat
    /// The find navigator's matches, highlighted in the text; the current one stronger.
    package let highlights: [Range<String.Index>]
    package let currentMatch: Int?
    /// A rich text editor's runs that paint in their own colour or underlined.
    package let styleRuns: [_EditorStyleRun]

    package init(text: Binding<String>, value: String, selection: Binding<TextSelection?>? = nil, selected: TextSelection? = nil, paintsBackground: Bool,
                 topInset: CGFloat = 0, highlights: [Range<String.Index>] = [], currentMatch: Int? = nil, styleRuns: [_EditorStyleRun] = []) {
        self.text = text
        self.value = value
        self.selection = selection
        self.selected = selected
        self.paintsBackground = paintsBackground
        self.topInset = topInset
        self.highlights = highlights
        self.currentMatch = currentMatch
        self.styleRuns = styleRuns
    }

    public typealias Body = Never
    public static func _makeNode(_ context: _NodeContext<_TextEditorHost>) -> TypedNode<_TextEditorHost> {
        TextEditorNode(context)
    }
}
