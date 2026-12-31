# iOS platform profile

The runtime reproduces the macOS look by default. `PlatformProfile.iOS`, selected through the
`platformProfile` environment (fixtures marked `.platform(.iOS)`, the landing page's phone
frame), switches text styles, control geometry and colours to the iOS look. Goldens come from
an iPhone SE simulator on iOS 26 (decision 0015, `scripts/gen-goldens-sim.sh ios`; the Mac
Catalyst route of decision 0013 remains as a comparison tool); the metrics live in
`PlatformMetricsIOS.swift` and `SystemFontMetricsTableIOS.swift`.

## What switches

| Piece | macOS | iOS |
|---|---|---|
| Default text font | 13 pt system font | `.body` (17 pt, 24.5 pt line, baseline 18.5) |
| Text styles | HIG macOS table | HIG iOS table: largeTitle 34 (48.5 line), title 28 (41), title2 22 (32), title3 20 (28), headline 17 semibold, subheadline 15 (21), body 17, callout 16 (24), footnote 13 (18.5), caption 12 (17.5), caption2 11 (16) |
| Bold trait | per style (`text/bold-trait`) | bold for largeTitle, title and title2; semibold for every other style, headline included (`ios/text/bold-trait`: the widths of the w600 faces) |
| Default padding, stack spacing | 16, 8 | 16, 8 (text-to-text 2 for body, 8 sideways); controls keep the plain 8 and let a text's own distances win: 14.81 from a body text down to a control, 8.43 from a control up to a text; a borderless button takes its label's distance above and the plain 8 below on iOS 26.0, and its label's distance below too on iOS 27.2 (14.81 down to a bordered button); a toggle or stepper row spaces like a control, not like its label (`ios/layout/controls`) |
| Button (automatic) | bordered | borderless: body label in the accent colour, red for a destructive role |
| Button sizes and states | bezel sizes | `controlSize`: mini and small are 31 pt capsules of a subheadline label 10 in, large and extra large 54.5 pt capsules of a body label 20 in; a destructive prominent button is a red capsule with a white label; a disabled prominent one wears the bordered fill with its label at 17 %, a disabled plain one its label at 50 % (`ios/button/looks`) |
| Bordered / prominent button | 24 pt rounded rect, 13 pt label | 38.5 pt capsule: body label, 12 pt sideways and 7 pt vertical padding; fill black 41/255 (prominent: the accent, white label) |
| Toggle (automatic) | checkbox | a row filling the proposed width: label leading, the iOS 26 switch (66 × 30: a green (52, 199, 89) or (118, 118, 124) 16 % capsule filling its frame, a 38 × 25 white pill knob 2.5 in, 0.5 from the on end) trailing, text baselines at the row's top; hidden label = the switch alone; disabled: the track at half strength, the knob and the label as they are; in a list row the toggle is its label's 24.5 pt line and the switch overflows it, centred on the line before either is put on the pixel grid (a line at 116.25 has its capsule at 114.5, `ios/dark/form`; ours rounded the line first and drew it at 114.75, 2026-12-27) |
| Slider | 16 pt row, label before the track | 31 pt row filling the width, no label outside a form; a 6 pt track with the accent fill (unfilled: black at 25/255), a white 37 × 24 capsule thumb 4 pt under the frame's top (half a point below the track's centre) whose leading edge is the value's share of the width less 37, rounded to a whole point (iOS 27.2, `ios/dark/slider-thumb`, two identical captures, 2026-12-27: 243 at 1 in 280, 182 at 0.75, 61 at 0.25, 24 at 0.1, 42 at 0.5 in 121, 63 at 0.3 in 247, 142 at 0.5 in 320; 38 × 25, half a point above and an unrounded 19 pt inset had been read off the light golden's shadowed edge), with a soft shadow (13/255 above, 18/255 below, fading over some 12 pt); a stepped slider draws a 3 pt dot (198, 198, 200) per step 8.75 under the centre line; disabled: the whole control at 50 % as one layer (`ios/slider/basic`, iOS 26, re-measured 2026-12-23: Tier C 0.02 %, 2.94 % with the round knob it had) |
| Stepper | 20 × 26 arrows after the label | a row filling the width: label leading, a 94 × 32 control trailing (a 93 × 32 capsule filled (238, 238, 239), black 17/255 here; a 1 pt divider (185) 4 in from its top and bottom; − and + of 13 pt strokes in black, 1.75 thick with the plus 0.5 below the control's centre (iOS 27.2, re-measured 2026-12-26: the minus covers 22.06 pt², the plus's upright is 1.74 across and its ink centres 0.46 below the minus's; `ios/stepper/basic` 0.95 % to 0.83 %); around a list row's 24.5 pt line the capsule is still 32, centred on the line before rounding (286.5 for a line at 290.25, `ios/dark/form`, 2026-12-27; the glyphs stay on the rounded line); a disabled one is drawn the same: re-measured 2026-12-23 on the simulator goldens, the 28 pt capsule, (244) fill and 218/255 glyphs dated from the Catalyst captures; iOS 27.0 differs only in the fill, (233)); text baselines at the row's top; − left decrements |
| TextField | 24 pt bezel | 34 pt rounded border (0.5 pt black 20 % inside, 6 pt corners, text 7 in, baseline 23.5 down; a vertical-axis field keeps 4 pt corners and 7.5: `ios/textfield/vertical` is exact with them. Re-measured 2026-12-27 on iOS 27.2 once the native comparison stopped smoothing fonts: "Hello" starts at 8.5 against our 9, `ios/textfield/basic` 0.88 % → 0.33 %, the rest of it the secure field, which the simulator's capture leaves blank), 26 pt plain with the text at the top, empty or not; automatic = plain; placeholder (189, 189, 190); secure bullets 7 pt at a 10.5 pitch |
| Picker (menu) | pop-up button with the label | the selected value in the accent colour with two chevrons, no box or label: 40.5 tall, the text 12 in and half a point under centre (2026-12-27: its ink centres at 52.65 against 53.15 with the full point); the chevrons' ink 8.5 × 12.5 (1.5 pt strokes, 2.5 between the pair), 6.5 after the text and 14 from the trailing edge (`ios/picker/basic`, re-measured 2026-12-23) |
| Picker (segmented) | equal segments of the widest option + 21 | fills the proposed width in a 31 pt frame; the capsule is drawn 32 tall from the frame's top in (118, 118, 128) at 31/255 (dark: 61/255); the selected segment a white capsule 2 inside it (dark: (193, 193, 204) at 119/255); titles 13 pt regular, the selected one medium (iOS 27.2, 2026-12-26: the ink of an unselected "Small" is 395 against SF regular's 387 and medium's 463, the selected titles sit near medium; iOS 26 drew medium and semibold), 8 pt down, in the opaque label colour — white on the dark appearance (`ios/picker/basic`, `ios/dark/controls`, re-measured 2026-12-23). Without font smoothing (2026-12-27) the titles' ink and width fall between two weights: an unselected "Small" has 3028 against regular's 2692 and medium's 3262 and is 32 wide against 31.5 and 32.5; a selected "Medium" 5362 against medium's 5000 and semibold's 5604. Regular and medium stay, being nearer in pixels (`ios/picker/basic` 0.65 % against 0.83 %). Not matched: in the three-segment golden the selected middle pill is 103 × 24 (4 inside the capsule above and below) where a selected first segment's is 28 tall |
| Picker (menu, in a list row), text field prompt | — | iOS 27.2, re-measured 2026-12-26 on `ios/form/basic`, `ios/textfield/basic`, `ios/controls/settings`, `ios/controls/disabled-inputs`: the row's value ends 16 before the row's trailing edge (was 13), its 7 pt chevrons 6.25 after it, 2.75 before the edge and a quarter point above the row's centre; a prompt is placeholderText, (60, 60, 67) at 30 % — (197, 197, 199) on white, (193, 193, 195) on a disabled field (was an opaque (189, 189, 190)). Tier C `ios/form/basic` 1.07 % → 0.87 %, `ios/dark/form` 1.33 % → 1.15 % |
| Disabled labels | 30 % | iOS 27.2, re-measured 2026-12-26 on `ios/color/tint-states`, `ios/controls/disabled-more`, `ios/toggle/button-style` and their dark twins: a disabled button, button-style toggle, menu button or menu picker draws its label in tertiaryLabel, (60, 60, 67) at 76/255 (dark (235, 235, 245) at 76/255), not black at 24 % (`disabledInk`). Over a bordered or prominent button's fill the label is at 0.75 of that: label and fill together read (80, 80, 86) at 89/255 (dark (173, 173, 183) at 121/255), so (194, 194, 196) on white (`buttonBorderedDisabledInkScale`). Over an on button-style toggle's tint fill it keeps the full 76/255 ((43, 83, 123) at 108/255 together). A toggle's or stepper's label is not dimmed. Text fields, date pills and bar buttons keep their own values |
| Divider | 1 pt, black at 25/255 | 0.5 pt, a hairline (`ios/layout/basics`) of (60, 60, 67) at 74/255, (84, 84, 88) at 153/255 in dark (`ios/divider/basic`, `ios/dark/divider`) |
| DisclosureGroup | grey chevron before the label | accent label, black chevron at the trailing edge; in a form the children are rows 20 further in (`ios/disclosure/basic`, `ios/disclosure/form`; Docs/elements/DisclosureGroup.md) |
| Plain text field, empty | — | 26 pt, like one with text (`ios/dark/controls` `emptyField`) |
| LabeledContent | label, 8, value, hugging | a row as wide as it is offered: label leading, value trailing in the secondary colour; later label views a subheadline column (`ios/labeled/stack`, `ios/labeled/form`; Docs/elements/LabeledContent.md) |
| Link | link blue (0, 104, 218) | the accent; disabled (60, 60, 67) at 76/255 (`ios/link/basic`) |
| Label beside texts | the icon's distances count | a text's: the icon asks nothing above or below (`ios/link/basic` `label`) |
| Picker, inline or navigation link, in a form | radio buttons; a pop-up button | option rows with a checkmark on the selected one, the label a section header or a row; a link row with the value before the chevron (`ios/picker/form`, `ios/picker/link`; Picker.md) |
| ColorPicker | a 48 × 24 rounded well with a 3 pt grey frame | a 28 pt well at the trailing edge of a full-width row: a disc of the colour (radius 9) inside a 3 pt rainbow ring; disabled looks the same (`ios/colorpicker/basic`, `ios/colorpicker/form`; ColorPicker.md) |
| Gauge | green square-cornered bar, 13 pt label | accent capsule under the body label; the accessory capacity style is the progress bar; accessory track and rings at full strength (`ios/gauge/basic`, `ios/gauge/accessory`; Docs/elements/Gauge.md) |
| List (automatic) | inset rows on white | inset grouped: a (235, 236, 236) ground, each section a white card 16 in with 26 pt continuous corners; rows max(56, content + 30) with content 20 in (iOS 27.2: text from 36.5 in a card from 16 to 303.5 of 320; 26.0 and 27.0 drew it 16 in) and centred, 1 pt separators from the content's leading edge to the card's inner edge, none under a card's last row; 35 above a first card without a header and between a card and the next header-less card (`ios/representable/form`); headers in body medium, secondary, 27.5 below the previous card (10 at the top) and 10 above their card; navigation link rows fill the row and end in a 7 × 12 chevron at 30 % |
| SF Symbols | the metrics table's sizes | the same table by point size, weight and scale. Measured on iOS 27.2 for the whole catalog at the table's 23 variants (2026-12-30, two agreeing runs): 42 of 9388 symbols differ from macOS 27, and the iOS profile reads their own rows first (Docs/elements/Image.md). A star has the same size and hangs half a point less below the baseline, `wifi` is half a point shorter (23 × 16.5 at body). `ios/symbol/` and `ios/label/` are exact (`ios/symbol/classes`, `weights`, `descents`); they were checked within 3 pt before |
| Label | icon + 8 + title; in a list a 16 pt slot, 6 to the title | icon + 8 + title outside lists (`ios/label/basic`); in a list row the icon at the large image scale (star 28 × 27), centred in a 24 pt slot it may overflow, 16 to the title, the accent tint (`ios/label/list`; on iOS 27.2 the label is its title's height and the icon, centred on the title, overflows it: rows stay 56 apart) |
| Menu button | a pull-down button | its label in the body font and the accent colour, nothing else: no fill, no chevron (`menuIndicator` has nothing to hide); tertiaryLabel when disabled (see Disabled labels); it lines up with text on the baseline (`ios/menu/basic`); the menu itself opens as the runtime's presentation |
| Section footer | 12 pt text | footnote in the secondary colour, 8 below its card in a 21 pt slot (UIKit's label height around the 18.5 pt line, so the footer probes are ignored while the rows around them are checked), the next card 23.5 below the slot (`ios/list/footer`); a header that follows a footer sits 16 below the slot (`ios/list/footer-header`) |
| ProgressView (linear) | a 20 pt row with an 8 pt pill | a 4 pt accent pill on a (120, 120, 125) 20 % track, no indeterminate segment; a label sits 4 above it in the primary colour (`ios/progress/basic`) |
| ProgressView (circular) | a 32 pt ring or spinner | always the 20 pt spinner, a value included: eight 2.5 pt capsules from 3.5 to 10 pt out, the darkest at 130/255 and the four behind it, anticlockwise, at 108, 86, 64 and 42, where the rest stay; the capture has the darkest up and to the left (iOS 27.2, re-measured 2026-12-27: the macOS radii had been left in place and drew a 31 pt spinner in the 20 pt frame, from 38 % to 12 % with the darkest pointing left; `ios/progress/basic` 0.53 % → 0.03 %); a label below it in the secondary colour |
| List (plain) | 8 pt margins | white, rows 56 with content 16 in, separators 16 in; headers 32 below the previous row, 10 above the next |
| Form | columns | an inset grouped list; a menu picker row keeps its label and puts the value and chevron, in the secondary colour, at the trailing edge; sliders lose their label; text fields are plain; a toggle, stepper or menu picker row is its label's 24.5 pt line and the control overflows it (rows stay 56) |
| NavigationStack | content-sized; no bar (the window's title) | fills its proposal (`ios/nav/sizing`: 320 × 267.5 above a text in a 300 pt column); each screen under its own bar: 117 pt with the large title (34 pt bold, 20 in, its line 65.5 down; 16 in and 64 down on the iPhone) or 64 pt inline (headline, centred), none for an untitled root or a pushed screen with neither title nor back button (`ios/nav/push-noback` fills the stack); a large title takes the list's 35 pt top inset, an inline one does not; `.automatic` on a pushed screen inherits the previous screen's large title (`ios/nav/push`: 117 over the detail) |
| Large title on scroll | — | the title scrolls up with the screen's content, clipped under the 64 pt inline zone; once the content has scrolled its full 53 pt the bar is the inline one, the content frame grows by 53 and its offset shrinks by 53 so what is on screen stays put (`ios/nav/scroll`: a 40 pt scroll leaves the bar large, a far one collapses it); back at the top it expands again (UIKit leaves a programmatic scroll to the top collapsed; a drag expands it) |
| `navigationSubtitle` | not shown | measured on the iPhone SE simulator (iOS 27.0, 2026-12-23). Under a large title the bar is 139 pt, 22.5 more (`ios/nav/subtitle`: the list at 139 against 116.5), the title sits 4.5 lower and the subtitle is an 11 pt medium line in the secondary colour, 16 in like the title, its baseline 18 below the title's. The inline bar stays 64 pt (`ios/nav/subtitle-inline`): the title drops to 15 pt semibold with its baseline 28.25 down and the subtitle is 12 pt regular, secondary, its baseline 48.25 down, each centred. The subtitle scrolls with the large title and the bar collapses once both lines are gone, 75 pt (139 − 64) instead of 52.5: a 40 pt scroll leaves it large, an 80 pt one collapses it to the inline title over the subtitle (`ios/nav/subtitle-scroll`) |
| Search field | the window toolbar | iOS 26 puts a navigation stack's `searchable` in a 46 pt capsule at the bottom of the screen (28 in, the content 76 shorter); presented, the bar hides, the field moves down beside a 48 pt cancel circle, suggestions replace the content and an active scope bar takes a 44 pt band at the top (`ios/search/*`, Docs/elements/Toolbar.md "iOS"). iOS 27.2: a 48 pt glass capsule in an 86 pt band, 28 in presented too, a 36 pt scope band (Toolbar.md "iOS 27.2") |
| DatePicker (wheel) | the field | `.wheel`: a 320 × 216 picker of three columns on a cylinder, the selected row on a 34 pt capsule band, 23 pt labels flattening, narrowing and fading away from it over four rows, months and days going round, tabular hours and minutes (re-measured on iOS 27.2, 2026-12-26) (`ios/datepicker/wheel`, Docs/elements/DatePicker.md "iOS wheel") |
| Back button | none | a pushed screen's bar (unless `navigationBarBackButtonHidden`): a 44 pt circle at (10, 10) filled (246, 246, 246) at 66 % (white behind it reads 249.5, the grey ground 243), a chevron 8 × 16 between its tips of a 3 pt round stroke, its centre 1.5 left and 0.5 below the circle's, in the accent colour; the large title keeps its place below it; pressing pops |
| Push, pop | instant | a 0.35 s ease-in-out slide: the pushed screen arrives from the trailing edge over the old one, which travels 30 % of the width the other way under a black dimming that reaches 10 %; the bars cross-fade; a pop reverses it and keeps the popped screen mounted until it is out. Inferred from iOS, not measurable from goldens |

## Measured (iPhone SE simulator, iOS 26.0, `ios/*` fixtures, 2026-09-10)

Every row above comes from `Fixtures/Goldens/ios/<fixture>/frames.json` and pixels sampled from
`image@2x.png`, all 36 `ios/` fixtures regenerated on the simulator with `scripts/gen-goldens-sim.sh ios`
(decision 0015). Tier A holds every one exact; the only allowances are the symbol table's
extrapolation (`ios/symbol/`, `ios/label/` within 3 pt), UIKit's footer slot (21 around a 19 pt
footnote line: the footer probes are ignored) and its header label ("Header" measures 37 for
SwiftUI's 36). Tier B and C compare pixels within the base 3 % everywhere (dark fixtures over the
black window the iPhone draws).

What the iPhone changed against the Catalyst goldens of 2026-09-05: text 2 to 4 % narrower and
the text styles' own metrics (body's baseline at 18.5, callout's line 23.5, footnote's 19); the
0.5 pt divider; the 66 × 30 iOS 26 switch; list rows whose toggle, stepper and menu picker are
their label's line; a borderless button spacing plainly below; navigation bars of 116.5 (large)
and 64 (inline) with the title 16 in; a scrolled large title blurred under the bar's glass with the
content showing through; opaque screens; a plain list painting black only behind its rows in the
dark appearance; the palette below.

The first nine fixtures had been exact on Catalyst too; the list-backed ones were within 3 pt
there because Catalyst's UIKit cells measured text 1.5 to 2.5 pt narrower than SwiftUI's. That
allowance is gone: the iPhone's cells and text agree.

## Colours and the dark appearance

`ios/color/system` and `ios/dark/system-colors` on the iPhone: the tints match macOS 26's except
in the dark appearance, where grey is (142, 142, 147), indigo (107, 93, 255) and the accent
(0, 145, 255) (`PlatformProfile.iOSLightColors`, `iOSDarkColors` in `Display/ColorTable.swift`).
Labels are opaque black or white; the secondary label is (60, 60, 67) at 60 % (dark:
(235, 235, 245)), the tertiary and quaternary the secondary at half and 0.3 (30 % and 18 %),
which is how `.tertiary` and `.quaternary` resolve on iOS as fills and foreground styles. The
backgrounds: a white window with the (242, 242, 247) grouped ground and white cards in the
light appearance; in the dark one a black window, black text fields, a plain list black behind
its rows only, and the grouped values, a black ground with (28, 28, 30) cards. A navigation
screen is opaque: the list's ground, else the window's colour (`ios/nav/push-noback`,
`ios/dark/nav`). Measured in `ios/dark/controls`: the bordered button's fill (118, 121, 128) at
32 % (the light one (118, 118, 124) at 16 %), the slider's unfilled track at the light alpha in
white, the switch's off track (118, 118, 128) at 82/255 ((38, 38, 41) on black; the light one
(118, 118, 124) at 41/255) and its on track (48, 209, 88), the stepper's pill (230, 230, 242) at
20/255 with opaque white glyphs, a disabled rounded field (5, 5, 5) with its text undimmed
(re-measured 2026-12-23), the placeholder white at 25 %, the selected segment
(235, 235, 245) at 30 % over a (117, 117, 130) 24 % fill (the capture's pixel there is
(193, 193, 204) at 119/255, the two together; until 2026-12-26 ours painted that pixel over the
fill again, (105, 105, 112) on black where Apple's is (90, 90, 95)).

The form controls in the dark appearance (`ios/dark/form-controls`, iOS 27.2, two identical
simulator captures, 2026-12-26): an inline picker's rows and its accent checkmark
(0, 145, 255), a navigation link picker (its value (142, 142, 143) and chevron (90, 90, 95)
over the (28, 28, 30) card, which is the secondary and the tertiary label), the colour well,
the capacity gauge (track (50, 50, 54) over the card, ours (51, 51, 53)) and the accessory
capacity gauge and the progress bar, which share one bar. Every frame and colour is the light
one's dark twin except that bar's track: (61, 61, 65) over the card, which is the system
fill's dark value, (120, 120, 128) at 92/255 (the light one is at 51/255). Ours drew the light
track, (46, 46, 49); it now takes `PlatformMetrics.progressTrackColorDark`. Apple's fill has a
faint vertical gradient, (0, 142, 249) at the top to (0, 145, 255) at the bottom; ours is flat.

## Scroll content under the bar (iPhone SE simulator, iOS 26, `ios/nav/list-scroll`, `ios/nav/ignores`, 2026-10-04)

| Behaviour | Value | Fixture |
|---|---|---|
| `ScrollView` ignoring the top safe area | its probe frame is the safe one (116.5 down, 283.5 tall; 64 and 336 once collapsed) while its content starts at the window's top (row 0 at y 0) and `scrollTo(8, anchor: .top)` lands row 8 at y 0: the collapse grows nothing and shifts no offset | `ios/nav/ignores` |
| `List` under the large title | rows 56 apart from 132.25 (the list 116.5 down with its 15.75 inset); `scrollTo(1, anchor: .top)` collapses the bar (56 ≥ 53) and UIKit re-anchors the row: row 1 at 73.25, 9.25 under the inline bar; `scrollTo(8)` lands row 8 at 79.75, 15.75 under it (the plain scroll view's row 8 lands 52.5 under it). Measured again on iOS 27.2 for targets 1 to 5, grouped and plain alike (throwaway captures, 2026-12-25): targets 2 to 5 all land at 79.75, which is the row's 56 pt cell with its top under the bar (the text sits 15.75 into its cell), and only target 1 lands 6.5 further (73.25). Since 2026-12-25 an identified view in an iOS list row scrolls as its cell, so `row8` is exact in frames and compared by pixels (Tier C 0.50 %, the resting image 0.59 %). The cell lands under the collapsed bar even when the scroll itself collapses it, where a scroll view's content stays put 52.5 lower (`ios/nav/scroll`): `ios/nav/list-scroll-far` scrolls to row 3 from the expanded title (two identical captures; frames exact, Tier C 0.50 %; we landed it 52.5 low before); target 1's extra 6.5 is not reproduced and `row1` stays frames-only with its rows exempt | `ios/nav/list-scroll`, `ios/nav/list-scroll-far` |

## The navigation bar under a status bar (iOS 27.2, 2026-12-30)

A probe app on a 375 × 667 phone (status bar 20) and an iPhone 17 (62), two agreeing runs each:

| | Status bar 20 | Status bar 62 | No safe area (the goldens' window) |
|---|---|---|---|
| inline bar | 20 to 74 | 62 to 116 | 10 to 64 |
| large title bar | 20 to 126.5 | 62 to 168.67 | 10 to 116.5 |
| a list's first row, inline / large | 109 / 126.5 | 151 / 168.67 | 99 / 116.5 |

The bar is 54 (106.5) high and starts at the safe area, or 10 below the window's edge when
there is none. `navigationBarInlineHeight` (64) and `navigationBarLargeHeight` (116.5) hold
that 10, so a stack whose top edge meets an unsafe region takes it off again
(`navigationBarWindowGap`, `IOSStatusBarTests`). A stack lower down the page keeps it, which
is assumed. Not measured: safe areas between 0 and 20, landscape, a stack that ignores the
safe area, the collapsed bar's material behind the status bar.

## The navigation bar's glass (iOS 26)

At rest the bar is transparent over the screen's ground (`ios/nav/basic`, `ios/nav/inline`).
Once content has scrolled under it (`ios/nav/scroll` `row1`, `row8`) a tint of the ink at 37/255
sits at the window's top and eases out over 80 pt (218 at the top, 231 at 40 pt, 246 at 60, 253
at 80 over white), full after a quarter of the collapse; the large title travels with the content,
neither clipped nor faded, and the scroll view keeps painting up to the window's top
(`_navigationBarOverhang`), so the rows show through the glass. Under the glass the title keeps
its colour and is blurred (measured 2026-12-23 on `row1`, 40 pt of scroll: its darkest ink is
(15), and the rest capture moved up 40 pt, blurred with a sigma of 1.5 pt and multiplied by the
tint fits the golden with a mean error of 5.5 of 255, against 22.8 unblurred; it was drawn
unblurred at 24 % of its colour). The blur here is that sigma, growing with the glass.

### iOS 27.2 (`ios/nav/scroll`, `ios/nav/ignores`, recaptured 2026-12-24)

The tint is gone. While the large title is still scrolling (`row1`, 40 pt) it stays sharp and
black with nothing over it, and the rows show under it as they are. The collapsed bar (`row8`)
is a material over the top 64 pt: what is behind it blurred under the window colour (black row
text reads 229 to 243 through it and a (242, 242, 247) grouped ground 251, which fits the window
colour at 0.69; the blur's sigma of 3 pt is fitted, not measured), with a (230, 230, 230)
hairline along its bottom edge (y 63.5 to 64). Tier C against the 27.2 goldens: `row1` 8.31 →
0.76 %, `row8` 6.41 → 0.62 %, `ios/nav/ignores` `row8` 6.48 → 0.63 %. Fixtures still on the iOS 26.0
goldens keep the tint above (`PlatformMetricsPrevious.swift`).

#### Dark (`ios/dark/nav-scroll`, iOS 27.2, 2026-12-25)

Two identical captures. The sliding large title (`row1`) has nothing over it, as in light. The
collapsed bar (`row8`) is not the black window colour: black content reads 8 through it (with a
±1 dither), a (28, 28, 30) list card 18 to 19 (from a list capture that is not in the golden
set, whose scroll position `scrollTo` does not reproduce), and white 17 pt row text 26 at its
brightest. The hairline along its bottom (y 63.5 to 64) reads 33 over the bar's 8, 35 over 11
and 44 over 18: white at about 26/255. Model: the blurred content under (12, 12, 12) at 0.69,
the hairline white at 26/255, the blur 6 pt. The alpha and the blur are fitted and do not fit
both readings at once (the card asks for an alpha near 0.63, the text for 0.72 or more), so the
material is not a plain blend; the mean error over the bar's text is a little over 2 of 255.
Tier B in Chromium: `row1` 0.83 %, `row8` 0.62 %.

iOS 27 draws this differently (`ios/nav/subtitle-scroll`, and `ios/nav/scroll` rendered again on
the iOS 27.0 simulator, 2026-12-23): the large title keeps its full ink while it scrolls, no tint
sits at the top, and the collapsed bar is the plain ground over a 0.5 pt hairline (230) at 64.
The frames are the same on both. The runtime paints iOS 27.2's bar since 2026-12-24 (above), and
since 2026-12-25 the scrolled steps of `ios/nav/subtitle-scroll` are compared by pixels too:
Tier C `row1` 0.78 %, `row2` 0.65 %, `row8` 0.63 %.

The large title's line starts 64 down (`ios/nav/basic` pixels: the S of "Settings" spans 76 to
101; it was drawn 1.5 lower until 2026-12-23).

## Presentations, the tab bar, date pills and selection (iPhone SE simulator, iOS 26.0, 2026-09-18)

Window-captured fixtures (`Fixture.capturesWindow`: the golden is the whole 375 × 667 window,
a step presents first) `ios/sheet/basic`, `ios/sheet/medium`, `ios/representable/sheet`,
`ios/alert/basic`, `ios/dialog/basic`, `ios/tabs/basic` and `ios/tabs/second`, plus
`ios/datepicker/compact` and `ios/list/selection`; the presenting screens are white so the
glass materials blur an app's ground. Tier A holds every probe exact; Tier C is within 1.5 %
(the date picker 2.5 %): the materials are painted as their colour over the dimmed white and
the shadows as rings (`PlatformMetricsIOS.swift`).

- **Sheet** (`ios/sheet/basic`, regenerated on iOS 27 on 2026-10-12 with the whole `ios/sheet/`
  family: the harness built with Xcode 27's SDK no longer loads on the iOS 26 runtime): the
  window dims 20 % black; the card is white, the window's width, from 21 to the bottom (31 on
  iOS 26) with 39 pt top corners, its content centred in it and clipped to the card
  (`sheetsFillWindow`, `sheetTopInset`, `sheetCornerRadius`). With `presentationDetents([.medium])`
  (`ios/sheet/medium`, iOS 27.0, re-measured 2026-12-23; the capture is reproducible to 2/255,
  so this is the resting state) the card floats and is the window-wide sheet drawn smaller:
  - the card spans x 8 … 367 and y 312.5 … 659.5 of the 375 × 667 window (`sheetMediumSideInset`
    8, `sheetMediumBottomInset` 7.5, `sheetMediumHeightFraction` 354.5/667 rounded to the half
    point; it was 6 / 6 / 351 from the iOS 26 capture);
  - its content is laid out 375 wide (and 347 × 375/359 = 362.5 tall) and scaled by 359/375 =
    0.957 about the card's centre (`sheetMediumScalesContent`; `floatingContentScale`): the body
    line's ink is 210 wide where the same text in the large sheet is 219, the title 76 against
    79.5; frames stay unscaled and presses go back through the scale;
  - top corners 39 × 0.957 = 37.3, bottom corners about 21 (`sheetMediumBottomCornerRadius`;
    fitted to the edge's inset by depth: 32 / 20.5 / 15 / 11.5 at 0.75 / 3.75 / 6.75 / 9.75 under
    the top, 16 / 9 / 6 / 3.5 at 0.75 / 3.25 / 5.75 / 8.25 above the bottom), continuous;
  - glass: Apple's fill reads 226 … 232 over the dimmed white (204) and what is behind shows
    through softened (the presenting button's blue (59, 134, 247) reads about (178, 213, 251)
    through it). Drawn as a backdrop blur of 1.5 under white at 0.5 (`sheetMediumGlassBlur`,
    `sheetMediumGlassFill`): the ground is 229.5, the ghost comes out greyer than Apple's
    ((185, 210, 230)) — the glass's vibrancy is not modelled. A hairline outside the card
    (ink, by height: (191) over (198) at the top, (125) over (193) down the sides, (172) over
    (188) at the bottom; `sheetMediumHairlineStops`) and a white line inside the top (252) and
    bottom (246) edges (`sheetMediumHighlightStops`). Apple also darkens the dim around the
    card from 204 to about 195 (a wide shadow): not drawn. Dark appearance: unmeasured, keeps
    `presentationGlassFill`;
  - with `presentationDragIndicator(.visible)` a 57 × 4 grabber 5.5 below the card's top,
    (170, 170, 173) (`sheetGrabberSize`, `sheetGrabberTop`, ink at 0.26 over the glass).
  Only the 375 pt window is measured: the scale is taken as (width − 16) / width, and
  `fraction`, `height` and custom detents float the same way (unmeasured). A
  representable in a sheet lays out like any leaf (`ios/representable/sheet`).
- **A navigation stack in a sheet** (`ios/sheet/nav`, `ios/sheet/nav-titled`, iOS 27,
  sw-ios-sheet-nav, 2026-10-12): the stack has a bar of its own, 5.5 lower than at the window's
  top (`sheetNavigationBarTopInset`: the first form row at 104.5 from the card's top under an
  inline bar, 122 under the large title; 99 and 116.5 at the window's top). `navigationTitle("")`
  is an inline bar drawing no title; the presenting stack keeps its own title and items
  (`NavigationTitleNode` leaves `Runtime.navigationTitle` alone inside a presentation).
- **Navigation bar items** (`ios/sheet/nav`, iOS 27): on iOS a `toolbar`'s items belong to the
  bar of the nearest `NavigationStack` (`NavigationStackNode.registerToolbar`; the window gets
  no toolbar on iOS, `Runtime.showsToolbar`) as 36 pt glass pills 14 below the bar's top and
  20 in from the window's sides, `cancellationAction` leading, the others trailing, the label
  in the body size with 12 pt of pill either side, semibold for `confirmationAction`
  (`_IOSBarItemsView`, `_IOSBarButtonStyle`, hosted and hit tested like the search chrome; the
  glass is approximate: a half-white fill, a faint rim and a soft shadow). A bar with items
  and no title exists at the inline height.
- **Alert** (iOS 27, `ios/alert/basic` and `ios/alert/stacked` regenerated on the iOS 27
  simulator, 2026-10-11, measured again 2026-12-23; iOS 26's 299 pt card with an accent-filled
  cancel button is gone): a 320 pt glass card (237) centred with 34 pt corners over the 20 % dim;
  a 17 pt semibold title and a 15 pt secondary message leading-aligned 30 in, the title 26 from
  the top, the message 10.5 below it (a wrapped title's or message's lines 5 further apart: the
  title from `ios/alert/stacked`, the message from `ios/dialog/basic`); 20 below the message the
  48 pt capsule buttons (black 12 %, the (206) over 237), 16 from the sides and 8 apart whether
  two share a row (140 pt each) or one, or three and more, stack with the cancel button last;
  16 from the bottom. Every label is 17 pt medium, the cancel one too, 1 below the capsule's
  centre; the destructive one (216, 63, 56), the rest the primary colour. The stacked sample's
  card is 1 taller than this gives (297 for 296; not reproduced). Tier C 0.5 % / 0.9 %.
- **Confirmation dialog** (iOS 27, `ios/dialog/basic` regenerated 2026-10-11, measured again
  2026-12-23): a 241 pt white panel with 32.5 pt corners centred on its source (its top rounded
  down to a whole point, kept 16 inside the window), no arrow, no dim, a soft shadow; the same
  17 pt semibold title and 15 pt secondary message 30 in (26.5 from the top, 9.5 apart, the
  message's lines 23 apart), the actions 20.5 below stacked as 208 pt 48 pt capsules 8 apart
  (black 12 %) with medium labels, 16 from the bottom; the cancel button is not shown (a tap
  outside dismisses) and draws nothing. Tier C 0.65 %.
  That golden attaches the dialog to a view filling the window. Attached to a button
  (`ios/dialog/source`, `top-trailing`, `bottom-leading`, iOS 27, 2026-12-23) the panel sits
  above the source with an arrow down at it: the arrow's tip touches the source's edge, the
  panel's edge is 13 from it on half points (a button at y 321.25: the 294 pt panel at 14.5
  to 308.5), the arrow's base about 31 wide with curved shoulders and a rounded tip. With no
  room above (a button at the top) the panel goes below, arrow up (panel from 37.5 under a
  24.5 pt button). The panel stays 9.5 inside the window's sides (x 124.5 to 365.5 for a
  button at the trailing edge, 9.5 to 250.5 at the leading one) while the arrow stays on the
  source's centre; the corner beside the arrow shrinks to the room its base leaves (about 11
  for 32.5). A source with room on neither side has the panel centred on it, as above.
  Tier C 1.55 to 1.73 %. Not reproduced: the rim line, the shadow under the arrow, the glass's
  refraction of the source, and the source's lighter tint while the dialog is up. Not
  measured: how close to the window's top the panel may come before it goes below (the
  runtime uses the 9.5 of the sides).
- **Full-screen cover** (`ios/sheet/fullscreen`, 2026-10-11): `fullScreenCover` fills the
  window with its content over the system background — no card, no inset, no dim. Tier C 0.75 %.
- **Multiple selection in edit mode** (`ios/list/multiselect`, 2026-10-11): every row's content
  moves 40 in for a 22 pt circle 17 from the card's edge: a 1.5 pt (197, 197, 199) ring, or
  the (59, 134, 247) disc with a white check when selected; a selected row fills with
  (209, 209, 214) inside the card. Tier A exact, Tier C 0.75 %.
- **Tab bar** (`ios/tabs/basic`, `ios/tabs/second`): a floating capsule (251, 252, 252),
  270 wide (52.5 in from each side), 58 tall, 23 above the window's bottom, a soft shadow
  below; the content is centred in the window less 83 at the bottom. The tabs share the
  capsule less 6 at each end; the selected tab sits on a 93.5 × 53.5 pill 2 below the capsule's
  top at black 8.6 %, whatever its label; a 24 pt symbol 7.5 below the pill's top and a 10 pt
  medium label on the baseline 44 below it, the accent for the selected tab, the primary colour
  otherwise. A programmatic selection change leaves the pill raised as glass for seconds, so
  `ios/tabs/second` starts on the second tab instead of stepping there.
- **Compact date picker in a form** (`ios/datepicker/compact`): the row spans its width with
  the label leading; each value sits in a pill at the trailing edge ("Mar 15, 2025", "11:09 AM"
  in 17 pt, 13.5 of padding each side of the time and 11.75 each side of the date —
  re-measured 2026-12-23: the date pill is x 219.5 … 342.5, 123 wide, where 13.5 a side drew
  127 (`datePillDatePadding`) — 8 pt corners, black 6.3 %), the pills 5 apart; a date
  alone is 38.5 tall, a picker with a time 40, and the row is that plus 30. Disabled, the pills
  go and the texts stay black. The fixture's hour has two digits: iOS 26 sizes the time pill for
  the wider of its own time and the current one.
- **List selection** (`ios/list/selection`): the selected row fills its 56 pt row across the
  card with (209, 209, 214), the separators beside it hidden; a row outside a `ForEach` is
  identified by its `tag`.

## Open on the simulator

The materials' blur is approximated by their colour and the shadows by rings. Not measured:
a sheet offering both detents and dragging between them, the tab pill's selection animation,
a tap on a date pill (iOS opens a calendar popover). The blur inside the navigation bar's glass is
approximated by the tint alone. The iOS 26 sheets, tab bars, date pills and the single selection keep
their iOS 26 goldens; alerts, dialogs, the cover and the edit-mode selection come from iOS 27.

## The Catalyst route (decision 0013), kept for comparison

`scripts/gen-goldens-ios.sh` still renders the same fixtures in a UIKit window on Mac Catalyst
(iPad idiom). Its text measures 2 to 4 % wider than the iPhone's, its `UIFont` metrics differ
(`Docs/elements/UIKit/UIFont.md`), it draws the Mac switch and slider knob, a Mac window's greys
in the dark appearance with premultiplied PNGs, and the compact date picker, tab bars and sheets
as an iPad would. Nothing from it is committed; `meta.json`'s `host` names the producer.

## Small looks re-measured against the iOS 26.0 goldens (2026-12-23)

Colours read with the goldens composited as straight alpha over the fixture's ground.

- **A navigation link row's chevron** is the tertiary label colour, (60, 60, 67) at 0.3: (197, 197,
  199) on white in `ios/nav/basic` and `ios/controls/settings`. It was black at 0.3, (178).
  `listLinkChevronColor`; dark takes UIKit's (235, 235, 245) at 0.3, which no golden shows.
