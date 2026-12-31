# Picker

Apple docs: [Picker](https://developer.apple.com/documentation/swiftui/picker),
[PickerStyle](https://developer.apple.com/documentation/swiftui/pickerstyle),
[pickerStyle(_:)](https://developer.apple.com/documentation/swiftui/view/pickerstyle(_:)),
[tag(_:)](https://developer.apple.com/documentation/swiftui/view/tag(_:)).

## API surface

| API | Notes |
|---|---|
| `Picker(_ titleKey:selection:content:)`, `Picker(_ title: S, selection:content:)`, `Picker(selection:content:label:)` | implemented |
| `Picker(_:sources:selection:content:)`, `Picker(sources:selection:content:label:)` | implemented (2026-10-04): the sources' common value is the selection and a choice writes to every source; sources that disagree select no option (the pop-up shows no title) |
| `tag(_:includeOptional:)` | implemented: the tag as an optional of its type too, so an optional selection matches it |
| Image and `Label` options | implemented: an option holding an image shows itself in a segment or the pop-up (a text option shows its title in the style's font); the radio group laid options out as themselves already |
| `Divider` and `Section` in a pop-up's content | implemented: the open menu shows a separator and a small secondary header between the rows (`PickerNode.menuEntries`) |
| Keyboard focus | implemented, approximate: a focused segmented control draws the accent ring around its selected segment, a radio group around its selected circle (no focused golden) |
| `palette` style | outside a menu, the segmented control on macOS and iOS, as Apple draws it (`picker/palette`, `ios/picker/palette`); inside a menu its icon row is not drawn |
| `tag(_:)` | implemented as a layout value; a `ForEach` option without a tag uses its id |
| `PickerStyle`: `.automatic` (= pop-up on macOS), `.menu`, `.segmented`, `.radioGroup`, `.inline` (= radio group on macOS), `.palette` (= segmented outside a menu); `pickerStyle(_:)` | implemented; custom styles are not (Apple's protocol is closed) |
| Opening the pop-up menu | implemented through the presentation layer (`Docs/elements/Presentation.md`): a menu of the options below the button, the selected row checked; a row press selects and closes, a press outside closes (look approximate) |
| Segmented and radio selection by press | implemented |
| `controlSize(_:)` on the pop-up | implemented 2026-12-23, measured (`picker/sizes`, below); the segmented control and the radio group too, 2026-12-31 (`picker/choice-sizes`, below) |
| `labelsHidden()`, `disabled(_:)` | implemented (hidden: control only; disabled: lighter fill, dimmed titles, presses ignored) |
| Option images, `Label` options, `Divider` in menus, `Section` in menus, keyboard navigation | missing (options contribute their text only in the pop-up and segmented styles) |

## Behaviour

`Picker` is a composite whose body reads the selection (so observation tracks it) and the
`PickerStyle` environment, then hands `_PickerHost` the label, the content and a setter.
`PickerNode` mounts the label (body font, dimmed when disabled) and the content, and walks the
content's layout leaves through `ForEach` entries and unary-modifier proxies (`_collectOptions`)
to find the options and their tags. For the pop-up and segmented styles it never lays the option
views out: like `NSPopUpButton` and `NSSegmentedControl` it shows each option's text (the joined
`Text` descendants) in its own title nodes, so probes inside such options are not recorded, as
with Apple. The radio group lays the option views out on rows. A press on a segment or a radio
row calls the setter; a press on the pop-up presents a `_MenuList` of the titles as a menu.

## Measured (macOS 26.2, `picker/basic`, `picker/forms`, `picker/steps`, 2026-09-02)

| Property | Value | Probe |
|---|---|---|
| Label | body font (18.5 line), 8 pt before the control, centred on the pop-up and segmented control, on the first row's baseline for the radio group; the whole picker is its natural size (a `frame(width: 200)` centres it) | `menu` 128.5 wide, `fixed`, pixels |
| Pop-up button | 24 pt tall, width = 12 + widest option + 47.5 (92.5 for "Banana"), fill black 20/255, 6 pt corners, the selected title 12 pt in in the 13 pt point font on the 4 pt line, up/down chevrons 7 wide 10.5 pt before the trailing edge (feet 1 pt above/below the centre line, 3.5 rise, 1.5 stroke, black 216/255); the width follows the widest option, not the selection | `menu`, `menuHidden` (92.5 × 24), `picker/steps` |
| Pop-up disabled | fill black 10/255, title and chevrons at 73/255 | `disabled` |
| Segmented control | 24 pt tall, equal segments of the widest option + 21 (66 for "Banana": 198 for three, 132 for two), fill 20/255 with 6 pt corners, selected segment a 6 pt pill at 50/255, titles centred in the 13 pt point font at black 137/255 (selected 152/255), 1 pt dividers at 43/255 between unselected neighbours (extent approximate) | `segmented` 234 wide, `fixedSegmented`, `picker/steps` |
| Radio group, inline | rows of a 16 pt circle (fill 25/255, selected 36/255 with a 5 pt dot at 216/255) 5 pt before the body-font option, rows 6 pt apart; group width 102 = label 28 + 8 + 16 + 5 + 45, height 3 × 18.5 + 2 × 6 = 67.5 | `radio`, `radioApple` (100, 152.75), `inline` |
| Custom label | a `Label` keeps its own layout (24 icon + 8 + text) and the row grows to 24 | `labelPicker` 160.5 × 24 |
| In a row | centred with a text and a button: pop-up 92.5 wide next to "Row" and "OK" | `row`, `rowPicker`, `rowButton` |
| Selection change | the pop-up title, the selected segment and the radio dot follow the model | `picker/steps` steps |

## The disabled segmented control on iOS (27.2, 2026-12-29)

The capsule and the selected pill are the enabled ones at half opacity together: the pill reads 255
over white and (45, 45, 48) over black (`ios/controls/disabled-more`, `ios/dark/disabled-more`). We
faded the two apart, the pill by a fitted 0.6, and drew 252 and (53, 53, 56). Under the pixel
tier's threshold, so `IOSSmallLooksTests` holds it.

## Verification (2026-09-02)

Tier A: 3 fixtures exact (`picker/steps` steps included). Tier B, frames exact: Chromium
≤ 0.92 % pixels, WebKit ≤ 0.49 %; Firefox 0/5 with every mismatch the 0.5 pt narrower "Fruit"
(x 43.25 vs 43, widths 128 vs 128.5: the `Vegetables` glyph-hinting class), pixels ≤ 1.46 %.
wasm js tests pass.

## Control sizes (macOS 27.0.1, `picker/sizes`, 2026-12-23)

The pop-up button at each `controlSize`, two options ("Apple", "Banana"), sized to the wider:

| | mini | small | regular | large | extraLarge |
|---|---|---|---|---|---|
| Control | 64 × 16 | 78.5 × 20 | 92.5 × 24 | 100.5 × 28 | 114.5 × 36 |
| Option font | 9 pt | 11 pt | 13 pt | 13 pt | 13 pt |
| Text inset | 8 | 10 | 12 | 14 | 18 |
| Chrome (width less the widest option) | 31.5 | 39.5 | 47.5 | 55.5 | 69.5 |
| First text baseline | 11.5 | 14 | 16.75 | 18.75 | 22.75 |
| Corners | 4 | 5 | 6 | capsule | capsule |

The label is the body font at every size, 8 before the control (a mini picker with its label
is 18.5 tall, the label's line). The chevrons are a smaller pair at mini and small (ink 6 wide,
6.5 and 8.5 from the trailing edge), a larger pair at large and extraLarge (ink 9.5 wide, 10.5
and 13.5 from the edge); `PlatformMetrics.popUpGeometries` holds them, read from the ink at 2×
and within half a point of Apple's. The regular control measures on macOS 27 as it does in the
26.2 goldens. A plain `Text` under `controlSize(.mini)` or `.small` is itself drawn at 9 or
11 pt on macOS 27 (20.5 × 11 and 24 × 14 for "Fruit"); the runtime does that since 2026-12-31
(`toggle/text-sizes`, Docs/elements/Text.md), and the fixture sets the size on each picker.

Tier A exact (21 probes); Tier C 0.20 %.

### Segments and radio buttons (macOS 27.0.1, `picker/choice-sizes`, 2026-12-31)

Two agreeing captures, "Apple" and "Banana" without the label:

| | mini | small | regular | large | extraLarge |
|---|---|---|---|---|---|
| Segments: height, and a segment's width past the widest title | 16 | 20 | 24 | 28 | 36 |
| Corners | 4 | 5 | 6 | capsule | capsule |
| First text baseline | 11.5 | 14 | 17 | 19 | 23 |
| Radio circle | 12 | 14 | 16 | 18 | 18 |
| Its dot | 4 | 5 | 5 | 5 | 5 |
| Circle to title | 1 | 4 | 5 | 5 | 5 |
| Radio row height | 12 | 14.12 | 18.5 | 18.5 | 18.5 |
| Option font | 9 pt | 11 pt | 13 pt | 13 pt | 13 pt |

Radio rows stay 6 apart and the colours are the regular size's. `PlatformMetrics.choiceGeometries`
holds them: the frames are Apple's, the corners, dots and baselines are read from the pixels at 2×.
Tier A exact; Tier C 0.12 %. A mini or small row whose title is taller than one line is not measured:
it keeps the one-line height. Focus rings and held looks at these sizes follow the shapes, unmeasured.

## macOS 27.0.1 (`picker/basic`, `picker/forms`, `picker/steps`, 2026-12-24)

Two identical captures each.

| What | macOS 27.0.1 | macOS 26.2 |
|---|---|---|
| Segment width | widest title + 24 (`picker/basic`: 206 for three) | + 21 (197) |
| Segment titles | the label colour, black at 216/255, selected or not | 152/255 selected, 137/255 otherwise |
| Segment divider | black at 75/255 | 43/255 |
| Selected radio button in the harness window | the accent with a white dot | black at 36/255 with a dark dot |

Tier A exact; Tier C `picker/basic` 0.06 % (3.43 % before), `picker/steps` at most 0.07 %
(4.65 %), `picker/forms` 0.26 %.

## macOS 26.6 (observed 2026-10-04, `picker/options` out of the golden set)

On macOS 26.6 (SwiftUI 7.6) every picker in a leading-aligned column stretches to the proposed
width (360 for a 360 pt window), the pop-up is 20 pt tall and the segmented control 22, and the
radio group's rows are 22.5 apart (18.5 lines, 4 between); the runtime keeps the 26.2 metrics of
the goldens above (natural width, 24 pt controls, rows 6 apart), so that fixture stays out of
Tier A and the unit tests (`PickerOptionsTests`) hold the behaviour instead.

## iOS: inline and navigation link pickers in a form (iOS 27.2, `ios/picker/form`, `ios/picker/link`, 2026-12-26)

Two identical simulator captures of each fixture.

**Inline.** In a form or list the options are rows (56 pt each, the option at the row's
leading edge, 36), and the selected row has a checkmark in the accent (0, 136, 255) at the
trailing edge: its ink is 15 × 14.5 and ends 4.5 before the row's content edge (284 in a
320 pt form). Outside a section the picker is a section of its own and its label is that
section's header (44.5 pt before the first row, the list's header text). Inside a
`Section` the label is an ordinary row above the options (`Above`, `Size`, `Small`,
`Large` are four rows of one card). Pressing a row selects its option.

**Navigation link.** A row with the label at the leading edge, the selected option (or the
`currentValueLabel`) in the secondary colour (138, 138, 142) ending 22 pt before the
content edge, and the list's link chevron (7 × 12 ink, ending 2.5 before the edge). With no
navigation stack above it the row is a disabled link's: label and value at half strength
(`ios/picker/form` `link`). That 22 pt is the link row's, so `NavigationLink` labels in an
iOS list now end there too (`linkRowChevronReserve`).

Ours: the checkmark is the `checkmark` symbol at body semibold, whose ink is 14.5 × 11.5,
so it is 3 pt shorter than Apple's; its trailing edge matches.

**The link picker's page** (2026-12-30, a probe app on a 375 pt wide window, two agreeing runs).
The pushed page is a list of the options as checkable rows, 56 each, the first 35 below the
bar. Its title is the first text of the picker's label, always inline: a `Label`'s title, or
the first text of an `HStack` or `VStack`. Options in sections keep their sections and
headers (the first rows 44.5 and 218.5 below the bar). Choosing another option sets it and
goes back at once; choosing the selected one leaves the page open. `labelsHidden` changes
neither the row, whose label still shows, nor the title. Ours does the same; the probe
presses rows that no fixture can reach, so `IOSPickerRowsTests` holds it.

Not measured: the inline style outside a list on iOS, an inline picker's label with
`labelsHidden`, a page for a label without any text (ours has no title), the pressed row's
highlight, the `.wheel` style (still a menu here). The dark appearance is measured in
`ios/dark/form-controls` (Docs/elements/iOS.md): the same frames, the dark accent and labels.

## The palette style outside a menu (macOS 27.0.1 `picker/palette`, iOS 27.2 `ios/picker/palette`, 2026-12-27)

Two identical captures on each platform. Apple draws a palette picker that is not in a menu
exactly as the segmented control: on macOS the text picker is 243 × 24 with its label and
207 × 24 with the label hidden (the frames of `picker/basic`'s segmented picker), the same
selected pill, dividers and disabled inks; on iOS it fills the width, 31 pt tall, pixel for
pixel the segmented picker beside it, at 320 and at 160 wide.

Symbol-only options (macOS, both styles): three symbols make a 79.5 pt control, 26.5 pt per
segment, where text segments are the widest title plus 24. Here that is the widest symbol
(16.5) plus 10 (`segmentImagePadding`). One set of symbols was measured, so "widest plus 10"
rather than a fixed 26.5 is an assumption.

Pixels: `picker/palette` 0.53 % (the rest is the symbols' drawing), `ios/picker/palette` 1.20 %.

Not measured: the palette inside a menu (its icon row), symbol-only segments on iOS,
`paletteSelectionEffect`.

## Not yet covered

The real menu look (highlighted rows), `palette` icons, the macOS 26.6 metrics above.

2026-12-26 (`button/disabled-more`, `dark/disabled-more`; macOS 27.0.1): a disabled segmented
picker keeps its track (black at 20/255), shows the selected segment at 35/255 and draws every
title at 66/255 (`segmented`). iOS's disabled segmented and menu pickers are in
`ios/controls/disabled-more` and its dark twin, and matched without a change.


## The regular pop-up's chevrons and the segment divider (macOS 27.0.1, `picker/basic`, 2026-12-27)

Read from the golden at 2×.

| What | macOS 27.0.1 | Before |
|---|---|---|
| A chevron's ink | 7.15 × 4.5: a 5.75 × 2.75 path stroked 1.5 with round ends | 8.5 × 5 (7 × 3.5) |
| Between the two chevrons' feet | 3.5 (1.75 either side of the middle) | 2 (the ink touched) |
| The pair's centre | 13.85 before the trailing edge | 14 |
| Segment divider | 1 × 14, black at 60/255 over the track (reads 180 on the track's 235) | 1 × 12 at 75/255 (166) |

The button's width is unchanged (gap 18.75 + width 5.75 + trailing 11 = 35.5). The macOS tab
bar's dividers keep 75/255 and the 6 pt inset: no capture shows that bar.

Tier C: `picker/forms` 0.14 % to 0.10 %, `picker/sizes` 0.20 % to 0.18 %, `picker/steps` 0.07 %
to 0.05 %, `dark/tint` 0.14 % to 0.13 %; `picker/basic` 0.05 %.

Right to left: Docs/elements/Layout.md, "Right-to-left layout".
