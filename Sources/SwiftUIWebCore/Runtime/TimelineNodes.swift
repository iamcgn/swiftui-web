#if os(WASI)
import WebFoundation   // never full Foundation on wasm: it links ICU (decisions 0006, 0017)
#else
import Foundation
#endif

// TimelineView runtime: renders its content for the schedule's current date and wakes for the
// next scheduled date with a main-actor Task (the animation schedule re-renders every host frame).
// While the host is hidden (`Runtime.hostIsVisible` false: a background tab, a miniaturised
// window) a timeline pauses — its wakes land without re-rendering and the animation schedule
// leaves the frame clock — and renders the current date once the host shows again (sw-timeline).

@MainActor
package protocol _FrameSubscriber: AnyObject {
    /// Called once per host frame while animations are advanced.
    func frameDidAdvance()
}

@MainActor
package final class TimelineNode<Schedule: TimelineSchedule, Content: View>: TypedNode<TimelineView<Schedule, Content>>, _FrameSubscriber {
    package private(set) var child: TypedNode<Content>!
    package private(set) var date = Date()
    private var wake: Task<Void, Never>?
    /// The mode the pending wake was found in: a change of mode finds the next date again.
    private var wakeMode: TimelineScheduleMode?
    private var isAnimation: Bool { view.schedule is AnimationTimelineSchedule }
    private var isPaused: Bool { (view.schedule as? AnimationTimelineSchedule)?.paused ?? false }
    private var lastFrameDate: Date?

    /// A wake that landed while the host was hidden: the content is stale until it shows.
    private var missedWhileHidden = false

    /// SwiftUI runs its timelines in the low-frequency mode while the display is dimmed for
    /// Always On, which is also when it sets `isLuminanceReduced`; a page is never dimmed, so
    /// this is the mode only under a view (or a preview) that sets the value itself.
    private var mode: TimelineScheduleMode { environment.isLuminanceReduced ? .lowFrequency : .normal }

    /// The context's cadence follows the mode, not the schedule: live while the display is
    /// normal, whatever the schedule, and seconds in the low-frequency mode, where the timeline
    /// updates no more than once a second.
    private var cadence: TimelineViewDefaultContext.Cadence { mode == .lowFrequency ? .seconds : .live }

    init(_ context: _NodeContext<TimelineView<Schedule, Content>>) {
        super.init(view: context.view, parent: context.parent, runtime: context.runtime, environment: context.environment)
        date = currentDate(at: Date())
        child = Content._makeNode(_NodeContext(view: makeContent(), parent: self, environment: context.environment))
        runtime.registerTimeline(self)
        scheduleNext()
    }

    /// The schedule's latest date at or before `now`, or `now` itself when the schedule has
    /// none yet (the animation schedule's date is always the frame's). So `.everyMinute` renders
    /// the start of the minute, and an explicit schedule whose dates have all passed renders its
    /// last one once and stops.
    private func currentDate(at now: Date) -> Date {
        guard !isAnimation else { return now }
        return _timelineStep(view.schedule, at: now, mode: mode).current ?? now
    }

    /// The host hid or showed: a hidden timeline stops, a shown one that missed wakes renders now.
    package func hostVisibilityChanged() {
        if runtime.hostIsVisible {
            if missedWhileHidden || isAnimation {
                missedWhileHidden = false
                date = currentDate(at: Date())
                invalidate()
            }
        } else if isAnimation {
            runtime.unsubscribeFrames(self)
        }
    }

    private func makeContent() -> Content {
        view.content.make(TimelineViewDefaultContext(date: date, cadence: cadence))
    }

    override package func update(view: TimelineView<Schedule, Content>, environment: EnvironmentValues, force: Bool) {
        self.view = view
        self.environment = environment
        clearNeedsUpdate()
        child.update(view: makeContent(), environment: environment, force: force)
        scheduleNext()
    }

    /// The re-render for a new date, from a wake or a frame.
    override package func performUpdate() {
        clearNeedsUpdate()
        child.update(view: makeContent(), environment: environment, force: false)
        scheduleNext()
    }

    private func scheduleNext() {
        if isAnimation {
            wake?.cancel(); wake = nil; wakeMode = nil
            if isPaused || !runtime.hostIsVisible { runtime.unsubscribeFrames(self) } else { runtime.subscribeFrames(self) }
            return
        }
        let mode = self.mode
        guard wake == nil || wakeMode != mode else { return }
        wake?.cancel(); wake = nil
        // The first date after both now and the rendered one; in the low-frequency mode, none
        // sooner than a second after the rendered date.
        let now = Date()
        let after = max(now, date)
        let earliest: Date? = mode == .lowFrequency ? date.addingTimeInterval(1) : nil
        guard let next = _timelineStep(view.schedule, at: after, notBefore: earliest, mode: mode).next else { return }
        wakeMode = mode
        // A far date is slept towards a day at a time (a sleep's nanoseconds are a UInt64).
        let delay = min(max(0, next.timeIntervalSince(now)), 86_400)
        wake = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            self.wake = nil
            guard self.runtime.hostIsVisible else { self.missedWhileHidden = true; return }
            let woken = Date()
            guard woken.addingTimeInterval(0.001) >= next else { self.scheduleNext(); return }
            // The latest entry by now: a wake that came late (a busy or suspended page) skips
            // the dates it missed rather than rendering each of them in turn.
            let current = _timelineStep(self.view.schedule, at: max(woken, next), mode: mode).current
            self.date = max(current ?? next, next)
            self.invalidate()
        }
    }

    package func frameDidAdvance() {
        var minimum = (view.schedule as? AnimationTimelineSchedule)?.minimumInterval ?? 0
        if mode == .lowFrequency { minimum = max(minimum, 1) }
        let now = Date()
        if let last = lastFrameDate, now.timeIntervalSince(last) < minimum { return }
        lastFrameDate = now
        date = now
        invalidate()
    }

    override package func unmount() {
        wake?.cancel()
        wake = nil
        runtime.unsubscribeFrames(self)
        runtime.unregisterTimeline(self)
        super.unmount()
    }

    override package var structuralChildren: [ViewNode] { [child] }
    override package var layoutChildren: [ViewNode] { child.layoutChildren }
    override package var nodeDescription: String { "TimelineView" }
}