- **The switch's knob has no shadow**: in `ios/toggle/basic` the off track's (233, 233, 234) and
  the on track's (52, 199, 89) run to the knob's edge above, below and beside it, and
  `ios/dark/controls` shows the same over (38, 38, 41). The 15 % line that was drawn a point
  under the knob (198 on the off track, (44, 169, 76) on the on one) is gone
  (`switchKnobShadowAlpha` 0).
- **The bordered button's fill** is the system fill grey, (118, 118, 124) at 41/255: (233, 233,
  234) on white in `ios/button/basic` and `ios/button/looks`, and (118, 118, 128) at 82/255 in
  `ios/dark/controls` ((38, 38, 41) on black). It was black at 41/255, (214), and white at
  41/255 in the dark appearance, (41).
- **The switch's capsule is 68 wide on its 66 pt frame**: in `ios/controls/settings` both the on
  and the off capsule span x 238 … 306 where the frame ends at 304 (`ios/form/basic` and
  `ios/dark/form`: 222 … 290 on a frame ending at 288), and the knob is 2.5 from either end
  (on: its right edge at 303.5). `ios/toggle/basic` has the switch at the window's edge, which
  clips the 2 pt and made the on knob look 0.5 from the end. `switchSize` 68 × 30 drawn from
  the frame's leading edge; mirrored right to left, unmeasured.
