# TimelineView

Apple docs: [TimelineView](https://developer.apple.com/documentation/swiftui/timelineview),
[TimelineSchedule](https://developer.apple.com/documentation/swiftui/timelineschedule).

## API surface

| API | Notes |
|---|---|
| `TimelineView(_:content:)`, `TimelineViewDefaultContext` (`date`, `cadence`) | implemented |
| `.periodic(from:by:)`, `.everyMinute`, `.explicit(_:)`, `.animation`, `.animation(minimumInterval:paused:)` | implemented; `TimelineScheduleMode.lowFrequency` is the mode under `isLuminanceReduced` (2027-01-01, below) |
| Pausing while hidden | implemented 2026-10-11: with the host hidden (`Runtime.hostIsVisible` false: a background tab, a miniaturised window) wakes land without re-rendering and the animation schedule leaves the frame clock; the current date renders once the host shows again |
| Content reading the environment's calendar and time zone | works: `Text(date, style:)` and the formatted texts take `environment.timeZone` and `calendar` (`TimelineTests`) |
| Custom `TimelineSchedule` conformances (`entries(from:mode:)`) | implemented (the runtime reads the first entries after the current date) |
| `Timer`, `Timer.publish`, `RunLoop` scheduling | not available on wasm: Foundation timers never fire there; use `TimelineView` or `.task` with `Task.sleep` |

## Behaviour

`TimelineNode` renders the content closure for its current date and asks the schedule for the
next date after it. Periodic, every-minute and explicit schedules wake through a main-actor
`Task` sleeping until that date (the JS event loop drives `Task.sleep` on wasm), which sets the
date, invalidates the node, and — after the re-render — schedules the following wake; the host
flushes each invalidation into a frame, so wakes chain (headless callers must lay out between
wakes). The animation schedule subscribes the node to the runtime's per-frame advance
(`advanceFrameSubscribers`, called from `advanceAnimations` every host frame), re-rendering with
the frame's date, throttled by `minimumInterval` and stopped by `paused`; unmounting cancels the
wake or the subscription.

## Dates, cadence and modes (2027-01-01)

The content renders with the schedule's latest date at or before now: `.everyMinute` the start
of the current minute, `.periodic(from:by:)` the period boundary it is in (its entries start at
the boundary at or before the date asked for, never before the schedule's start), and an
explicit schedule whose dates have all passed its last date, once. A schedule with no date yet
renders now. The wake is for the first date after both now and the rendered one, so a wake that
comes late skips the dates it missed; before, every-minute's entries (which begin at the start
of the current minute) and an explicit list of past dates woke again at once, over and over.
A date further off than a day is slept towards a day at a time.

`context.cadence` follows the mode, not the schedule: `.live` in the normal mode (before, a
periodic or explicit timeline said `.seconds`). SwiftUI lowers a timeline to `.lowFrequency`
while the display is dimmed for Always On, which is when it sets `isLuminanceReduced`; a page
is never dimmed, so here the mode is `.lowFrequency` only under a view or preview that sets
`environment(\.isLuminanceReduced, true)`. Then schedules are asked for their entries in that
mode, the cadence is `.seconds`, and no update comes sooner than a second after the last (the
animation schedule included). Not measured against a device: the cadence and the one-second
floor follow Apple's documentation of the modes.

## Measured (macOS 26.2, `timeline/basic`, 2026-09-03)

| Property | Value | Probe |
|---|---|---|
| First render | the content for the schedule's first date ("Ticks: 0" 47.5 × 16; the animation schedule's cadence is `.live`) | `periodic`, `animation` |
| Browser ticks | 4 periodic ticks in 2.2 s at a 0.5 s period; the counter text re-lays out each time | `Playwright/timeline-probe.mjs` |

## Verification (2026-09-03)

Tier A: `timeline/basic` exact (the golden holds the first render; a 0.5 s period keeps Tier B's
capture before the first tick). Tier B 1/1 in Chromium and WebKit, Firefox off by the "Live"
width (the known hinting class). `TimelineTests` cover periodic wakes and cancellation on unmount,
the animation schedule following frames, and the schedules' entries. wasm js tests pass.

## Not yet covered

`Timer`-based APIs on wasm (Foundation's timers, not this view's); a dimmed display (nothing on the web dims, so only an app's own `isLuminanceReduced` lowers the mode).
`TimelineTests.hiddenHostsPauseTimelines` covers the pause, the resume and the time zone.
