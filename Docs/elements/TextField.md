# TextField, SecureField

Apple docs: [TextField](https://developer.apple.com/documentation/swiftui/textfield),
[SecureField](https://developer.apple.com/documentation/swiftui/securefield),
[TextFieldStyle](https://developer.apple.com/documentation/swiftui/textfieldstyle),
[onSubmit(_:)](https://developer.apple.com/documentation/swiftui/view/onsubmit(_:)).

## API surface

| API | Notes |
|---|---|
| `TextField(_ titleKey:text:prompt:)`, `TextField(_ title: S, text:prompt:)`, `TextField(text:prompt:label:)` | implemented; the prompt, else the label's text, is the placeholder (macOS shows no separate label outside `Form`) |
| `TextField(_:text:prompt:axis:)`, `TextField(text:prompt:axis:label:)` | implemented (2026-10-03): `.vertical` wraps the text at the field's width and grows a line at a time; `lineLimit` caps the lines, `lineLimit(_:reservesSpace:)` and a range reserve them; the host's element becomes a `<textarea>` whose Return still submits |
| `TextField(_:value:format:prompt:)`, `TextField(value:format:prompt:label:)`, `TextField(_:value:formatter:prompt:)`, `TextField(value:formatter:prompt:label:)` | implemented: the value's text is shown; typing is held in the field and parsed into the value on Return or when focus leaves (text that does not parse restores the value's text); `.number`, `.percent`, `.currency(code:)` and `NumberFormatter` on wasm come from `WebFoundation` (en_US, held to Foundation by `NumberFormattingTests`) |
| `TextField(_:text:onEditingChanged:onCommit:)` and the single-callback forms, the `formatter:` + callbacks form | implemented: `onEditingChanged` runs with focus coming and going, `onCommit` on Return |
| `SecureField(_:text:prompt:)`, `SecureField(text:prompt:label:)` | implemented (bullets painted, `<input type=password>` in the browser) |
| `TextFieldStyle`: `.automatic`, `.roundedBorder`, `.squareBorder`, `.plain`; `textFieldStyle(_:)` | implemented; custom styles are not (Apple's protocol is closed) |
| `onSubmit(_:)`, `onSubmit(of:_:)`, `SubmitTriggers` | implemented (Return in the field; triggers ignored) |
| `autocorrectionDisabled(_:)`, environment `autocorrectionDisabled` | implemented: the element's `autocorrect` and `spellcheck` |
| `labelsHidden()`, `disabled(_:)` | implemented (hidden labels change nothing on macOS; disabled dims and blocks focus) |
| `submitLabel(_:)`, `SubmitLabel` | implemented: the element's `enterkeyhint` (`done`, `go`, `send`, `join`, `route`, `search`, `next`; `return` and `continue` leave it unset) |
| `textContentType(_:)`, `UITextContentType` (shared with UIKitWeb) | implemented: the element's `autocomplete` token (`email`, `username`, `current-password`, `one-time-code`, `given-name`, …) |
| `keyboardType(_:)`, `UIKeyboardType` | implemented: the element's `inputmode` (`numeric`, `decimal`, `tel`, `email`, `url`, `search`) and `type` (`email`, `url`, `tel`, `search`) |
| `textInputAutocapitalization(_:)`, `TextInputAutocapitalization` | implemented: the element's `autocapitalize` (`off`, `words`, `sentences`, `characters`) |
| `@FocusState`, `focused(_:)` | implemented (Docs/elements/Focus.md) |

## Behaviour

`TextField` is a composite: its body reads the `TextFieldStyle` environment and makes a
`_TextFieldCore`, the primitive that lays out, paints and owns focus. Editing lives in the
host: the canvas host keeps a real transparent `<input>` (`type=password` for secure fields; a
`<textarea>` for a vertical field) over the field's text, with the same font and line height,
so typing, IME composition and copy/paste are the browser's; every `input` event pushes the
value into the binding through `Runtime.textField(_:didChange:)`, Return calls
`textFieldDidSubmit` (a text field submits on Return even as a textarea; Shift-Return keeps
the newline), focus and blur call `textField(_:focused:)`, and `select`, key and pointer
events report the selection through `textField(_:selectionStart:end:)`.

The caret and the selection are painted by the node (`TextInputInfo.paintsCaret`), so the
native host and the browser draw the same frame: the element's own caret is transparent and
its `::selection` highlight invisible (a style rule the host installs). The caret is a
`textCaretWidth` bar (1 pt in the text colour on macOS, 2 pt in the accent on iOS) the line's
height at the selection's start; a range fills `textSelectionColor` behind the lines it spans.
Both are unverified against the platforms (the goldens never focus a field).

A value field (`format:` or `formatter:`) keeps what the user types in an edit buffer: the
binding's text is only parsed when they press Return or focus leaves, so a half-typed number
does not snap back; text that fails to parse leaves the value alone and the field shows the
value's text again. A vertical field counts its lines from the wrapped layout's height (the
recorded text engine returns one line carrying the wrapped height) and lays them out at the
line pitch (16 on macOS; 26 on iOS, the body line plus the plain style's extra). A press on the canvas focuses the field (`focusedTextFieldIdentifier`)
and the host focuses the element. The semantics tree carries a `textField` node whose
`TextInputInfo` (text, placeholder, secure, text rect, font, enabled) the host mirrors.

## Measured (macOS 26.2, `textfield/basic`, `textfield/styles`, `textfield/steps`, 2026-09-02)

| Property | Value | Probe |
|---|---|---|
| Rounded-border field (default) | 24 pt tall, flexible width (fills 320, two share 156 each, `frame(width:)` honoured) | `empty`, `halves`, `narrow` |
| Text line | 6 pt from the leading edge, 16 pt line on a 17 pt baseline (4 pt above and below): a bordered button and a text label in a baseline row share it | `rowLabel` (y + 4), `rowButton` |
| Bezel | white fill (249/255), a 1 pt border of black at 38/255 (macOS 26: 23/255) drawn *outside* the frame; continuous corners, 7 pt outside and 5.75 pt inside (fitted to the 20 × 20 pixels of a corner, mean error 0.9 of 255; the circular 6 and 5 we had: 7.3) | pixels of `empty`, `narrow` |
| `.squareBorder` | identical to the rounded style on macOS 26 | `square` |
| `.plain` | the bare text line: 16 tall, text at x = 0, no bezel | `plain`, `plainEmpty` |
| Placeholder | the title in the secondary colour (black at 50 %), same position | `empty`, `secureEmpty` |
| Text colour | primary (black at 85 %) | `filled` |
| Secure bullets | 5.5 pt discs, 8 pt pitch, the first 7.5 pt in, centred 5 pt above the baseline; the placeholder shows when empty | `secureFilled` |
| Disabled | text at about 30 % (approximate); fill and border as enabled (macOS 26 filled with white at 192/255) | `disabled` |
| Model changes | the field repaints and its neighbours re-lay out (`On`/`Off` echo) | `textfield/steps` |
| Ideal width | text or placeholder width plus the insets (assumed; no golden) | — |

## Measured (macOS 26.6, `textfield/vertical`, `textfield/formatted`, plain style, 2026-10-03; iOS 26, `ios/textfield/vertical`)

The plain style keeps these goldens off the rounded bezel, whose metrics moved on macOS 26.6
(21 pt tall) while the older goldens stay at 26.2.

| Property | Value | Probe |
|---|---|---|
| Vertical field, wrapped | two 16 pt lines in 200 pt: 32 tall; one line stays 16 | `wrapped`, `short`, `single` |
| `lineLimit(3, reservesSpace: true)` on an empty field | three lines, 48 | `reserved` |
| `lineLimit(2)` on three lines of text | two lines, 32 (no ellipsis: the text is clipped) | `capped` |
| `lineLimit(2...4)` | the text's two lines, 32 | `ranged` |
| Ideal width (`fixedSize`) | the shown text's unrounded width plus 4: "Hello" 34.95, "1,234" 37.3, "$12.50" 45.09, the placeholder "Placeholder" 75.56 when empty (ours rounds widths to the half point: within 2) | `fixedText`, `int`, `currency`, `fixedEmpty` |
| Formatted text | `.number` 1,234 and 3.14159, `.percent` 25%, `.currency(code: "USD")` $12.50, `NumberFormatter()` 42 | `int`, `double`, `percent`, `currency`, `formatter` |
| iPhone, plain two lines | 52 (two 26 pt lines); rounded 60 (the lines plus 8); a rounded single line 34 | `plain`, `rounded`, `short` |
| iPhone, drawing (measured 2026-12-23 on the same iOS 26 golden) | the lines 26 apart, each at the top of its 26 pt slot (cap tops 6 and 32 below a plain field's top; drawn 24.5 apart before); in the rounded border the first line's box 3.75 down (1.25 higher than a one-line horizontal field's) and the text 1.5 further out than the 7.5 it wraps at (ink at 44.5 for a field at 37.5); the border a point wide across the frame's edge, (227) on both sides, where a horizontal field has half a point of (204) inside; the placeholder (197, 197, 199) | pixels of `plain`, `rounded`, `short`, `reserved` |
| iPhone, rounded empty field with three reserved lines | 84.287: two 26 pt lines, the placeholder's own 24.287 and 8 (a rule not yet pinned down; the probe is approximate) | `reserved` |

## Verification (2026-09-02; forms 2026-10-03)

Tier A: 6 fixtures exact (`textfield/steps` steps included; `textfield/formatted` within 2 pt
for the ideal widths, `ios/textfield/vertical` without its reserved field). Tier B, frames
exact: Chromium ≤ 0.53 % pixels on the older fixtures, the forms ≤ 2.3 % (glyph edges of the
wrapped lines), WebKit ≤ 0.39 %, Firefox ≤ 0.66 %. Tier C ≤ 2.26 %. `TextFieldFormsTests`
cover the value field's commit on Return and blur, the callbacks, the caret with and without a
selection, and the keyboard attributes reaching the input info. `Playwright/textfield-probe.mjs` types
into the overlay input in headless Chromium: the binding, the echo text, the focus ring and
blur on Tab all follow. wasm js tests pass.

## Not yet covered

Focused look (the ring is an accent stroke, unverified), the caret and selection colours and
widths (unverified), the rounded bezel on macOS 26.6 (21 pt; the goldens stay at 26.2),
`lineLimit` on a horizontal field, a vertical field's ellipsis past the limit (clipped here),
keyboard focus order between fields and buttons, IME candidate window placement by hand, the iPhone reserved-lines rule.

## Native editing (2026-10-12, pf-native-text)

The macOS host's text input client (`RuntimeView`, `NSTextInputClient`) keeps an editor per
focused field — a selection in UTF-16 offsets and the input method's marked range — and tells
the scene, which paints the caret, the selection and a 1 pt underline under the marked text
(`TextFieldNode.markedRange`, `HostedScene.textField(_:markedRange:)`; the host's own caret
draws only for scenes that paint none). Typing replaces the selection; Delete, forward
delete, word delete, the arrows with Shift, Home / End (⌘←/→), Select All and Return (a newline
in a multi-line editor that does not submit) come through `doCommand`; a click in the field
puts the caret at the nearest glyph boundary by the text's advances and a drag extends the
selection. An input method's `setMarkedText` replaces the previous marked text (else the
selection) and puts the caret where the method says inside it; `insertText` commits over the
marked range; `firstRect(forCharacterRange:)` places the candidate window at the caret and
`characterIndex(for:)` answers from the advances. `NativeTextAndWindowTests.selectionAwareEditingAndMarkedText`;
a Japanese IME session by hand stays with `pf-browser-sessions`.

2026-12-26 (`button/disabled-inputs`, `ios/controls/disabled-inputs` and their dark twins): a
disabled plain field's text is black at 112/255 on macOS (white at 112/255 in dark), stronger than
a bezelled field's; an iOS disabled rounded field is (250, 250, 250) in light and keeps its text's
colour. iOS 27.2 draws a plain field's text with its cap top 7 below the frame's top (ours was 6;
also `ios/textfield/basic` `plain`), so the text rectangle sits a point lower than the baseline guide.

2026-12-26, macOS 27.0.1 (`textfield/styles` `plain`, `plainEmpty`; `textfield/vertical`): a plain
field's text is black at 249/255 (a bezelled field's is the label colour, (33) opaque over its
white), its prompt black at 191/255, and disabled its text is black at 112/255. Light appearance
measured; in dark the text is white at 249/255 (not measured; the disabled 112/255 is, on
`dark/disabled-inputs`) and the prompt keeps its dark colour. Tier C: `textfield/vertical` 1.30 % (2.43), `textfield/styles` 0.05 %
(0.40), `textfield/formatted` 0.35 % (0.97).

## Long and aligned text (macOS 27.0.1 `textfield/long`, `textfield/aligned`; iOS 27.2 `ios/textfield/long`, `ios/textfield/aligned`, `ios/search/long`, 2026-12-29)

| What | macOS | iOS |
|---|---|---|
| At rest, more text than room | starts at its beginning, cut off at the edge of the text rectangle, also when aligned to the end | its start and "…", aligned as the field asks |
| A prompt with more text than room | cut off | "…" |
| A search field at rest | not measured | no "…": the text fades out evenly over 50 pt, gone beside the clear circle, which shows at rest too when there is text |
| While editing | focusing selects everything and stays at the start; a caret leaving the visible part comes to the middle of it, limited at the text's ends | the whole text, scrolled so that the caret shows; "…" again when the field is left |
| `multilineTextAlignment` | places the text, the prompt and a password's bullets | places the text and the prompt (a password is left out of captures) |

SwiftUI's own focus never arrives in the capture harness, so the iOS editing look was read from
scratch captures (not committed) in which the fields' `UITextField`s became first responder. A
caret after the text stands at the right edge, one before it at the left. A caret moved to the
20th of 39 characters from the start stood about 9 before the right edge; ours keeps 9 pt of the
text after the caret in sight from that one place, and scrolls no further than it must.

`ios/search/long` and `ios/search/tokens` are captured once settled (`.settles()` on the fixture:
the harness waits before the first picture as it does after a step). Without it UIKit was still
fading the clear circle in: seven captures of the long field showed anything from no circle to a
whole one and differed nowhere else. A presented step was left out: five captures of it never
agreed, in the list as well as the field, cause unknown. Ours scrolls a presented search to its
caret as other iOS fields do.

macOS's scrolling was read as numbers, not from a picture: both field styles in a window that is
never shown, the field made first responder there and its field editor's scroll position read for
carets set by offset (142 pt visible: the caret lands 70.6 from the left in both directions; 158
in the plain style: 77.7 going left, and going right the text's end stops it earlier). SwiftUI's
own focus and mouse selection were not exercised.

The hosts follow the painted text: `TextInputInfo.textOffset` moves the Mac host's caret and
candidate window, and `textAlignment` aligns the browser's input. Not measured: alignment under
a right-to-left layout, in a vertical field, and a search field's long prompt.

2026-12-29, macOS 27.0.1, bezels: `.automatic`, `.roundedBorder`, `.squareBorder`, secure and vertical
fields at the small, regular and large sizes, enabled and disabled, light and dark, drawn twice by
AppKit in hidden windows with identical pictures. Every one has the same two colours: a border of
black at 38/255 (dark: white at 23/255) and a fill of white at 249/255 (dark: (23, 23, 23) at
249/255). Disabling a field changes only its text. The numbers are read from pixels: the field's own
`backgroundColor` is `textBackgroundColor`, opaque white or (30, 30, 30), which is not what the bezel
draws, and no named `NSColor` tried has the border's alpha (`separatorColor` is 0.098).
`ListStripesTests.aDisabledFieldIsDrawnAsAnEnabledOne` holds them: the differences from the macOS 26
values are under the pixel tier's threshold.

2026-12-31, macOS 27.0.1, control sizes (`textfield/sizes`, two agreeing captures):

| | mini | small | regular | large | extraLarge |
|---|---|---|---|---|---|
| Bordered height | 19 | 21 | 24 | 24 | 24 |
| Plain height | 11 | 13 | 16 | 16 | 16 |
| Text | 9 pt | 11 pt | 13 pt | 13 pt | 13 pt |
| Border corners (fitted) | 5 | 6 | 7 | 8 | 10 |

A small field counts its line as 13 where a `Text` at 11 pt takes 14; the plain one draws its text
from the frame's top. The corners are fitted: each size differs from Apple's picture by no more
than the regular size does. Tier A exact, Tier C 0.27 %. Not measured: a font set on a sized field
(it wins over the size's), a vertical field, the square border and secure fields, and focus.
