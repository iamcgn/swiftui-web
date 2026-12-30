# Form

Apple docs: [Form](https://developer.apple.com/documentation/swiftui/form),
[FormStyle](https://developer.apple.com/documentation/swiftui/formstyle),
[formStyle(_:)](https://developer.apple.com/documentation/swiftui/view/formstyle(_:)).

## API surface

| API | Notes |
|---|---|
| `Form(content:)` | implemented |
| `FormStyle`: `.automatic` (= columns on macOS in a hosted window), `.columns`, `.grouped`; `formStyle(_:)` | implemented; custom styles are not (Apple's protocol is closed) |
| `Section` in a form | columns: transparent (header and footer are plain rows); grouped: one card per section, the header in the semibold body font 10 above the card, the footer in the subheadline font and the secondary colour at the leading edge 10 below it (macOS 27, 2026-10-11; 26.2 set it in the 13 pt font at the trailing edge), cards 10 apart and a header 30 after the previous section (`form/grouped`, 2026-10-04) |
| Controls as rows: `TextField`, `Toggle`, `Picker`, `Slider`, `Stepper`, `Button`, `Text` | implemented (see the measured table); other views sit in the control column |
| `GroupBox` in a grouped form | implemented (2026-10-04): its content sits bare under the subheadline label (no padding, no card: 37.5 × 35 for a 16 pt text, `form/grouped` `box`) |
| `formStyle` on nested forms | implemented: a nested columns form is a row holding the form at its natural size (`form/grouped` `nested`) |
| `scrollContentBackground(.hidden)` | the grouped form paints no ground of its own, so what is behind shows (`form/grouped-background`) |
| `LabeledContent`, `DisclosureGroup` rows in a grouped form | implemented (`form/grouped-controls`, 2026-12-25) |
| `Form` scrolling indicators | missing (grouped forms scroll through `ScrollView`) |

## Behaviour

`Form` is a composite. `.columns` is a `_FormColumnsLayout` (a `Layout`) over the content: each
row's `HorizontalAlignment._formControlColumn` guide is where its control starts (its label's
width plus 8, the leading edge for rows without a label); the widest guide is the control column;
each row is proposed its own guide plus the control column's width and placed so the guides
meet, so a flexible control fills to the trailing edge while a fixed one keeps its width; rows
are spaced by the default stack spacing (`StackLayoutEngine.spacings`) and the layout is its
content's size, centred by its parent. Controls read the `_formStyle` environment the form sets
on its content and lay out as `_FormLabeledRow`s: label, 8, control (`FormLabeledRowNode`, which
reports the guide and takes its stack spacing from the control). `.grouped` is a `ScrollView`
around `_FormGroupedContent` (`FormGroupedNode`), which walks sections into cards and lays their
rows out with padding and separators; rows there are `.grouped` labelled rows, label leading and
control trailing, as tall as their label.

## Measured (macOS 26.2, `form/basic`, `form/sections`, `form/styles`, `form/steps`, 2026-09-02)

| Property | Value | Probe |
|---|---|---|
| Columns layout | labels right-aligned to the widest label ("Volume" 45), controls at 53; the form is 360 wide because the field and slider fill, 193.29 tall, centred in 320 | `form`, `field` (9.5…360), `picker` (17, 128.5 wide), `stepper` (8.5), `toggle`/`button`/`text` at 53 |
| Row spacing (default stack spacing) | text field ↔ toggle 6, toggle ↔ pop-up 6, pop-up → slider 8.15, slider → stepper 4.74, stepper → button 8.15, button → text 4.74, text → text 0, text → field 8.15, toggle → text 6, text → segmented 8.15, segmented → text 4.74: a checkbox toggle and a text field declare 6, a pop-up and a stepper the 13 pt text's 4.74 above / 8.15 below, a slider and a segmented control 4.74, a button the plain 8 (the text's distance next to text) | `form/basic`, `form/sections` |
| Text field row | label (body font, hidden by `labelsHidden`) on the field's 17 pt baseline: 24 tall, the field proposed the control column (307) | `field` |
| Slider row | 23 tall: the label in the 13 pt font (16 line) 7 pt down, the track 1 pt down and 307 wide | `slider` |
| Stepper, picker rows | the controls' own layout (label + 8 + control), placed so the control starts at the column | `stepper` (64.5 × 26), `picker` (128.5 × 24) |
| Toggle, button, text rows | in the control column (no label column part): checkbox toggle 70 × 18.5, bordered button 53.5 × 24, text 29.5 × 16 | `toggle`, `button`, `text` |
| Section headers and footers (columns) | plain default-font text in the control column, spaced like text | `optionsHeader` (43.5, 176.88), `optionsFooter` |
| A form without labels | its content's size: a lone toggle is 70 wide, centred by a `frame(width: 200)` | `narrowToggle` (145, 288.75) |
| Grouped card | fills its frame; a card inset 20 from every edge (20…340 in 360), black 8/255 with 10 pt corners (approximate); rows 300 wide at x = 30, 10 pt above and below the label's 18.5, 1 pt separators at 20/255 between rows (x 30…330); card height 78 for two rows | `grouped`, `groupedField` (30, 37, 300 × 18.5), `groupedToggle` (30, 76.5), pixels |
| Grouped text field | borderless, its text right-aligned at 330 ("Hello" at 297); it fills the row after its label (2026-12-29, below) | pixels of `form/styles` |
| Grouped toggle | a small 36 × 16 switch (approximate) with its trailing edge at 330, centred on the 18.5 row (overflowing it) | pixels of `form/styles` |
| Model changes | the toggle follows the model; an inserted text row re-lays the form out (48.5 → 72.65 tall) | `form/steps` steps |

## Grouped constants (macOS 26.6, `form/grouped`, `form/grouped-background`, 2026-10-04)

macOS 26.6 lays the grouped form out as 26.2 did (rows 39.5 apart, 30 in), so these fixtures
join the golden set; its slider and button rows carry 26.6's 20 pt controls and were left out.

| Property | Value | Probe |
|---|---|---|
| Header | the semibold body font ("Account" 52.5 × 18.5), 20 from the form's top, 10 above its card | `header` |
| Footer | the subheadline font (11 pt, a 16 line; "Your details." 65 wide) in the secondary colour at the card's leading edge (30), 10 below it (macOS 27, regenerated 2026-10-11; 26.2: the 13 pt font right-aligned at 330) | `footer` (30, 176) |
| Section spacing | cards 10 apart; a header 30 after the previous section's card or footer | `stepper` (260.5 after the footer at 176–192), `box` |
| Rows | the content plus 10 above and below, no minimum (a 16 pt text makes a 36 pt row; a label line 38.5); 1 pt separators between rows | `text` (300), `box` (346) |
| Picker row | the label leading, the value and a 12.5 × 16 chevron box ending at the trailing edge (26.6 look; unmeasured on 26.2) | `picker` |
| Stepper row | 21.5 tall (macOS 27): the label's line with the 26 pt stepper at the trailing edge on its baseline (the control 4.5 above the label's top, its bottom the row's; `_FormRowMode.groupedBaseline`, the stepper's baseline 18.5); 26.2 centred the control on the 18.5 line | `stepper` (260.5, 21.5) |
| Slider row (26.6, not in the golden) | 20 tall: the label leading, the track from 165 to 330 (55 % of the row) | — |
| Button row (26.6, not in the golden) | the bordered button at the leading edge (20 tall on 26.6) | — |
| GroupBox | label (subheadline) 10 in, content 3 below it, no padding or card | `box` 37.5 × 35, `boxed` |
| Nested columns form | a row holding the form at its natural size (a 14 pt checkbox on 26.6: 62.5 wide; 64.5 with 26.2's 16, allowed 2) | `nested` |
| Card look (26.6) | fill black 4/255 over the (246) window with a 0.5 pt hairline of black 18/255 and 10 pt corners; separators 24.5…335 (the 26.2 goldens keep 8/255, no border, 30…330) | pixels |
| Hidden scroll background | the yellow behind the form shows everywhere outside the cards | `form/grouped-background` |

## macOS 27.0.1 (`form/basic`, `form/sections`, `form/steps`, 2026-12-24)

Two identical captures each. The columns are the 26.2 ones; the rows moved:

- Row spacing: toggle → pop-up row 4.74 and toggle → section header 4.74 (6 on 26.2): next to a
  text, and a labelled row starts with one, a checkbox leaves the text's distance
  (Docs/elements/Toggle.md).
- Slider row: 17 tall (23), the track at the row's top and the label about 1.5 down.
- A segmented picker is 3 wider per segment (`form/sections` `segmented`: 174 for two).
- `form/basic` is 184.03 tall (193.29), `form/sections` 162.29 (163.54).

Tier A exact; Tier C `form/basic` 1.33 %, `form/sections` 0.04 %, `form/steps` 0.21 %.

## A checkbox between rows (macOS 27.0.1, `form/toggle-rows`, 2026-12-26)

Two identical captures (frames and pixels). A checkbox row above and below every kind of row in
a columns form:

| Row | Gap under the checkbox above it | Gap to the checkbox below it |
|---|---|---|
| Labelled text field | 6 | 6 |
| Labelled pop-up | 4.74 | 8.15 |
| Labelled slider | 6 | 6 |
| Labelled stepper | 4.74 | 8.15 |
| Button | 6 | 6 |
| Text | 4.74 | 8.15 |
| `LabeledContent` with a text | 4.74 | 8.15 |

A labelled pop-up or stepper row keeps a text's distances from a checkbox; in a plain stack the
same labelled pop-up gets the checkbox's 6 (`toggle/spacing`). `ViewSpacing`'s `keepsOwn`
category carries it (the row's own distance replaces a `fixed` neighbour's).

`form/basic` had been drawing 6 between its toggle and pop-up rows (Apple: 4.74), hidden by a
frame-test exemption left from the 26.2 golden; the exemption is gone and the fixture is exact.
Tier A exact for both; Tier C `form/basic` 1.31 % → 0.41 %, `form/toggle-rows` 0.31 %.

## Grouped control rows (macOS 27.0.1, `form/grouped-controls`, 2026-12-25)

Two identical captures. A 360 × 420 grouped form with two sections; every row is 300 wide at
x 30.

| Row | Apple | Probe |
|---|---|---|
| Slider with a label | 18.5 tall (the label's line): the label leading, the track 55 % of the row (165 wide) at the trailing edge and the row's top (`_FormRowMode.groupedSlider`, `formGroupedSliderFraction`) | `slider` (58.5, 18.5) |
| Button | the bordered button at the leading edge, 53.5 × 24 for "Save" | `button` (98, 24) |
| Toggle | 18.5 tall, the small switch at the trailing edge | `toggle` (143, 18.5) |
| Segmented picker | 21 tall: the label leading, the control at the trailing edge on the label's baseline (`groupedBaseline`; the control's baseline is 17 below its top, `segmentedBaseline`) | `segmented` (182.5, 21) |
| `LabeledContent` | 18.5 tall, the value in the secondary colour at the trailing edge | `labeled` (233.5, 18.5) |
| `DisclosureGroup`, collapsed | 24 tall | `disclosure` (273, 24) |
| Empty text field with a prompt | 18.5 tall; the prompt is black at 0.75 at the trailing edge (`formGroupedPrompt`; light only, dark not measured) | `field` (318, 18.5) |

The selected segment draws black at 50/255 alone over the trough (it used to be painted over the
trough's own fill).

### Content height (2026-12-25)

Twenty-seven throwaway forms were captured to find why `label/corners` has its rows 0.125 low
(they are not in the golden set). The form's scroll content snaps to the window's half-point
grid (a form at 0.2 has its rows at 30, at 0.3 at 30.5, at 106.04 and 105.96 at 136). The
content is as tall as its rows rounded to the nearest half point, and the rows sit centred in it: a
form with one or three 21.25 pop-up rows (content x.25 or x.75) has every row 0.125 lower, a
form with none or two has not, whatever the row kinds, the form's position or whether it
overflows its frame. `FormGroupedNode` rounds its height up and centres its cards.

`form/grouped-disclosure` (2026-12-25, two identical captures) settles the rounding: its rows add
up to 205.65, the content is 205.5 tall and every row is 0.075 higher (the first at 29.925), so
the height goes to the nearest half point, not up. In it an expanded `DisclosureGroup` is one
66.65 row: its 24 pt header, then its content as a column (a centred 16 pt text, a toggle row),
all exact with the layout we had.

`dark/form-grouped` (2026-12-25, two identical captures): the frames are the light ones; the
segment titles are white at 216/255 (228 over the selected pill's 80; we drew them black) and
the empty field's prompt is white at about 0.8 (211 over the card's 37, where the label's
0.85 reads 222; `formGroupedPromptDark`). Tier C 0.63 → 0.30 %.

Tier A exact (`form/grouped-controls`, `label/corners`, `form/grouped`, `dark/chrome`,
`labeledcontent/form`); Tier C `form/grouped-controls` 0.24 %, `label/corners` 0.23 %.

## An empty text field in a form (macOS 27.0.1, 2026-12-29)

Ten fields in a columns and in a grouped form, drawn by a window that is never shown, light and
dark; two runs (the grouped picture differed between the runs in dark only, so dark is not used).

| Field | Shows when empty |
|---|---|
| title only, in a form of either style | nothing: the title is the row's label |
| the same with `labelsHidden()`, an empty title, a `SecureField`, a vertical field, a `Label` as label | nothing |
| with an explicit prompt | the prompt |
| outside a form | the prompt, else the label's text |

A grouped field fills the row from its label to the trailing edge (269.5 of 300 for "Title"), its
text at the trailing edge; with the label hidden the text starts at the leading edge. The title
stays the accessible name of a field without a prompt.

Tier C: `form/steps` 0.18 → 0.00 %, its step 0.21 → 0.03 %, `labeledcontent/form` 0.18 → 0.00 %.
`FormTests.anEmptyFieldShowsOnlyItsPrompt` holds it.

Outside a form a `Label` as the label gives its title as the placeholder. A vertical grouped
field is still sized to its text.

## Pop-ups and menus in a grouped form (macOS 27.0.1, 2026-12-29)

Thirty-seven pickers and menus drawn twice by a window that is never shown, light and dark, all
identical.

| What | Apple |
|---|---|
| A pop-up picker in a row (also with `.menu`, in a `LabeledContent`, a stack, a `GroupBox` or a `DisclosureGroup`) | the bare title and a round button with the chevrons; the title at the button, as wide as the selected option (no selection: the button alone) |
| The button | 20 × 20, large 24 × 24, small 16 × 20, mini 12 × 16; it ends 3.5 before the control's edge; ink at 20/255, disabled 10/255 |
| With the label hidden | the picker leads in the row |
| Under a tint | no colour: title and chevrons in a quieter ink (138/255 light, 149/255 dark, read from pixels) |
| A menu | the same with one chevron; without an indicator the quieter title alone; with a primary action the grey split button as elsewhere |
| In a section's header or footer, and outside a form | the grey pop-up button |

`FormTests.groupedPopUpsHaveARoundButton` holds it: the greys are 10 to 20 apart, under the
pixel tier's threshold of 32, so no golden's figure moved. Not measured: an open menu's button,
right to left, a menu's control sizes (ours keeps its regular metrics) and `extraLarge`.

## `LabeledContent` rows in a grouped form (macOS 27.0.1, 2026-12-29)

Thirty-eight rows in forms 360 and 500 wide (300 and 440 inside the cards), frames read twice from
a window that is never shown, identical. For a row W wide:

| Case | Apple |
|---|---|
| Label and value fit in W with 20 between them, at their natural widths | one line, the value at the trailing edge on the label's baseline |
| They do not (26 + 273.5 in 300; 28 + 262) | the value 8 under the label, still at the trailing edge, both offered W |
| A value naturally wider than 0.55 W | all that the label and the 20 leave (392 for an ideal of 290 in 440) |
| A flexible value (a colour, a field, a slider) | 0.55 W: 165 and 242; beside a wide label what is left, but at least 0.55 W - 10: 155 and 232 |
| A long label beside a flexible value | wraps within 0.45 W |
| A `TextField` as the value | keeps its own label at the value's start, then the field |
| `Toggle`, `Picker`, `Stepper`, `Slider` as the value | themselves with their labels, not form rows |

`FormTests.aLabeledValueTakesItsShareOfTheRow` holds the figures. The rule is worked out from these
rows; Apple's own layout is not known. Rows with a label of several views were not measured.

## Verification (2026-09-02; 2026-10-04 for the grouped constants)

Tier A: 4 fixtures exact (`form/steps` steps included). Tier B, frames exact: Chromium ≤ 0.66 %
pixels, WebKit ≤ 0.45 %; Firefox 4/6 with the two failures the 0.5 pt narrower "Fruit" on the
picker rows (the known hinting class), pixels ≤ 0.75 %. wasm js tests pass.

## Not yet covered

The grouped card's 26.2 corner radius and the small switch's exact size, the disclosure
chevron's exact shape, forms in windows with a
toolbar, keyboard focus order between rows.

## The slider row's label (macOS 27.0.1, `form/basic`, re-read 2026-12-27)

"Volume" spans ink rows 316 … 335 of the 2x image with the 17 pt row starting at 306.76: the
label's line starts at the row's top, as the track does. Ours had it a point and a half
down (ink 319 … 338). `form/basic` 0.28 % → 0.13 %, `form/toggle-rows` 0.23 % → 0.13 %.
Still open there: the stepper row's label reads half a point high on Apple.

