// TimelineView (Phase 3): periodic schedules wake through a main-actor task, explicit
// schedules stop after their last date, the animation schedule re-renders per frame and
// unmounting cancels the wake.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import Foundation

#if !os(WASI)
@Suite @MainActor struct TimelineTests {
    @Observable final class Model: @unchecked Sendable { var show = true; var dates: [Date] = [] }

    struct Periodic: View {
        let model: Model
        var body: some View {
            VStack {
                if model.show {
                    TimelineView(.periodic(from: .now, by: 0.05)) { context in
                        Color.red.frame(width: 10, height: 10).onAppear { model.dates.append(context.date) }.onChange(of: context.date) { model.dates.append(context.date) }
                    }
                }
            }
        }
    }

    @Test func periodicScheduleWakesAndStopsOnUnmount() async {
        let model = Model()
        let r = Runtime()
        r.mount(Periodic(model: model))
        r.layout(in: CGSize(width: 100, height: 100))
        #expect(model.dates.count == 1)
        // Headless, each wake needs a flush to schedule the next one (the host flushes on its own);
        // a loaded machine may sleep through a tick, so the loop runs until three have landed.
        for _ in 0..<30 where model.dates.count < 3 {
            try? await Task.sleep(nanoseconds: 70_000_000)
            r.layout(in: CGSize(width: 100, height: 100))
        }
        let woken = model.dates.count
        #expect(woken >= 3)
        // Successive dates lie on the 50 ms grid (a wake that lands late skips the dates it
        // missed, so the gap is a whole number of periods).
        if model.dates.count >= 3 {
            let periods = model.dates[2].timeIntervalSince(model.dates[1]) / 0.05
            #expect(periods >= 0.99 && abs(periods - periods.rounded()) < 0.02)
        }
        model.show = false
        r.layout(in: CGSize(width: 100, height: 100))
        try? await Task.sleep(nanoseconds: 120_000_000)
        r.layout(in: CGSize(width: 100, height: 100))
        #expect(model.dates.count == woken)
    }

    struct Animated: View {
        let model: Model
        var body: some View {
            TimelineView(.animation) { context in
                Color.blue.frame(width: 10, height: 10).onChange(of: context.date) { model.dates.append(context.date) }
            }
        }
    }

    @Test func animationScheduleFollowsFrames() {
        let model = Model()
        let r = Runtime()
        r.mount(Animated(model: model))
        r.layout(in: CGSize(width: 100, height: 100))
        #expect(r.advanceAnimations(elapsed: 0.016))
        r.layout(in: CGSize(width: 100, height: 100))
        r.advanceAnimations(elapsed: 0.016)
        r.layout(in: CGSize(width: 100, height: 100))
        #expect(model.dates.count == 2)
    }

    /// sw-timeline: a hidden host pauses the timeline (its wakes land without a re-render, the
    /// animation schedule leaves the frame clock) and showing it again renders the current date;
    /// the content formats dates with the environment's time zone.
    @Test func hiddenHostsPauseTimelines() async {
        let model = Model()
        let r = Runtime()
        r.mount(Periodic(model: model))
        r.layout(in: CGSize(width: 100, height: 100))
        #expect(model.dates.count == 1)
        r.hostIsVisible = false
        for _ in 0..<4 {
            try? await Task.sleep(nanoseconds: 70_000_000)
            r.layout(in: CGSize(width: 100, height: 100))
        }
        #expect(model.dates.count == 1)
        r.hostIsVisible = true
        r.layout(in: CGSize(width: 100, height: 100))
        #expect(model.dates.count == 2)
        // The animation schedule stops subscribing while hidden and resumes when shown.
        let animated = Model()
        let a = Runtime()
        a.mount(Animated(model: animated))
        a.layout(in: CGSize(width: 100, height: 100))
        a.hostIsVisible = false
        a.advanceAnimations(elapsed: 0.016); a.layout(in: CGSize(width: 100, height: 100))
        #expect(animated.dates.isEmpty)
        a.hostIsVisible = true
        a.layout(in: CGSize(width: 100, height: 100))
        a.advanceAnimations(elapsed: 0.016); a.layout(in: CGSize(width: 100, height: 100))
        #expect(animated.dates.count >= 1)
        // The content's `Text(date, style:)` follows the environment's time zone.
        let fixed = Date(timeIntervalSinceReferenceDate: 763744140)   // 15:09 UTC
        let t = Runtime()
        t.textEngine = MonospaceTextEngine()
        t.mount(TimelineView(.explicit([fixed])) { _ in Text(fixed, style: .time) }.environment(\.timeZone, TimeZone(secondsFromGMT: 3600)!).environment(\.locale, Locale(identifier: "en_US")))
        t.layout(in: CGSize(width: 200, height: 50))
        let texts = t.render(scale: 1).commands.map(\.description).filter { $0.hasPrefix("drawText") }
        #expect(texts.contains { $0.contains("4:09") }, "\(texts)")
    }

