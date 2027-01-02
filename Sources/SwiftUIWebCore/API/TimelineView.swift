#if os(WASI)
import WebFoundation   // never full Foundation on wasm: it links ICU (decisions 0006, 0017)
#else
import Foundation
#endif

/// A view that updates according to a schedule that you provide (`Docs/elements/TimelineView.md`).
///
/// Periodic, explicit, every-minute and custom schedules wake through a main-actor `Task`
/// sleeping until the next date (on wasm the JavaScript event loop's own timers drive
/// `Task.sleep`); the `.animation` schedule re-renders on every host frame. Foundation's
/// `Timer`/`RunLoop` do not fire on wasm, so nothing here depends on them. The content renders
/// with the schedule's latest date at or before now, and a view whose environment has
/// `isLuminanceReduced` set runs in the `.lowFrequency` mode.
public struct TimelineView<Schedule: TimelineSchedule, Content: View>: View {
    package let schedule: Schedule
    package let content: _TimelineContentBox<Content>

    /// Creates a new timeline view that uses the given schedule.
    public init(_ schedule: Schedule, @ViewBuilder content: @escaping (Context) -> Content) {
        self.schedule = schedule
        self.content = _TimelineContentBox(content)
    }

    /// Information passed to a timeline view's content callback.
    public typealias Context = TimelineViewDefaultContext

    public typealias Body = Never

    public static func _makeNode(_ context: _NodeContext<TimelineView<Schedule, Content>>) -> TypedNode<TimelineView<Schedule, Content>> {
        TimelineNode(context)
    }
}

/// Information passed to a timeline view's content callback.
public struct TimelineViewDefaultContext {
    /// The date from the schedule that triggered the callback.
    public let date: Date
    /// The rate at which the timeline updates the view.
    public let cadence: Cadence

    /// A rate at which timeline views can update the content they display.
    public enum Cadence: Comparable, Sendable { case live, seconds, minutes }

    package init(date: Date, cadence: Cadence) {
        self.date = date
        self.cadence = cadence
    }

    /// Resets any views the timeline rendered ahead of time. A page renders each entry as it
    /// comes, so there is nothing kept to reset.
    public func invalidateTimelineContent() {}
}

/// Holds a timeline view's content builder (a class so the runtime's field reflection ignores it).
package final class _TimelineContentBox<Content: View> {
    package let make: (TimelineViewDefaultContext) -> Content
    package init(_ make: @escaping (TimelineViewDefaultContext) -> Content) { self.make = make }
}

// MARK: - Schedules

/// A type that provides a sequence of dates for use as a schedule.
public protocol TimelineSchedule {
    associatedtype Entries: Sequence where Entries.Element == Date
    /// Provides a sequence of dates starting around a given date.
    func entries(from startDate: Date, mode: TimelineScheduleMode) -> Entries
}

/// Options for how the timeline view updates its content.
public enum TimelineScheduleMode: Sendable {
    case normal, lowFrequency
}

/// A schedule for updating a timeline view at regular intervals.
public struct PeriodicTimelineSchedule: TimelineSchedule, Sendable {
    package let start: Date
    package let interval: TimeInterval

    public init(from startDate: Date, by interval: TimeInterval) {
        start = startDate
        self.interval = max(interval, 0.001)
    }

    public struct Entries: Sequence, IteratorProtocol, Sendable {
        var next_: Date
        let interval: TimeInterval
        public mutating func next() -> Date? {
            let current = next_
            next_ = next_.addingTimeInterval(interval)
            return current
        }
    }

    public func entries(from startDate: Date, mode: TimelineScheduleMode) -> Entries {
        // From the period's boundary at or before `startDate` (never before the schedule's own
        // start), so that a timeline showing at any moment renders the entry it is in: the
        // first render of `.periodic(from: .now, by:)` is its start date (timeline/basic), as
        // every-minute's is the start of the current minute.
        let elapsed = startDate.timeIntervalSince(start)
        let steps = elapsed <= 0 ? 0 : (elapsed / interval).rounded(.down)
        return Entries(next_: start.addingTimeInterval(steps * interval), interval: interval)
    }
}

