# TabView

Apple docs: [TabView](https://developer.apple.com/documentation/swiftui/tabview),
[tabItem](https://developer.apple.com/documentation/swiftui/view/tabitem(_:)).

## API surface

| API | Notes |
|---|---|
| `TabView(content:)`, `TabView(selection:content:)`, `tabItem(_:)`, `tag(_:)` on tabs | implemented: the macOS tab view; without a binding the view keeps its own selection by index |
| `TabViewStyle`, `.automatic`, `tabViewStyle(_:)` | accepted; only the macOS look exists |
| `Tab(_:systemImage:value:content:)`, `Tab(_:image:value:content:)`, `Tab(value:content:label:)`, the value-less forms, `TabContent`, `TabContentBuilder` | implemented (2026-10-04): a tab is a view that wraps its content in `tabItem` and `tag`; `tabview/tab-api`, `ios/tabs/badges` |
| `badge(_:)` (count, text, key, string) | implemented: the iOS bar paints a red capsule on the symbol (`ios/tabs/badges`); the macOS bar shows none, as SwiftUI's segments do not; lists do not show badges yet |
| `disabled` on a tab | implemented: the segment takes no press and the arrow keys skip it; the title dims by half (SwiftUI 7.6's segment keeps its full alpha: approximate) |
| `tabViewStyle(.page)`, `PageTabViewStyle(indexDisplayMode:)`, `IndexDisplayMode` (`automatic`, `always`, `never`) | implemented (`ios/tabs/page`): the tabs are pages the tab view's size side by side, the selected one in view, a horizontal swipe past 40 pt turns the page; the indicator's dots as measured; no slide animation yet. iOS-only in SwiftUI (the macOS harness cannot measure it) |
| `tabViewStyle(.sidebarAdaptable)`, `.tabBarOnly`, `.grouped`, `TabViewStyle._isPaged` | accepted: the platform's bar |
| Tab item images in the macOS bar | the segments show titles only, as SwiftUI's do |

## Behaviour

`TabViewNode` collects the content's leaves (a `ForEach` id or the index stands in for a missing
tag) and titles each from the texts of the `tabItem` on the way down. The bar is a segmented
control of those titles: a segment is its title + 24 with 1 pt dividers between segments (none
next to the selected one), the whole centred at the top, 24 tall, filled black 20/255 with 6 pt
corners; the selected segment is filled black 50/255 inset 0.5 with 5.5 corners; titles use the
segmented control's text alphas. Only the selected tab's content is laid out, centred in the
area under the bar (the full width, from 24 to the bottom); a press on a segment or the arrow
keys on the focused bar select. The box behind everything starts 10 pt down: black 8/255 with
4.5 corners and a faint 1 pt border. The tab view fills what it is proposed.

## Measured (macOS 26.2, `tabview/basic`, `tabview/sized`, 2026-09-04)

| Property | Value | Probe |
|---|---|---|
| Frame | fills the window (360 × 260) or its frame (240 × 160) | `tabs` |
| Bar | 100…260 (160 for "One"/"Two"/"Three": 49 + 49 + 59.5 + 2 dividers, rounded to the half point), 24 tall, fill 235; the selected segment 100.5…148.5 at 205; the divider at 199.5 | pixels |
| Box | from y 10 to the bottom, fill 247, corner radius 4.5 (from the corner ramp), edge 245 | pixels |
| Content | centred under the bar: "First" 27 × 16 at (166.5, 134) in 360 × 260, "Alpha" at (162.75, 134) in a 240 × 160 frame at (60, 50) | `first`, `alpha` |
| Hidden tabs | AppKit keeps a hidden tab's view alive without updating it and reports its stale frame (163.5, 107); Tier A/B/C ignore that probe (`ignoredProbes`) | step `second` |

## The badge's red on iOS (27.2, 2026-12-29)

systemRed, (255, 56, 60) (`ios/tabs/badges`, `ios/tabs/badges-all`); ours was the older
(255, 59, 48). `IOSSmallLooksTests` holds it.

## Verification (2026-09-04)

Tier A: both fixtures exact (the `second` step included, the hidden tab's probe ignored). Tier B:
Chromium ≤ 0.41 %, WebKit ≤ 0.37 %, Firefox ≤ 0.46 % with its hinting-class shift of "First"
(26.5 wide at 166.75 against 27 at 166.5) in `tabview/basic`; `tabview/sized` exact everywhere.
Tier C: `tabview/basic` 0.37 % (0.36 % after the step), `tabview/sized` 0.17 %. `TabViewTests` cover the bar geometry and painting, content
placement, selection by press and keys, and the own-state variant.

## iOS (iPhone SE simulator, `ios/tabs/basic`, `ios/tabs/second`, 2026-09-18)

The bar is iOS 26's floating capsule at the window's bottom (`tabBarAtBottom`): 270 wide and
58 tall on a 375 pt window, 23 above the bottom, a symbol and a 10 pt label per tab, the
selected tab on a 93.5 × 53.5 pill; the content fills the window less 83 at the bottom. Numbers
and colours in `Docs/elements/iOS.md`; `TabItemNode` reads the label's first system image for
the symbol.

## The iOS bar's width (2026-12-23)

Measured on the committed iOS 26.0 goldens (`ios/tabs/basic`, three tabs; `ios/tabs/badges`,
five) and, for the rule, on the iPhone SE simulator with iOS 27.0 (one to five tabs, a long
label; captures not committed, since the two releases differ in the constants below).

The capsule is as wide as its tabs need and centred. Every tab has the same pill (only the
selected one's is drawn), wide enough for the longest label; neighbouring pills overlap; the
symbols are the filled variants, each centred on the same line whatever its height (an
ellipsis as a house: 607.5 to 607.75 in the 667 pt window, 19.5 below the pill's top).

| | iOS 26.0 (the goldens, used here) | iOS 27.0 |
|---|---|---|
| Pill | 93 to 93.5 wide (93.5 here) | 92 |
| Pill to capsule edge | 2 from the body (the rim is 1.5 outside it) | 5 from the outline |
| Overlap of neighbours | 7.25 (pills 86.25 apart) | 6 (86 apart) |
| A longer label | not measured | the pill is the label and 19 at each side: "Notifications" (62.5 of ink) makes all three pills 101.5 and the capsule 302.5 |
| Capsules | three tabs 270 | one tab 102, two 188, three 274, four and five 333 |
| Least distance from the window's sides | 23 (five tabs: 329) | 21 |
| Too many tabs to fit | five: pills 73 wide, 62.75 apart (overlap 10.25; here 73.2 and 62.95) | four: pills stay 92 and close up to 77 apart (overlap 15); five: pills 79, 61 apart (overlap 18) |

So the pills first overlap more, up to a limit (10.25 here, 18 on iOS 27.0), and then narrow.
With four tabs on iOS 26.0 that rule gives pills 88.9 wide and 78.65 apart, which is not
measured (no iOS 26.0 capture of four tabs). `IOSTabBarWidthTests` cover the arithmetic.

### iOS 27.2 (`ios/tabs/four`, `ios/tabs/five`, `ios/tabs/badges`; two identical captures each, 2026-12-28)

The goldens are iOS 27.2's since 2026-12-25 and the bar kept iOS 26.0's limit on the overlap.
Read from the goldens at 2× in a 375 pt window (label ink centres, the selected pill's edges):

| Case | iOS 27.2 | Ours before |
|---|---|---|
| Four tabs | the capsule 23 from the window's sides; the pills keep their 93.5 and close up: labels 77 apart (overlap 16.3), the first centred at 72 | pills 88.9, 78.65 apart |
| Five tabs | pills 80.5 wide, labels 61 to 61.25 apart, the first centred at 65.5 | pills 73.2, 62.95 apart, the first at 61.5 |

So the most the pills overlap is 19.5 on iOS 27.2 (16.3 is allowed, and five tabs give pills of
80.6, 61.1 apart), not 10.25. Three tabs are unchanged (`ios/tabs/basic`). Not measured: a
narrower or wider window, and six or more tabs.

Tier C: `ios/tabs/badges` 0.84 % to 0.69 %; the new `ios/tabs/five` 0.48 % and `ios/tabs/four`
0.46 % (not measured with the old limit); frames exact. No other iOS fixture moved.

### iOS 27.2 badges (`ios/tabs/badges-all`, `ios/tabs/badges-three`, `ios/tabs/badges`; two identical captures each, 2026-12-29)

Two new goldens put the count and the text on symbols of other widths, on the selected tab, and
on three tabs whose pills keep their width. Read from the red (255, 59, 48) of each capsule:

| | iOS 27.2 | Ours before (iOS 26.0's) |
|---|---|---|
| Height | 21.5; a count is a 21.5 circle | 20, 19.5 wide |
| "New" | 34 wide | 34.5 |
| Top | 590 in the 667 pt window for every tab, 2 below the pill's top, whatever the symbol's height (house, bell, magnifier, envelope, ellipsis) | 4.5 above the symbol's own top (588.5 to 591) |
| Left edge | 1.5 to 3 before the symbol's right ink edge: house 1.5, bell, magnifier and envelope 2, gear and ellipsis 3; the same for a count and a text | 7.5 right of the symbol's centre |
| "New" on the envelope of five | ends 293, 4.25 after its pill (unclamped it would end 294.5) | not limited |
| "New" on the last of five | ends 351, a point before the bar's end | not limited |

Ours puts the left edge 5.5 before the end of the symbol's frame, which is those ink offsets
within half a point for the six symbols, and applies the two limits (each measured once).
The badge's text is 12 pt medium, read from its 8.5 pt capitals and its ink (2026-12-30; it was
13 pt regular): `badges` 0.44 % to 0.42 %, `badges-all` 0.53 % to 0.48 %, `badges-three` 0.42 % to
0.41 %. Its padding is 4 a side, so that "New" keeps its measured 34 pt capsule.

Tier C: `ios/tabs/badges` 0.69 % to 0.54 %; the new `ios/tabs/badges-all` 0.63 % (0.89 % with
the old placement and the new sizes) and `ios/tabs/badges-three` 0.53 %. Frames exact.

### iOS 27.2 label baseline (all `ios/tabs/*` goldens, 2026-12-29)

The labels' ink ends at 632.5 in the 667 pt window in every tab golden (the rows' ink centroid
0.25 to 0.5 below ours), so the baseline is 44.5 below the pill's top, not 44. Tier C:
`ios/tabs/basic` 0.46 % to 0.36 %, `second` 0.44 % to 0.33 %, `four` 0.46 % to 0.39 %, `five`
0.48 % to 0.37 %, `badges` 0.54 % to 0.45 %, `badges-all` 0.63 % to 0.54 %, `badges-three`
0.53 % to 0.42 %.

## The Tab API, badges and the page style (macOS 26.6 `tabview/tab-api`; iPhone SE simulator `ios/tabs/badges`, `ios/tabs/page`; 2026-10-04)

| Behaviour | Value | Fixture |
|---|---|---|
| macOS bar with the Tab API | the same segments and content placement as the `tabItem` form ("Home content" 86 × 16 at (137, 134), exact in Tier A); SwiftUI 7.6 paints the selected segment raised in white where 7.2 (the older goldens) filled it darker, shows no badge and does not dim the disabled title | `tabview/tab-api` |
| iOS badges | a red (255, 59, 48) capsule 20 pt tall, at least 19.5 wide ("3"), 34.5 for "New"; on iOS 26.0 its left edge 7.5 right of the symbol's centre and its top 4.5 above the symbol (iOS 27.2: "iOS 27.2 badges" above); the text 13 pt white centred; five tabs fill the window less 23 at each side, their pills 62.95 apart ("The iOS bar's width") | `ios/tabs/badges` |
| iOS page style | the selected page centred in the window (the 120 × 80 colour at (127.5, 293.5)); three 7 pt dots 18 apart on a row 21.5 above the bottom, the current one white and the others white at 45 % (the window behind them is clear, so over a white ground they do not show) | `ios/tabs/page` |

## Not yet covered

The page style's slide animation and the dots' background, badges on list rows, the bar's focus
ring, keyboard access to the bar without focusing it, the hidden tabs' retained state, the
macOS 26.6 segment look (the raised white selection; the 26.2 goldens stay).

## The selected tab's label weight (iOS 27.2, 2026-12-28)

Read from the existing goldens `ios/tabs/basic` (Home selected) and `ios/tabs/second` (Search
selected): the same 10 pt label has about 11 % more ink selected than unselected ("Home" 295
against 266, "Search" 354 against 319, summed over the label's rows) and is half a pixel wider.
The selected label is semibold, the others medium; ours drew every label medium. With the
strings recorded at semibold (iOS text metrics, 12 entries), ours has the same ink as Apple's
for both selected labels (295.3 and 353.5). Frames exact; the pixel figures, which count pixels
off by more than 32, do not see it (0.45 % → 0.46 % and 0.44 %).