- **The compact date picker's date pill** is 123 wide for "Mar 15, 2025" (see above).

## Native comparisons and font smoothing (2026-12-27)

`CoreGraphicsPainter` drew text with macOS's font smoothing, which thickens stems; the iOS
simulator draws without it. In every iOS fixture our text carried about a quarter more ink
than Apple's ("Ada" in `ios/form/basic`: 4164 against 3549) and that noise hid half-point
differences. `NativePixelTests` now turns smoothing off for iOS fixtures
(`painter.smoothsFonts`); macOS fixtures are painted as before. Of 232 iOS fixtures 196 came
closer, 2 moved away (`ios/picker/basic` 0.97 % → 1.02 %, `ios/sheet/medium/present` 0.48 % →
0.51 %), the sum of the figures fell by 73 points, and `ios/text/*` read 0.00 %. The UIKit
package's comparisons have their own painter and likely the same bias; they are not changed.

In the browser, iPhone text still carries about 15 % more ink than Apple's (2026-12-31): see "Control sizes"
in `Docs/elements/Text.md`.

## Tab bar glass (iOS 27.2, `ios/tabs/basic`, 2026-12-27)

Read from the golden at 2x. The glass is larger than the capsule the pills are laid out in by
2.5 pt on every side: 275 × 63 for three tabs, its rim 50 pt from the window's sides and 20.5
from its bottom. Over white it reads 253 in the middle (249 by its ends and in a band under
the top: the refraction, not drawn), inside a one-pixel rim 20/255 dark at the top, 24 at the
bottom and 65 at the sides (drawn at 22 all round). The shadow falls below only: 3/255 for
5 pt, 2 to 7.5 pt, 1 to 10.5 pt, and a point of 1/255 at the sides.

