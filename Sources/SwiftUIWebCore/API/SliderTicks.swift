/// Ticks on an iOS 26 slider: `SliderTick`, the `SliderTickBuilder` that collects them, and the
/// `ForEach`-style content that makes one per element.
///
/// A slider draws a mark for each tick on its track. Tick labels are kept but not drawn yet
/// (decision 0021: approximated), and a press lands where the finger is, as without ticks.

/// A type that provides content for a `SliderTickBuilder`.
public protocol SliderTickContent<Value> {
    /// The slider's value type.
    associatedtype Value: BinaryFloatingPoint
    /// The ticks this content makes.
    associatedtype Body: RandomAccessCollection
    /// The value of this type's content.
    var body: Body { get }
}

/// The ticks some content makes, read through `body`.
func _sliderTicks<C: SliderTickContent>(_ content: C) -> [SliderTick<C.Value>] {
    content.body.compactMap { $0 as? SliderTick<C.Value> }
}

/// A mark on a slider's track at one value, with an optional label.
public struct SliderTick<V: BinaryFloatingPoint>: Comparable, Equatable, Identifiable, SliderTickContent {
    public typealias Value = V
    public typealias Body = [SliderTick<V>]

    /// The identity of a tick, derived from its value.
    public struct ID: Hashable {
        package let value: V
    }

    /// Where the tick sits.
    package let value: V
    /// The label, when the tick has one.
    package let label: AnyView?

    /// Creates a tick at a specific value.
    public init(_ value: V) {
        self.value = value
        self.label = nil
    }

    /// Creates a tick at a specific value with a label from a localized string key.
    @MainActor
    public init(_ value: V, _ titleKey: LocalizedStringKey) {
        self.value = value
        self.label = AnyView(Text(titleKey))
    }

    /// Creates a labeled tick at a specific value.
    @MainActor
    public init(_ value: V, @ViewBuilder label: () -> some View) {
        self.value = value
        self.label = AnyView(label())
    }

    /// The identity of a tick, derived from its value.
    public var id: ID { ID(value: value) }

    /// A tick is its own content.
    public var body: [SliderTick<V>] { [self] }

    public static func == (lhs: SliderTick<V>, rhs: SliderTick<V>) -> Bool { lhs.value == rhs.value }
    public static func < (lhs: SliderTick<V>, rhs: SliderTick<V>) -> Bool { lhs.value < rhs.value }
}

/// The ticks of a `SliderTickBuilder` block.
public struct TupleSliderTickContent<V: BinaryFloatingPoint>: SliderTickContent {
    public typealias Value = V
    public typealias TicksCollection = [SliderTick<V>]
    public typealias Body = TicksCollection

    /// The ticks, in the order the block lists them.
    public var value: TicksCollection

    package init(ticks: TicksCollection) { value = ticks }

    public var body: TicksCollection { value }
}

/// A tick per element of a collection.
public struct SliderTickContentForEach<Data: RandomAccessCollection, ID: Hashable, Content: SliderTickContent>: SliderTickContent {
    public typealias Value = Content.Value
    public typealias Body = [SliderTick<Content.Value>]

    package let data: Data
    package let content: (Data.Element) -> Content

    /// Creates a tick content per element of the data, identified by the key path.
    public init(_ data: Data, id: KeyPath<Data.Element, ID>, content: @escaping (Data.Element) -> Content) {
        self.data = data
        self.content = content
    }

    public var body: [SliderTick<Content.Value>] {
        var ticks: [SliderTick<Content.Value>] = []
        for element in data { ticks.append(contentsOf: _sliderTicks(content(element))) }
        return ticks
    }
}

extension SliderTickContentForEach where Data.Element: Identifiable, ID == Data.Element.ID {
    /// Creates a tick content per element of identifiable data.
    public init(_ data: Data, content: @escaping (Data.Element) -> Content) {
        self.data = data
        self.content = content
    }
}

/// One branch of an `if`/`else` in a `SliderTickBuilder` block. (SwiftUI returns
/// `_ConditionalContent` here; that type's `View` body is `Never`, so ticks get their own.)
public struct _ConditionalSliderTickContent<TrueContent: SliderTickContent, FalseContent: SliderTickContent>: SliderTickContent
    where TrueContent.Value == FalseContent.Value {
    public typealias Value = TrueContent.Value
    public typealias Body = [SliderTick<TrueContent.Value>]

    package let ticks: [SliderTick<TrueContent.Value>]

    public var body: [SliderTick<TrueContent.Value>] { ticks }
}

/// A result builder that collects `SliderTick`s for a `Slider`.
@resultBuilder
public struct SliderTickBuilder<V: BinaryFloatingPoint> {
    public static func buildExpression(_ content: some SliderTickContent<V>) -> some SliderTickContent<V> {
        TupleSliderTickContent(ticks: _sliderTicks(content))
    }

    public static func buildBlock() -> some SliderTickContent<V> {
        TupleSliderTickContent<V>(ticks: [])
    }