/// A schedule for updating a timeline view at the start of every minute.
public struct EveryMinuteTimelineSchedule: TimelineSchedule, Sendable {
    /// The dates of the schedule: the start of the minute holding the start date, then the
    /// start of every minute after it.
    public struct Entries: Sequence, IteratorProtocol, Sendable {
        package var next_: Date
        public mutating func next() -> Date? {
            defer { next_ = next_.addingTimeInterval(60) }
            return next_
        }
    }

    public init() {}
    public func entries(from startDate: Date, mode: TimelineScheduleMode) -> Entries {
        let seconds = startDate.timeIntervalSinceReferenceDate
        return Entries(next_: Date(timeIntervalSinceReferenceDate: (seconds / 60).rounded(.down) * 60))
    }
}

/// A schedule for updating a timeline view at explicit points in time.
public struct ExplicitTimelineSchedule<Entries: Sequence>: TimelineSchedule where Entries.Element == Date {
    package let dates: Entries
    public init(_ dates: Entries) { self.dates = dates }
    public func entries(from startDate: Date, mode: TimelineScheduleMode) -> Entries { dates }
}

/// A pausable schedule of dates updating at a frequency no more quickly than the provided interval.
public struct AnimationTimelineSchedule: TimelineSchedule, Sendable {
    package let minimumInterval: Double?
    package let paused: Bool

    public init(minimumInterval: Double? = nil, paused: Bool = false) {
        self.minimumInterval = minimumInterval
        self.paused = paused
    }

    public func entries(from startDate: Date, mode: TimelineScheduleMode) -> Entries {
        Entries(next_: startDate, interval: minimumInterval ?? 1.0 / 60)
    }

    /// The dates of an animation schedule: one per frame, no closer than its minimum interval.
    public struct Entries: Sequence, IteratorProtocol, Sendable {
        var next_: Date
        let interval: TimeInterval
        public mutating func next() -> Date? {
            let current = next_
            next_ = next_.addingTimeInterval(interval)
            return current
        }
    }
}

/// Where a schedule stands at `now`: its latest entry at or before `now` (nil when every entry
/// it gives is later) and its first entry after `now` that is no earlier than `earliest` (nil
/// when it has run out). The walk is bounded, so a sequence that repeats a past date forever
/// or lists a great many of them cannot hold the main actor.
package func _timelineStep<S: TimelineSchedule>(_ schedule: S, at now: Date, notBefore earliest: Date? = nil,
                                                mode: TimelineScheduleMode) -> (current: Date?, next: Date?) {
    var current: Date?
    var iterator = schedule.entries(from: now, mode: mode).makeIterator()
    var steps = 0
    while steps < 100_000, let entry = iterator.next() {
        steps += 1
        if entry <= now { current = entry; continue }
        if let earliest, entry < earliest { continue }
        return (current, entry)
    }
    return (current, nil)
}

/// A type-erased schedule (the runtime's view of any schedule).
public struct AnyTimelineSchedule: TimelineSchedule {
    package let base: any TimelineSchedule
    package init<S: TimelineSchedule>(_ schedule: S) { base = schedule }
    public func entries(from startDate: Date, mode: TimelineScheduleMode) -> [Date] {
        var result: [Date] = []
        var iterator = (base.entries(from: startDate, mode: mode) as any Sequence).makeIterator()
        while result.count < 2, let next = iterator.next() as? Date { result.append(next) }
        return result
    }
}

extension TimelineSchedule where Self == PeriodicTimelineSchedule {
    public static func periodic(from startDate: Date, by interval: TimeInterval) -> PeriodicTimelineSchedule {
        PeriodicTimelineSchedule(from: startDate, by: interval)
    }
}
extension TimelineSchedule where Self == EveryMinuteTimelineSchedule {
    public static var everyMinute: EveryMinuteTimelineSchedule { EveryMinuteTimelineSchedule() }
}
extension TimelineSchedule where Self == AnimationTimelineSchedule {
    public static var animation: AnimationTimelineSchedule { AnimationTimelineSchedule() }
    public static func animation(minimumInterval: Double? = nil, paused: Bool = false) -> AnimationTimelineSchedule {
        AnimationTimelineSchedule(minimumInterval: minimumInterval, paused: paused)
    }
}
extension TimelineSchedule {
    public static func explicit<S: Sequence>(_ dates: S) -> ExplicitTimelineSchedule<S> where Self == ExplicitTimelineSchedule<S>, S.Element == Date {
        ExplicitTimelineSchedule(dates)
    }
}