    @Test func explicitScheduleEntries() {
        let base = Date(timeIntervalSinceReferenceDate: 1000)
        let explicit = ExplicitTimelineSchedule([base, base.addingTimeInterval(1)])
        #expect(Array(explicit.entries(from: base, mode: .normal)) == [base, base.addingTimeInterval(1)])
        let periodic = PeriodicTimelineSchedule(from: base, by: 10)
        // From the period's boundary at or before the start date.
        var entries = periodic.entries(from: base.addingTimeInterval(25), mode: .normal)
        #expect(entries.next() == base.addingTimeInterval(20) && entries.next() == base.addingTimeInterval(30))
        var early = periodic.entries(from: base.addingTimeInterval(-5), mode: .normal)
        #expect(early.next() == base)
        var minute = EveryMinuteTimelineSchedule().entries(from: Date(timeIntervalSinceReferenceDate: 125), mode: .normal)
        #expect(minute.next() == Date(timeIntervalSinceReferenceDate: 120))
    }

    /// Where a schedule stands: its latest entry at or before now, and the first after it.
    @Test func scheduleSteps() {
        let base = Date(timeIntervalSinceReferenceDate: 1000)
        let minute = _timelineStep(EveryMinuteTimelineSchedule(), at: Date(timeIntervalSinceReferenceDate: 125), mode: .normal)
        #expect(minute.current == Date(timeIntervalSinceReferenceDate: 120))
        #expect(minute.next == Date(timeIntervalSinceReferenceDate: 180))
        let periodic = _timelineStep(PeriodicTimelineSchedule(from: base, by: 10), at: base.addingTimeInterval(25), mode: .normal)
        #expect(periodic.current == base.addingTimeInterval(20) && periodic.next == base.addingTimeInterval(30))
        let spaced = _timelineStep(PeriodicTimelineSchedule(from: base, by: 0.25), at: base, notBefore: base.addingTimeInterval(1), mode: .lowFrequency)
        #expect(spaced.current == base && spaced.next == base.addingTimeInterval(1))
        let past = _timelineStep(ExplicitTimelineSchedule([base, base.addingTimeInterval(1)]), at: base.addingTimeInterval(5), mode: .normal)
        #expect(past.current == base.addingTimeInterval(1) && past.next == nil)
        let future = _timelineStep(ExplicitTimelineSchedule([base.addingTimeInterval(5)]), at: base, mode: .normal)
        #expect(future.current == nil && future.next == base.addingTimeInterval(5))
    }

    final class Log: @unchecked Sendable { var dates: [Date] = []; var cadences: [TimelineViewDefaultContext.Cadence] = []; var modes: [TimelineScheduleMode] = [] }

    /// A custom schedule that records the mode it is asked in.
    struct Recording: TimelineSchedule {
        let log: Log
        let interval: TimeInterval
        func entries(from startDate: Date, mode: TimelineScheduleMode) -> PeriodicTimelineSchedule.Entries {
            log.modes.append(mode)
            return PeriodicTimelineSchedule(from: startDate, by: interval).entries(from: startDate, mode: mode)
        }
    }

    private func mount<V: View>(_ view: V) -> Runtime {
        let r = Runtime()
        r.mount(view)
        r.layout(in: CGSize(width: 100, height: 100))
        return r
    }