Ours had drawn four shadow rings under the glass, up to 17 pt out, and blurred them into it:
the capsule read 225 and the selected pill 205 (Apple 253 and 233). Both now read 253 and
231. The comparison's 32-level threshold does not count either difference, so the figures
hardly move (`ios/tabs/basic` 0.46 % → 0.44 %); the rest there is the selected tab's filled
symbol and its heavier label, not yet matched.

## Accessory gauges: the value's place, the marker's surround, dark (iOS 27.2, 2026-12-27)

`ios/gauge/accessory` re-read without font smoothing, and a new `ios/dark/gauge-accessory`
(two identical captures).

- An open ring's value ink spans rows 189 … 224 of the 2x image (19.5 … 37 pt of the 58 pt
  frame); ours was a pixel low. The value is lifted 1.25 pt (was 0.75), a capacity ring's
  0.25 (was 0). Left open: the capacity ring's value is a pixel taller and half a point
  further left on Apple (larger text scaled to fit; needs iOS text metrics).
- The ring round a marker or a linear gauge's knob is a hole in the arc or bar: the goldens'
  alpha is 0 there, and in dark it shows the black ground. Ours painted it white, which in
  dark turned every marker into a white blob. It is now cut out with a clip.
- Dark, measured: rings, bars and markers white; the capacity ring's track white at 89/255;
  the linear capacity track (119, 119, 128) at 92/255; all as ours already drew them.

`ios/gauge/accessory` 0.58 % → 0.45 %; `ios/dark/gauge-accessory` 0.85 % with the white
surround → 0.46 %.

