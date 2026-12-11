// Tips that take turns: `TipGroup` shows one tip of several at a time (the first that may show,
// or each in order once the one before it is done), and `AnyTip` holds a tip of any type.
import WebFoundation
import SwiftUI

/// A tip of any type, answering as the tip it wraps.
public struct AnyTip: Tip {
    /// A tip's identifier.
    public typealias ID = String
    let base: any Tip

    public init(_ tip: any Tip) {
        base = (tip as? AnyTip)?.base ?? tip
    }

    public var id: String { base.id }
    public var title: Text { base.title }
    public var message: Text? { base.message }
    public var image: Image? { base.image }
    public var actions: [Tips.Action] { base.actions }
    public var rules: [Tips.Rule] { base.rules }
    public var options: [any TipOption] { base.options }
}

/// Several tips that show one at a time.
@MainActor
public final class TipGroup {
    /// Which of the group's tips shows.
    public struct Priority: Hashable, Sendable {
        let inOrder: Bool
        /// The first tip that may show.
        public static let firstAvailable = Priority(inOrder: false)
        /// Each tip in turn: a tip shows once every tip before it is invalidated.
        public static let ordered = Priority(inOrder: true)
    }

    @resultBuilder
    public enum TipsBuilder {
        public static func buildExpression(_ tip: some Tip) -> [any Tip] { [tip] }
        public static func buildExpression(_ tips: [any Tip]) -> [any Tip] { tips }
        public static func buildBlock(_ components: [any Tip]...) -> [any Tip] { components.flatMap { $0 } }
        public static func buildOptional(_ component: [any Tip]?) -> [any Tip] { component ?? [] }
        public static func buildEither(first component: [any Tip]) -> [any Tip] { component }
        public static func buildEither(second component: [any Tip]) -> [any Tip] { component }
        public static func buildArray(_ components: [[any Tip]]) -> [any Tip] { components.flatMap { $0 } }
        public static func buildLimitedAvailability(_ component: [any Tip]) -> [any Tip] { component }
    }

    let priority: Priority
    let tips: [any Tip]

    public init(_ priority: Priority = .firstAvailable, @TipsBuilder _ tips: () -> [any Tip]) {
        self.priority = priority
        self.tips = tips()
    }

    /// The tip that shows now, if any.
    public var currentTip: (any Tip)? {
        _ = _TipsObserver.shared.revision
        return Self.current(in: tips, priority: priority)
    }

    /// The tip that shows, as it changes (the current one first).
    public var currentTipUpdates: AsyncStream<(any Tip)?> {
        let tips = tips, priority = priority
        let ids = _TipStore.shared.updates { TipGroup.current(in: tips, priority: priority)?.id }
        return AsyncStream { continuation in
            let task = Task {
                for await id in ids { continuation.yield(id.flatMap { id in tips.first { $0.id == id } }) }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    nonisolated static func current(in tips: [any Tip], priority: Priority) -> (any Tip)? {
        for tip in tips {
            switch tip.status {
            case .available: return tip
            case .pending where priority.inOrder: return nil
            case .pending, .invalidated: continue
            }
        }
        return nil
    }
}
