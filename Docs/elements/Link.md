# Link

Apple docs: [Link](https://developer.apple.com/documentation/swiftui/link),
[OpenURLAction](https://developer.apple.com/documentation/swiftui/openurlaction).

## API surface

| API | Notes |
|---|---|
| `Link(_ title, destination:)`, `Link(destination:label:)` | implemented |
| `EnvironmentValues.openURL`, `OpenURLAction` (custom handlers, `.handled`, `.discarded`, `.systemAction`, `.systemAction(url)`), `callAsFunction(_:)`, `callAsFunction(_:completion:)` | implemented; hosts install `OpenURLAction.systemHandler` (the browser opens a new tab, the native host asks `NSWorkspace`) |
| `ShareLink` | missing |

## Behaviour

A link is a `Button` in the link style on macOS (the link blue (0, 104, 218), half strength when
disabled, darker while held: Button.md) and a plain one on iOS, its label snapped to the pixel grid like other controls' labels; a press asks
the `openURL` action, which runs a custom handler from the environment first and otherwise the
host's opener. The font is the environment's (a title link is 33 tall).

## Measured (macOS 26.2, `link/basic`, 2026-09-04)

| Property | Value | Probe |
|---|---|---|
| Size | the label's: "Apple" 35 × 16, a title link 54 × 33, a `Label` link 90.5 × 24 | `titled`, `large`, `custom` |
| Colour | 0, 104, 218 (not the accent 0, 136, 255); disabled 127, 179, 236 = half opacity over white | pixels of `titled`, `disabled` |
| Label snapping | the label sits at the whole pixel (115 for a link at 114.75) | `customLabel` |
| In a row | 8 from a text, like any text | `row`, `inline` |

## Verification (2026-09-04)

Tier A: `link/basic` exact. Tier B: Chromium 0.43 %, WebKit 0.08 %, Firefox 0.44 %; Tier C 0.08 %. `LinkTests` cover the colour,
the disabled look, the system opener, custom handlers and redirects.

## iOS (iOS 27.2, `ios/link/basic`, 2026-12-25)

Two captures, identical. A link is the accent colour, (0, 136, 255), and (0, 145, 255) in dark
(`ios/dark/text`), not macOS's link blue; a label with a symbol the same. Disabled it is
(60, 60, 67) at 76/255, and in dark (235, 235, 245) at 76/255: the secondary colour at half, for a title, a label with a symbol and a title-font link alike (`ios/link/disabled`, `ios/dark/link`, 2026-12-26, two identical captures each). Links in a column stand a
text's 2 apart, one with a `Label` included: a label's icon asks nothing of the views above and
below it. In a form a link is a row of its own with the title at the leading edge in the accent.

## Dark (macOS 27.0.1, `dark/link`, 2026-12-26)

Two captures, identical. A link is (65, 156, 255); disabled the same colour at 128/255, a label
with an image and a title-font link included.

## Not yet covered

A pointing hand on hover since 2026-10-11 (`pointerStyle(.link)`; no underline, as macOS). Open: `ShareLink` inside menus. `Link` inside `Text` markdown (`[text](url)`) and the `link` attribute of an attributed string open through `openURL` since 2026-10-03 (Docs/elements/Text.md, "Rich text").
