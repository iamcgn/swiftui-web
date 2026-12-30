# UITextView

`Packages/UIKitWeb/Sources/UIKitWebCore/Controls/UITextView.swift`. Fixtures
`uikit/textview/basic` (a scrolling body, a `sizeToFit` view, a padded and a centred growing view,
a read-only footnote), `uikit/textview/heights` (one-line views at 11 … 28 pt) and
`uikit/textview/looks` (attributed runs with a link, detected links, text around an exclusion
path, the default font, a selection after the "edit" step), measured on the iPhone SE simulator
(iOS 26).

## API

`text`, `attributedText` (runs with `.font`, `.foregroundColor` and `.link`), `font` (nil is
UIKit's default, Helvetica 12, with its iOS metrics), `textColor`, `textAlignment`, `isEditable`,
`isSelectable`, `dataDetectorTypes` (`.link`), `linkTextAttributes` (a `.foregroundColor`),
`selectedRange`, `textContainerInset` (8 above and below), `textContainer.lineFragmentPadding`
(5), `maximumNumberOfLines` and `exclusionPaths`, `isScrollEnabled` and the scroll view API,
`keyboardType`, `returnKeyType`, `autocapitalizationType`, `autocorrectionType`,
`textContentType`, `delegate` (`UITextViewDelegate` refines `UIScrollViewDelegate`:
`textViewShouldBeginEditing`, `DidBeginEditing`, `ShouldEndEditing`, `DidEndEditing`,
`textViewDidChange`, `DidChangeSelection`, `textView(_:shouldInteractWith:in:interaction:)`),
`sizeThatFits`, `intrinsicContentSize`, `becomeFirstResponder`, `resignFirstResponder`. Editing
goes through the substrate's multi-line text input (`TextInputInfo.isMultiline`), as SwiftUI's
`TextEditor` does; the keyboard attributes reach the input element.

## Measured

- Lines start `textContainerInset.left + lineFragmentPadding` in (5.5 for the T of the body
  text), and the first baseline is the top inset plus the ascender rounded up to the pixel
  (24.5 for 17 pt under the 8 pt inset). The pitch between lines is the font's line height
  rounded up to the pixel (20.5 for 17 pt, 15.5 for 13 pt): TextKit's line fragments sit on
  the pixel grid.
- `sizeThatFits(size)` lays the text out in `size.width` less the insets and twice the padding,
  and answers the text's used width plus the padding on both sides and the horizontal insets, by the label
  height for the lines (`UIFont.labelHeight`: 13.5, 14.5, 16, 17, 18, 19.5, 20.5, 24, 29, 33.5
  for 11 … 28 pt) plus the vertical insets. `uikit/textview/heights` pins the ten heights;
  "Padded" at 15 pt in 12 pt insets is 42 tall.
- `sizeToFit` therefore narrows the view to the text and keeps the height of the wider layout:
  "Two lines of / text" at 17 pt proposed 200 wide becomes 100.5 × 57 (`fitted`): the text's
  90.5 and the 5 pt line fragment padding on both sides, so it keeps its two lines. iOS 26 left
  the padding out. A text view that does not scroll lays out
  only the lines its container holds (41 pt holds two 20.5 pt lines); a scrolling one lays
  out every line and its content height is the label height for them plus the insets.
- A non-editable text view paints the same; the simulator's capture of a scrolling text view
  shows no indicators (they are hidden until a scroll).
- Pixels: `uikit/textview/basic` 2.85 % and `heights` 2.26 % off the simulator's capture, the
  band every text-only fixture sits in (`uikit/label/basic` 2.82 %): glyph rasterisation, not
  placement.

## Attributed text, links, selection, exclusion paths (2026-10-04)

Measured on `uikit/textview/looks`:

- Attributed runs draw in their own fonts and colours on one baseline per line, the lines on
  the tallest run's pitch (a 15 pt run beside 17 pt ones sits on the 17 pt baseline). A
  two-line paragraph wraps greedily: "…red end, a" stays on the first line (268 wide in 278)
  where SwiftUI's text would move "a" down to balance the lines
  (`TextLayoutOptions.balancesTwoLines`). `boldSystemFont` is the semibold face.
- Links (`.link` runs, and URLs starting `http://`, `https://` or `www.` detected in a
  non-editable view with `dataDetectorTypes` containing `.link`) draw in iOS 26's link blue
  (0/136/255) with no underline; the simulator's capture shows detected links untinted,
  which UIKitWeb does not copy. A tap on a link asks the delegate and opens the URL through
  the scene; an editable view detects nothing.
- The selection paints while the view is editing: a highlight from a point above the line
  band to its bottom (347–368.5 for the band at 348, 21.5 tall), 194/210/231 over
  systemGray6 (a darkening of the ground; UIKitWeb fills 204/221/238), with 2 pt bars in
  20/111/225 at both ends and 10 pt knobs, the start's above and the end's below. The
  highlight's edges come from the widths of the line's text up to the selection (recorded
  as `Select ` and `Select some`). The browser's own selection is not mirrored into
  `selectedRange`.
- Exclusion paths: a line whose 20.5 pt band a path's bounds cross starts after the path
  (its right edge plus the 5 pt padding) when the path lies in the left half, ends before it
  in the right half; "Wraps around / the box on / the left side" start 85 in beside an
  80 × 50 box, the lines below start at 5. A band with less than a quarter of its width
  left (a path across the whole line) holds no text: the line moves down to the first band
  with room, in the view's drawing and its layout manager alike. Lines are laid out paragraph by paragraph (the
  recorded engine needs each paragraph's lines recorded).
- The default font is Helvetica 12 with iOS's metrics (ascender 11.04, descender −2.76,
  13.8 pt lines, cap height 8.61): a one-line view is 30 tall. The browser draws Helvetica
  where it has it (`UIFont.installedFonts`).