    /// `.everyMinute` renders the start of the current minute, with the live cadence.
    @Test func everyMinuteRendersTheMinutesStart() throws {
        let log = Log()
        let before = Date()
        let r = mount(TimelineView(.everyMinute) { context in
            Color.red.onAppear { log.dates.append(context.date); log.cadences.append(context.cadence) }
        })
        let date = try #require(log.dates.first)
        let seconds = date.timeIntervalSinceReferenceDate
        #expect(seconds == (seconds / 60).rounded(.down) * 60)
        #expect(date <= Date() && before.timeIntervalSince(date) < 60)
        #expect(log.cadences == [.live])
        _ = r
    }

    /// An explicit schedule whose dates have all passed renders the last one, once, and stops.
    @Test func pastExplicitDatesRenderTheLastOnce() async {
        let log = Log()
        let base = Date().addingTimeInterval(-10)
        let dates = [base, base.addingTimeInterval(1), base.addingTimeInterval(2)]
        let r = mount(TimelineView(.explicit(dates)) { context in
            Color.red.onAppear { log.dates.append(context.date) }.onChange(of: context.date) { log.dates.append(context.date) }
        })
        for _ in 0..<3 {
            try? await Task.sleep(nanoseconds: 20_000_000)
            r.layout(in: CGSize(width: 100, height: 100))
        }
        #expect(log.dates == [dates[2]])
    }

    /// A date far ahead is slept towards a day at a time, not converted to an overflowing sleep.
    @Test func aFarDateWaits() {
        let log = Log()
        let r = mount(TimelineView(.explicit([Date.distantFuture])) { context in
            Color.red.onAppear { log.dates.append(context.date) }
        })
        #expect(log.dates.count == 1)
        _ = r
    }

    /// With `isLuminanceReduced` set, the timeline runs in the low-frequency mode: schedules are
    /// asked in it, the cadence is seconds, and no update comes sooner than a second after the
    /// last one.
    @Test func reducedLuminanceRunsAtLowFrequency() async {
        let log = Log()
        let r = mount(TimelineView(Recording(log: log, interval: 0.05)) { context in
            Color.red.onAppear { log.dates.append(context.date); log.cadences.append(context.cadence) }
                .onChange(of: context.date) { log.dates.append(context.date) }
        }.environment(\.isLuminanceReduced, true))
        let lowered = log.modes.allSatisfy { $0 == .lowFrequency }
        #expect(lowered && !log.modes.isEmpty)
        #expect(log.cadences == [.seconds])
        for _ in 0..<4 {
            try? await Task.sleep(nanoseconds: 60_000_000)
            r.layout(in: CGSize(width: 100, height: 100))
        }
        // A busy test machine can stretch these sleeps past a second, so check the gaps, not
        // the count: no update comes sooner than a second after the one before it.
        let gaps = zip(log.dates, log.dates.dropFirst()).map { $1.timeIntervalSince($0) }
        let spaced = gaps.allSatisfy { $0 >= 0.999 }
        #expect(!log.dates.isEmpty && spaced)
        // The normal mode, beside it, is asked for normally and updates at the schedule's pace.
        let normal = Log()
        let n = mount(TimelineView(Recording(log: normal, interval: 0.05)) { context in
            Color.red.onAppear { normal.cadences.append(context.cadence) }.onChange(of: context.date) { normal.dates.append(context.date) }
        })
        let normalModes = normal.modes.allSatisfy { $0 == .normal }
        #expect(normalModes && normal.cadences == [.live])
        for _ in 0..<30 where normal.dates.isEmpty {
            try? await Task.sleep(nanoseconds: 30_000_000)
            n.layout(in: CGSize(width: 100, height: 100))
        }
        #expect(!normal.dates.isEmpty)
    }

    /// The animation schedule in the low-frequency mode takes at most a frame a second.
    @Test func reducedLuminanceThrottlesAnimation() {
        let model = Model()
        let r = mount(Animated(model: model).environment(\.isLuminanceReduced, true))
        for _ in 0..<3 {
            r.advanceAnimations(elapsed: 0.016)
            r.layout(in: CGSize(width: 100, height: 100))
        }
        #expect(model.dates.count == 1)
    }
}
#endif
