// Time data sources and text renderer sizing (iOS 18).
//
// What the tests prove: `Text(.currentDate, format:)`, the date ranges and the duration offset
// format their value from the clock each time the text resolves (and count as live); and a text
// renderer's sizeThatFits sizes the text view, measuring the text through its proxy, while a
// renderer without one leaves the text its own size. A live text wakes when its system format's
// output next changes (a stopwatch's hundredths, a timer's seconds), at least a frame and at most
// a second away, and other formats each second (#1224).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

private struct EpochSeconds: FormatStyle {
    func format(_ value: Date) -> String { "\(Int(value.timeIntervalSince1970))" }
}

private struct EpochRange: FormatStyle {
    func format(_ value: Range<Date>) -> String {
        "\(Int(value.lowerBound.timeIntervalSince1970))-\(Int(value.upperBound.timeIntervalSince1970))"
    }
}

private struct WholeSeconds: FormatStyle {
    func format(_ value: Duration) -> String { "\(value.components.seconds)s" }
}

private struct BoldSeconds: FormatStyle {
    func format(_ value: Duration) -> AttributedString { AttributedString("\(value.components.seconds)") }
}

@Suite @MainActor struct TimeDataSourceTests {
    private func shown(_ text: Text, at seconds: Double) -> String {
        let context = _TextContext(timeZone: TimeZone(identifier: "UTC")!, calendar: Calendar(identifier: .gregorian),
                                   now: Date(timeIntervalSince1970: seconds))
        return text.parts(context: context).map(\.string).joined()
    }

    @Test func theCurrentDateMovesWithTheClock() {
        let text = Text(.currentDate, format: EpochSeconds())
        #expect(text.isLive)
        #expect(shown(text, at: 100) == "100")
        #expect(shown(text, at: 160) == "160")
    }

    @Test func dateRangesStopAtTheirDate() {
        let date = Date(timeIntervalSince1970: 500)
        let ending = Text(.dateRange(endingAt: date), format: EpochRange())
        #expect(shown(ending, at: 400) == "400-500")
        #expect(shown(ending, at: 600) == "500-500")
        let starting = Text(.dateRange(startingAt: date), format: EpochRange())
        #expect(shown(starting, at: 400) == "500-500")
        #expect(shown(starting, at: 650) == "500-650")
    }

    @Test func aDurationOffsetCountsTowardItsDate() {
        let deadline = Date(timeIntervalSince1970: 1_000)
        let text = Text(.durationOffset(to: deadline), format: WholeSeconds())
        #expect(shown(text, at: 940) == "60s")
        #expect(shown(text, at: 1_030) == "-30s")
        #expect(shown(Text(.durationOffset(to: deadline), format: BoldSeconds()), at: 990) == "10")
    }

    @Test func sameSourceAndFormatAreTheSameText() {
        #expect(Text(.currentDate, format: EpochSeconds()) == Text(.currentDate, format: EpochSeconds()))
        #expect(Text(.durationOffset(to: Date(timeIntervalSince1970: 1)), format: WholeSeconds())
            != Text(.durationOffset(to: Date(timeIntervalSince1970: 2)), format: WholeSeconds()))
    }

    @Test func liveTextsWakeWhenTheirFormatChanges() {
        guard #available(macOS 15, iOS 18, *) else { return }
        let start = Date(timeIntervalSince1970: 1000)
        let stopwatch = Text(.currentDate, format: .stopwatch(startingAt: start))
        // The next hundredth is 9 ms away: woken after a frame, not a second.
        #expect(abs(stopwatch.liveRefreshDelay(now: start.addingTimeInterval(3.421)) - 1.0 / 60) < 0.0001)
        // A timer counting up whole seconds wakes at the next second.
        let timer = Text(.currentDate, format: .timer(countingUpIn: start..<start.addingTimeInterval(100)))
        #expect(abs(timer.liveRefreshDelay(now: start.addingTimeInterval(3.4)) - 0.601) < 0.0001)
        // The same styles through Text(_:format:) on a date.
        #expect(Text(start, format: .stopwatch(startingAt: start)).liveRefreshDelay(now: start.addingTimeInterval(3.421)) < 0.02)
        // A format that cannot tell, and another source, wake each second.
        #expect(Text(.currentDate, format: EpochSeconds()).liveRefreshDelay(now: start) == 1)
        #expect(Text(.durationOffset(to: start), format: WholeSeconds()).liveRefreshDelay(now: start) == 1)
        // A text joined from parts wakes for the soonest.
        let joined = Text("Lap ") + stopwatch
        #expect(joined.liveRefreshDelay(now: start.addingTimeInterval(3.421)) < 0.02)
    }
}

#if !os(WASI)
/// Sizes its text 80 by 30 whatever the text measures.
private struct FixedSizeRenderer: TextRenderer {
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout { context.draw(line) }
    }
    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize { CGSize(width: 80, height: 30) }
}

/// Adds 20 points around the text's own size.
private struct PaddedRenderer: TextRenderer {
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout { context.draw(line) }
    }
    func sizeThatFits(proposal: ProposedViewSize, text: TextProxy) -> CGSize {
        let size = text.sizeThatFits(proposal)
        return CGSize(width: size.width + 20, height: size.height + 20)
    }
}

private struct PlainRenderer: TextRenderer {
    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout { context.draw(line) }
    }
}

@Suite @MainActor struct TextRendererSizingTests {
    private func backgroundSize<R: TextRenderer>(_ renderer: R) -> String? {
        let headless = HeadlessRenderer(size: CGSize(width: 300, height: 100), textEngine: MonospaceTextEngine())
        headless.mount(Text("abcd").textRenderer(renderer).background(Color(red: 1, green: 0, blue: 0)))
        return headless.renderFrame().commands.map(\.description).first { $0.hasPrefix("fillRect(") }
    }

    private func width(_ command: String?) -> Double? {
        guard let command, let open = command.firstIndex(of: "("), let close = command.firstIndex(of: ")") else { return nil }
        let numbers = command[command.index(after: open)..<close].split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        return numbers.count == 4 ? numbers[2] : nil
    }

    private func height(_ command: String?) -> Double? {
        guard let command, let open = command.firstIndex(of: "("), let close = command.firstIndex(of: ")") else { return nil }
        let numbers = command[command.index(after: open)..<close].split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        return numbers.count == 4 ? numbers[3] : nil
    }

    @Test func aRendererSizesItsText() {
        let fixed = backgroundSize(FixedSizeRenderer())
        #expect(width(fixed) == 80 && height(fixed) == 30, "\(fixed ?? "none")")
    }

    @Test func aRendererMeasuresTheTextThroughItsProxy() {
        let plain = backgroundSize(PlainRenderer())
        let padded = backgroundSize(PaddedRenderer())
        #expect(width(plain) == 24, "\(plain ?? "none")")
        #expect(width(padded) == 44, "\(padded ?? "none")")
        if let h = height(plain), let p = height(padded) { #expect(p == h + 20) } else { Issue.record("no fills") }
    }
}
#endif
