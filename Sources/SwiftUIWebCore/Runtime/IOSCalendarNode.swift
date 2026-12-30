// iOS's month calendar (Docs/elements/DatePicker.md, "The iOS calendar"): what the graphical
// date picker and MultiDatePicker draw on an iPhone. macOS's is CalendarNode.
#if os(WASI)
import WebFoundation   // never full Foundation on wasm: it links ICU (decisions 0006, 0017)
#else
import Foundation
#endif

/// The calendar's measurements (iOS 27.2, ios/datepicker/graphical* and ios/datepicker/multiple*,
/// with captures of the same pickers 240 to 500 wide).
package enum IOSCalendarMetrics {
    /// The header and the columns stop growing here; a wider picker centres them.
    package static let contentWidth: CGFloat = 391
    package static let minimumContentWidth: CGFloat = 280
    /// A picker's height is this and five weeks of its width's sevenths, whatever the month's weeks.
    package static let heightBeyondWeeks: CGFloat = 99
    /// A multiple-date picker is this much taller.
    package static let multipleExtraHeight: CGFloat = 8
    package static let headerHeight: CGFloat = 90
    package static let titleLeading: CGFloat = 12
    package static let titleBaseline: CGFloat = 41.5
    package static let titleChevronGap: CGFloat = 6.25
    package static let titleChevronSize = CGSize(width: 7, height: 12)
    package static let titleChevronLine: CGFloat = 1.9              // from the ink's mass, as chevronLine
    package static let chevronCentre: CGFloat = 34.75
    package static let chevronSize = CGSize(width: 10, height: 17.5)
    package static let chevronLine: CGFloat = 2.65
    package static let chevronTrailing: CGFloat = 9.5
    package static let chevronPitch: CGFloat = 46.5
    package static let weekdayBaseline: CGFloat = 84
    /// The first column's centre is half a seventh of the width in, and at least this.
    package static let minimumFirstColumn: CGFloat = 23.75
    /// A day's baseline under its cell's centre.
    package static let dayBaseline: CGFloat = 7
    package static let maximumDisc: CGFloat = 44
    package static let todayDiscAlpha = 31.0 / 255
    package static let disabledOpacity = 77.0 / 255
    package static let timeRowHeight: CGFloat = 46
    /// The time's pill starts this far above the end of the calendar's own height.
    package static let timeRowOverlap: CGFloat = 4
    /// Its title stands this far under the pill's centre.
    package static let timeTitleDrop: CGFloat = 1
    package static let timeRowInset: CGFloat = 8
    package static let timeOnlyPadding: CGFloat = 8
    /// A labelled picker outside a form is set in by its hidden label's spacing.
    package static let hiddenLabelInset: CGFloat = 8

    static func half(_ value: CGFloat, _ rule: FloatingPointRoundingRule = .toNearestOrAwayFromZero) -> CGFloat { (value * 2).rounded(rule) / 2 }

    package static func height(width: CGFloat, multiple: Bool) -> CGFloat {
        half(heightBeyondWeeks + 5 * min(max(width, minimumContentWidth), contentWidth) / 7 + (multiple ? multipleExtraHeight : 0))
    }

    package static func weekPitch(height: CGFloat, weeks: Int, multiple: Bool) -> CGFloat {
        half((height - heightBeyondWeeks - (multiple ? multipleExtraHeight : 0)) / CGFloat(max(1, weeks)), .down)
    }

    package static func weeks(year: Int, month: Int, calendar: Calendar) -> Int {
        let first = calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? Date()
        return (calendar.component(.weekday, from: first) - 1 + _DateMath.daysInMonth(year: year, month: month, calendar: calendar) + 6) / 7
    }
}

/// The least height a list row gives its content, which stands centred in it.
struct _ListRowContentHeightKey: LayoutValueKey {
    static var defaultValue: CGFloat { 0 }
}