/// What the runtime tells timelines about the host's visibility.
@MainActor
package protocol _TimelineObserving: AnyObject {
    func hostVisibilityChanged()
}

extension TimelineNode: _TimelineObserving {}

extension Runtime {
    package func registerTimeline(_ node: any _TimelineObserving) {
        timelines.removeAll { $0.node == nil }
        timelines.append(WeakTimeline(node: node))
    }

    package func unregisterTimeline(_ node: any _TimelineObserving) {
        timelines.removeAll { $0.node === node || $0.node == nil }
    }

    /// The host hid or showed: every timeline hears (`hostIsVisible`).
    package func hostVisibilityChangedForTimelines() {
        for entry in timelines { entry.node?.hostVisibilityChanged() }
    }
}

package struct WeakTimeline {
    package weak var node: (any _TimelineObserving)?
}

extension Runtime {
    package func subscribeFrames(_ subscriber: any _FrameSubscriber) {
        if !frameSubscribers.contains(where: { $0.subscriber === subscriber }) {
            frameSubscribers.append(WeakFrameSubscriber(subscriber: subscriber))
            // A frame, for the subscriber's first tick; whatever else is pending brings its own layout.
            requestRepaint()
        }
    }

    package func unsubscribeFrames(_ subscriber: any _FrameSubscriber) {
        frameSubscribers.removeAll { $0.subscriber === subscriber || $0.subscriber == nil }
    }

    /// Advances frame subscribers (timeline views on the animation schedule); returns whether any remain.
    package func advanceFrameSubscribers() -> Bool {
        frameSubscribers.removeAll { $0.subscriber == nil }
        for entry in frameSubscribers { entry.subscriber?.frameDidAdvance() }
        return !frameSubscribers.isEmpty
    }
}

package struct WeakFrameSubscriber {
    package weak var subscriber: (any _FrameSubscriber)?
}