- The scroll indicator shows while a drag scrolls the text and fades after (`UIScrollView`).

Tier C within 4.6 % (approximate: the detected links' tint, the handle shapes, glyph
anti-aliasing). Open: `selectedTextRange` and the browser's selection, data detectors other
than links, `UITextView.textLayoutManager`, exclusion paths in the middle of a line.

## UIKeyInput, UITextInput and UITextInteraction (uk-text-input, 2026-10-12; `Controls/UITextInput.swift`)

An app's own view that conforms to `UIKeyInput` (`hasText`, `insertText`, `deleteBackward`;
`UITextInputTraits` with defaults) or `UITextInput` (positions and ranges as character offsets:
`UITextPosition`, `UITextRange`, `text(in:)`, `replace(_:withText:)`, `selectedTextRange`,
`beginningOfDocument`/`endOfDocument`, `caretRect(for:)`, the marked-text and comparison
members with defaults, `inputDelegate`) and can become first responder is a text field to the
host: its semantics node carries a text element over its bounds (`paintsCaret`, Return not
submitting, the traits as the element's attributes; a `UITextInput`'s document as the text).
The scene keeps a shadow of the text the host last had and turns each whole-text report into
`insertText`/`deleteBackward` calls (the common prefix kept) or, for `UITextInput`, one
`replace` of the changed range (the common prefix and suffix kept) with the caret placed after
it and `textWillChange`/`textDidChange` around; the host's selection arrives as
`selectedTextRange` (UTF-16 offsets converted) with `selectionWillChange`/`selectionDidChange`.
`UITextInteraction(for: .editable)` added to the view makes a tap begin editing. The view
paints its own text and caret. `TextInputProtocolTests`.


## TextKit (2026-11-14; `Controls/TextKit.swift`)

TextKit 1 as UIKit code drives it. A text view has its own `textStorage`, `layoutManager` and
`textContainer` (the container follows the view's width inside its insets); a stand-alone
`NSTextStorage` given an `NSLayoutManager` given an `NSTextContainer(size:)` works too (link
hit-testing over a label). Glyphs are the text's UTF-16 units one for one, so glyph and
character ranges are the same. The lines come from the text engine with the text view's own
wrapping at the container's width less its line fragment padding (a zero or unbounded width
leaves the text unwrapped); a line fragment is the container's width wide and a line pitch tall
and owns the characters up to the next line's first (its trailing space and newline); its used
rectangle is the line's width with the padding either side. In a stand-alone storage the
paragraph style spaces the lines (2026-12-05, GistHub's Markdown through StyledTextKit): a line
fragment also takes its paragraph's `lineSpacing` below the line, and a paragraph's last line
its `paragraphSpacing` and the next paragraph's `paragraphSpacingBefore`; the text's last line
takes none. A glyph sits after the width of
the line's text before it, so `boundingRect(forGlyphRange:in:)`, `location(forGlyphAt:)`,
`enumerateLineFragments`, `characterIndex(for:in:fractionOfDistanceBetweenInsertionPoints:)`
and the rest answer from that; a text view's layout manager answers for the text as the view
draws it (fonts, insets, alignment). Every storage edit is processed at once or, inside
`beginEditing()`/`endEditing()`, gathered into one at the last `endEditing()`; the storage's
delegate and layout managers hear it, and a text view shows its storage's text and attributes.
Setting the view's text fills the storage. On wasm `NSTextStorage` is WebFoundation's
`NSMutableAttributedString` (whose mutators report each change); on the host it wraps
Foundation's.

`UITextView` is a `UITextInput` with UTF-16 positions, as `selectedRange`: `selectedTextRange`,
`text(in:)`, `replace(_:withText:)`, `insertText`/`deleteBackward` (a whole character),
`caretRect(for:)` (2 points wide at the glyph's left edge, the line's height; a subclass may
override it), `firstRect(for:)` and `closestPosition(to:)` (after a character when past its
middle). Its host input stays the text field's: the scene's key-input relay skips it.

Not done: exclusion paths and the extra line fragment after a final newline in the layout
manager's answers, glyph drawing (`drawGlyphs`), TextKit 2 (`textLayoutManager`),
`UITextView(frame:textContainer:)`. `TextKitTests`.

## Styling edits (2026-12-05; IceCubes' status editor)

`allowsEditingTextAttributes` (off by default, as in UIKit) lets the person style the text:
`toggleBoldface(_:)`, `toggleItalics(_:)` and `toggleUnderline(_:)` (`UIResponderStandardEditActions`)
put the style on each run of the selection unless all of it has it already, in which case they take
it off, keeping the selection and telling the delegate the text changed; with nothing selected they
change the typing attributes. Bold and italic swap the run's font for the one with the trait;
underline sets `.underlineStyle`, which the view draws as one line a tenth of the point size below
the baseline (1 pt thick per 17 pt) for any style, under the run's characters on each line it reaches (measured as the selection's highlight is, since one drawn fragment can hold several runs in the same font). With the Objective-C runtime the main menu's
Format ▸ Font holds Bold ⌘B, Italic ⌘I and Underline ⌘U, which reach an editing text view that
allows them through `canPerformAction(_:withSender:)`; a responder whose class doesn't implement
these actions doesn't take them, so the keys still reach `pressesBegan` elsewhere.
`TextViewLooksTests.stylingEditsTheSelectionWhenAllowed`.

Not done: the edit menu's own Format submenu, `UITextField.allowsEditingTextAttributes`, and
underline styles other than a single line (thick, double, dotted).