@MainActor
package final class IOSCalendarNode: LeafNode<_CalendarHost>, _Interactive {
    private typealias M = IOSCalendarMetrics
    private let identifier: Int
    /// The month shown when the user paged away from the selection's month.
    package private(set) var shown: (year: Int, month: Int)?

    override package init(_ context: _NodeContext<_CalendarHost>) {
        identifier = _nextDateIdentifier()
        super.init(context)
    }

    private var calendar: Calendar { environment._gregorian }
    private var multiple: Bool { view.binding.days != nil }

    package var visibleMonth: (year: Int, month: Int) {
        if let shown { return shown }
        let parts = _DateMath.parts(of: view.date, calendar: calendar)
        return (parts.year, parts.month)
    }

    override package func computeSizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        // Apple's date picker has no ideal width of its own (its multiple-date one 391): ours has
        // the width its content stops growing at.
        let width = proposal.width.flatMap { $0.isFinite ? max(0, $0) : nil } ?? M.contentWidth
        var height = M.height(width: width, multiple: multiple)
        // A multiple-date picker takes the height it is offered beyond its own, whatever it is
        // (a stack asks with an infinite one).
        if multiple, let offered = proposal.height { height = max(height, offered) }
        return CGSize(width: width, height: height)
    }
    override package var layoutSpacing: ViewSpacing { .plainControl }

    // MARK: Geometry (left to right, in the node; `mirrored` turns it round)

    private var contentWidth: CGFloat { min(frame.width, M.contentWidth) }
    private var contentLeading: CGFloat { (frame.width - contentWidth) / 2 }
    private var firstColumn: CGFloat { max(M.minimumFirstColumn, contentWidth / 14) }
    private var columnPitch: CGFloat { M.half((contentWidth - 2 * firstColumn) / 6, .down) }
    private var weeks: Int { M.weeks(year: visibleMonth.year, month: visibleMonth.month, calendar: calendar) }
    private var weekPitch: CGFloat { M.weekPitch(height: frame.height, weeks: weeks, multiple: multiple) }

    private func mirrored(_ rect: CGRect) -> CGRect {
        environment.layoutDirection == .rightToLeft ? CGRect(x: frame.width - rect.maxX, y: rect.minY, width: rect.width, height: rect.height) : rect
    }

    package func cell(row: Int, column: Int) -> CGRect {
        let width = columnPitch, height = weekPitch
        let leading = M.half(contentLeading + firstColumn - width / 2, .down)
        return mirrored(CGRect(x: leading + CGFloat(column) * width, y: M.headerHeight + CGFloat(row) * height, width: width, height: height))
    }

    /// The paging chevrons' ink. The header of a multiple-date picker is up to 16 wider than its days.
    package var controls: (previous: CGRect, next: CGRect) {
        let leading = headerLeading
        let next = CGRect(x: frame.width - leading - M.chevronTrailing - M.chevronSize.width, y: M.chevronCentre - M.chevronSize.height / 2,
                          width: M.chevronSize.width, height: M.chevronSize.height)
        return (mirrored(next.offsetBy(dx: -M.chevronPitch, dy: 0)), mirrored(next))
    }
    private var headerLeading: CGFloat { (frame.width - min(frame.width, M.contentWidth + (multiple ? 16 : 0))) / 2 }

    /// The month's cells, row by row: nil before the first day and after the last.
    private func day(row: Int, column: Int) -> Int? {
        let (year, month) = visibleMonth
        let first = calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? view.date
        let day = row * 7 + column - (calendar.component(.weekday, from: first) - 1) + 1
        return day >= 1 && day <= _DateMath.daysInMonth(year: year, month: month, calendar: calendar) ? day : nil
    }

    private func start(day: Int, year: Int, month: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? view.date
    }

    /// Whether a day (any time of it) lies inside the picker's range.
    package func isInRange(day: Int) -> Bool {
        let (year, month) = visibleMonth
        let start = start(day: day, year: year, month: month)
        if let maximum = view.binding.maximum, start > maximum { return false }
        if let minimum = view.binding.minimum, _DateMath.adding(.day, 1, to: start, calendar: calendar) <= minimum { return false }
        return true
    }

    /// Whether the month before or after the visible one has a day in the range.
    package func canPage(by months: Int) -> Bool {
        let (year, month) = visibleMonth
        let first = start(day: 1, year: year, month: month)
        if months < 0 { return view.binding.minimum.map { $0 < first } ?? true }
        return view.binding.maximum.map { $0 >= _DateMath.adding(.month, 1, to: first, calendar: calendar) } ?? true
    }

    // MARK: Painting

    override package func paintSelf(into list: inout DisplayList, context: PaintContext) {
        let absolute = context.absoluteRect(CGRect(origin: .zero, size: frame.size)).origin
        // UIKit's view stands on whole pixels.
        let origin = CGPoint(x: context.round(absolute.x), y: context.round(absolute.y))
        let rightToLeft = environment.layoutDirection == .rightToLeft
        // Disabled, a date picker fades as one and its chevrons lose the tint; a multiple-date
        // picker looks the same.
        let faded = !environment.isEnabled && !multiple
        func faint(_ color: RGBA) -> RGBA { faded ? color.multiplyingAlpha(by: M.disabledOpacity) : color }
        let primary = Color.primary.resolve(in: environment)
        let secondary = Color.secondary.resolve(in: environment)
        let tint = (environment._tint ?? Color.accentColor).resolve(in: environment)
        let label = faint(primary)
        let control = faint(faded ? secondary : tint)
        // UIKit's tertiary and quaternary label colours (the dark ones are its documented values, not measured here).
        let dark = environment._isDark
        let tertiary = dark ? RGBA(r: 235, g: 235, b: 245, a: 76.0 / 255) : RGBA(r: 60, g: 60, b: 67, a: 76.0 / 255)
        let unavailable = dark ? RGBA(r: 235, g: 235, b: 245, a: 0.16) : RGBA(r: 60, g: 60, b: 67, a: 45.0 / 255)

        // The title, its chevron and the paging chevrons.
        let (year, month) = visibleMonth
        let titleFont = _fontFor(size: 17, weight: .semibold)
        let title = "\(_DateMath.monthNames[month - 1]) \(year)"
        let titleWidth = M.half(_textWidth(title, font: titleFont), .up)
        let titleRect = mirrored(CGRect(x: headerLeading + M.titleLeading, y: 0, width: titleWidth, height: 0))
        list.append(.drawText(title, DisplayFont(titleFont), origin: CGPoint(x: context.round(origin.x + titleRect.minX), y: origin.y + M.titleBaseline), label))
        let disclosure = mirrored(CGRect(x: headerLeading + M.titleLeading + titleWidth + M.titleChevronGap, y: 35 - M.titleChevronSize.height / 2,
                                         width: M.titleChevronSize.width, height: M.titleChevronSize.height))
        chevron(disclosure.offsetBy(dx: origin.x, dy: origin.y), line: M.titleChevronLine, pointsLeft: rightToLeft, color: control, into: &list)
        let controls = controls
        chevron(controls.previous.offsetBy(dx: origin.x, dy: origin.y), line: M.chevronLine, pointsLeft: !rightToLeft,
                color: canPage(by: -1) ? control : faded ? control : tertiary, into: &list)
        chevron(controls.next.offsetBy(dx: origin.x, dy: origin.y), line: M.chevronLine, pointsLeft: rightToLeft,
                color: canPage(by: 1) ? control : faded ? control : tertiary, into: &list)

        // The weekdays, centred on seven evenly spread columns.
        let weekdayFont = _fontFor(size: 13, weight: .semibold)
        for (column, name) in ["SUN", "MON", "TUE", "WED", "THU", "FRI", "SAT"].enumerated() {
            let centre = contentLeading + firstColumn + CGFloat(column) * (contentWidth - 2 * firstColumn) / 6
            let width = _textWidth(name, font: weekdayFont)
            let rect = mirrored(CGRect(x: centre - width / 2, y: 0, width: width, height: 0))
            list.append(.drawText(name, DisplayFont(weekdayFont), origin: CGPoint(x: origin.x + rect.minX, y: origin.y + M.weekdayBaseline), faint(secondary)))
        }

        // The days: a chosen one on a disc of the label's colour (today's of the tint), today
        // in the tint on a faint disc.
        let dayFont = _fontFor(size: 20), chosenFont = _fontFor(size: 20, weight: .semibold)
        let selected = _DateMath.parts(of: view.date, calendar: calendar)
        let today = _DateMath.parts(of: Date(), calendar: calendar)
        for row in 0..<weeks {
            for column in 0..<7 {
                guard let day = day(row: row, column: column) else { continue }
                let cell = cell(row: row, column: column).offsetBy(dx: origin.x, dy: origin.y)
                let inRange = isInRange(day: day)
                let chosen = inRange && (view.binding.days.map { $0.contains(year: year, month: month, day: day) }
                    ?? (selected.year == year && selected.month == month && selected.day == day))
                let isToday = today.year == year && today.month == month && today.day == day
                if chosen || (isToday && inRange) {
                    let size = min(cell.width, cell.height, M.maximumDisc)
                    let disc = Path(ellipseIn: CGRect(x: cell.midX - size / 2, y: cell.midY - size / 2, width: size, height: size))
                    list.append(.fillPath(disc, faint(isToday ? (chosen ? tint : tint.multiplyingAlpha(by: M.todayDiscAlpha)) : primary)))
                }
                let white = RGBA(r: 255, g: 255, b: 255, a: 1), black = RGBA(r: 0, g: 0, b: 0, a: 1)
                let color = !inRange ? faint(unavailable) : chosen ? (isToday || !dark ? white : black) : isToday ? faint(tint) : label
                let font = chosen ? chosenFont : dayFont
                let text = "\(day)"
                // Centred without rounding to whole pixels, as Apple's numbers stand.
                let origin = CGPoint(x: cell.midX - _textWidth(text, font: font) / 2, y: cell.midY + M.dayBaseline)
                list.append(.drawText(text, DisplayFont(font), origin: origin, color))
            }
        }
    }

    private func chevron(_ rect: CGRect, line: CGFloat, pointsLeft: Bool, color: RGBA, into list: inout DisplayList) {
        let ink = rect.insetBy(dx: line / 2, dy: line / 2)
        var path = Path()
        path.move(to: CGPoint(x: pointsLeft ? ink.maxX : ink.minX, y: ink.minY))
        path.addLine(to: CGPoint(x: pointsLeft ? ink.minX : ink.maxX, y: ink.midY))
        path.addLine(to: CGPoint(x: pointsLeft ? ink.maxX : ink.minX, y: ink.maxY))
        list.append(.strokePath(path, style: StrokeStyle(lineWidth: line, lineCap: .round, lineJoin: .round), color))
    }

    // MARK: Interaction

    package func pressBegan() {}
    package func pressEnded(inside: Bool) {}

    package func pressEnded(inside: Bool, at point: CGPoint) {
        guard inside, environment.isEnabled else { return }
        let controls = controls, (year, month) = visibleMonth
        // The paging buttons are 43.5 by 38 around their chevrons in UIKit's calendar.
        for (rect, months) in [(controls.previous, -1), (controls.next, 1)] where rect.insetBy(dx: -16.75, dy: -10.25).contains(point) {
            guard canPage(by: months) else { return }
            let moved = _DateMath.adding(.month, months, to: start(day: 1, year: year, month: month), calendar: calendar)
            shown = (calendar.component(.year, from: moved), calendar.component(.month, from: moved))
            runtime.setNeedsDisplay()
            return
        }
        for row in 0..<weeks {
            for column in 0..<7 where cell(row: row, column: column).contains(point) {
                // An unavailable day takes no press.
                guard let day = day(row: row, column: column), isInRange(day: day) else { return }
                if let days = view.binding.days {
                    days.toggle(year: year, month: month, day: day, calendar: calendar)
                } else {
                    var parts = _DateMath.parts(of: view.date, calendar: calendar)
                    parts.year = year; parts.month = month; parts.day = day
                    shown = nil
                    view.binding.set(_DateMath.date(from: parts, calendar: calendar))
                    view = _CalendarHost(date: view.binding.get(), binding: view.binding)
                }
                runtime.setNeedsDisplay()
                return
            }
        }
    }

    package var semantics: SemanticsNode {
        let parts = _DateMath.parts(of: view.date, calendar: calendar)
        let label = view.binding.days.map { "\($0.count) dates selected" }
            ?? "\(_DateMath.monthAbbreviations[parts.month - 1]) \(parts.day), \(parts.year)"
        var node = SemanticsNode(role: .group, label: label, frame: frameInRoot, identifier: identifier)
        node.isFocusable = true
        return node
    }
}

/// The calendar with the time's row at its end.
struct _IOSCalendarTimeLayout: Layout {
    /// In a form or list row the picker is as tall as at its widest, measured 303 wide.
    let inListRow: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let calendar = subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        let height = inListRow ? IOSCalendarMetrics.height(width: IOSCalendarMetrics.contentWidth, multiple: false) : calendar.height
        return CGSize(width: calendar.width, height: height + IOSCalendarMetrics.timeRowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        typealias M = IOSCalendarMetrics
        let height = M.height(width: bounds.width, multiple: false)
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: height))
        subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY + height - M.timeRowOverlap), proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}