    public static func buildBlock(_ content: some SliderTickContent<V>) -> some SliderTickContent<V> {
        TupleSliderTickContent(ticks: _sliderTicks(content))
    }

    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent>(_ c0: C0, _ c1: C1) -> some SliderTickContent<V>
        where C0.Value == V, C1.Value == V {
        let parts: [[SliderTick<V>]] = [_sliderTicks(c0), _sliderTicks(c1)]
        return TupleSliderTickContent(ticks: Array(parts.joined()))
    }

    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent, C2: SliderTickContent>(_ c0: C0, _ c1: C1, _ c2: C2) -> some SliderTickContent<V>
        where C0.Value == V, C1.Value == V, C2.Value == V {
        let parts: [[SliderTick<V>]] = [_sliderTicks(c0), _sliderTicks(c1), _sliderTicks(c2)]
        return TupleSliderTickContent(ticks: Array(parts.joined()))
    }

    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent, C2: SliderTickContent, C3: SliderTickContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3) -> some SliderTickContent<V>
        where C0.Value == V, C1.Value == V, C2.Value == V, C3.Value == V {
        let parts: [[SliderTick<V>]] = [_sliderTicks(c0), _sliderTicks(c1), _sliderTicks(c2), _sliderTicks(c3)]
        return TupleSliderTickContent(ticks: Array(parts.joined()))
    }

    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent, C2: SliderTickContent, C3: SliderTickContent, C4: SliderTickContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4) -> some SliderTickContent<V>
        where C0.Value == V, C1.Value == V, C2.Value == V, C3.Value == V, C4.Value == V {
        let parts: [[SliderTick<V>]] = [_sliderTicks(c0), _sliderTicks(c1), _sliderTicks(c2), _sliderTicks(c3), _sliderTicks(c4)]
        return TupleSliderTickContent(ticks: Array(parts.joined()))
    }

    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent, C2: SliderTickContent, C3: SliderTickContent, C4: SliderTickContent, C5: SliderTickContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5) -> some SliderTickContent<V>
        where C0.Value == V, C1.Value == V, C2.Value == V, C3.Value == V, C4.Value == V, C5.Value == V {
        let parts: [[SliderTick<V>]] = [_sliderTicks(c0), _sliderTicks(c1), _sliderTicks(c2), _sliderTicks(c3), _sliderTicks(c4), _sliderTicks(c5)]
        return TupleSliderTickContent(ticks: Array(parts.joined()))
    }

    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent, C2: SliderTickContent, C3: SliderTickContent, C4: SliderTickContent, C5: SliderTickContent, C6: SliderTickContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6) -> some SliderTickContent<V>
        where C0.Value == V, C1.Value == V, C2.Value == V, C3.Value == V, C4.Value == V, C5.Value == V, C6.Value == V {
        let parts: [[SliderTick<V>]] = [_sliderTicks(c0), _sliderTicks(c1), _sliderTicks(c2), _sliderTicks(c3), _sliderTicks(c4), _sliderTicks(c5), _sliderTicks(c6)]
        return TupleSliderTickContent(ticks: Array(parts.joined()))
    }

    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent, C2: SliderTickContent, C3: SliderTickContent, C4: SliderTickContent, C5: SliderTickContent, C6: SliderTickContent, C7: SliderTickContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7) -> some SliderTickContent<V>
        where C0.Value == V, C1.Value == V, C2.Value == V, C3.Value == V, C4.Value == V, C5.Value == V, C6.Value == V, C7.Value == V {
        let parts: [[SliderTick<V>]] = [_sliderTicks(c0), _sliderTicks(c1), _sliderTicks(c2), _sliderTicks(c3), _sliderTicks(c4), _sliderTicks(c5), _sliderTicks(c6), _sliderTicks(c7)]
        return TupleSliderTickContent(ticks: Array(parts.joined()))
    }

    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent, C2: SliderTickContent, C3: SliderTickContent, C4: SliderTickContent, C5: SliderTickContent, C6: SliderTickContent, C7: SliderTickContent, C8: SliderTickContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8) -> some SliderTickContent<V>
        where C0.Value == V, C1.Value == V, C2.Value == V, C3.Value == V, C4.Value == V, C5.Value == V, C6.Value == V, C7.Value == V, C8.Value == V {
        let parts: [[SliderTick<V>]] = [_sliderTicks(c0), _sliderTicks(c1), _sliderTicks(c2), _sliderTicks(c3), _sliderTicks(c4), _sliderTicks(c5), _sliderTicks(c6), _sliderTicks(c7), _sliderTicks(c8)]
        return TupleSliderTickContent(ticks: Array(parts.joined()))
    }

    public static func buildBlock<C0: SliderTickContent, C1: SliderTickContent, C2: SliderTickContent, C3: SliderTickContent, C4: SliderTickContent, C5: SliderTickContent, C6: SliderTickContent, C7: SliderTickContent, C8: SliderTickContent, C9: SliderTickContent>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9) -> some SliderTickContent<V>
        where C0.Value == V, C1.Value == V, C2.Value == V, C3.Value == V, C4.Value == V, C5.Value == V, C6.Value == V, C7.Value == V, C8.Value == V, C9.Value == V {
        let parts: [[SliderTick<V>]] = [_sliderTicks(c0), _sliderTicks(c1), _sliderTicks(c2), _sliderTicks(c3), _sliderTicks(c4), _sliderTicks(c5), _sliderTicks(c6), _sliderTicks(c7), _sliderTicks(c8), _sliderTicks(c9)]
        return TupleSliderTickContent(ticks: Array(parts.joined()))
    }

    public static func buildEither<T, F>(first: T) -> _ConditionalSliderTickContent<T, F> where T.Value == V, F.Value == V {
        _ConditionalSliderTickContent(ticks: _sliderTicks(first))
    }

    public static func buildEither<T, F>(second: F) -> _ConditionalSliderTickContent<T, F> where T.Value == V, F.Value == V {
        _ConditionalSliderTickContent(ticks: _sliderTicks(second))
    }

    public static func buildIf<C: SliderTickContent>(_ content: C?) -> some SliderTickContent<V> where C.Value == V {
        TupleSliderTickContent(ticks: content.map { _sliderTicks($0) } ?? [])
    }
}
