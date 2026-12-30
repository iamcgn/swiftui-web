# UIAlertController and modal presentation

`Packages/UIKitWeb/Sources/UIKitWebCore/Containers/UIAlertController.swift` (decision 0014,
Phase 4): `UIAlertController`, `UIAlertAction`, the alert card and its action buttons, and the
presentation container the scene puts in the window for every `present(_:animated:)` (a
dimming view and the presented view as the card its style calls for). Fixtures
`uikit/alert/basic` (steps present and dismiss), `uikit/alert/sheet`, `uikit/sheet/page`,
captured with the whole window (`UIKitFixture.capturesWindow()`: presentations live beside the
root controller's view), from the iPhone SE simulator on iOS 27.2.

## API

- `UIAlertController`: `init(title:message:preferredStyle:)` (`alert`, `actionSheet`),
  `message`, `actions`, `addAction`, `preferredAction`, `addTextField(configurationHandler:)`
  (the fields sit in the card and type through the host's text input; `textFields` reads
  them), presented with `present(_:animated:completion:)`; tapping an action dismisses the
  alert and runs its handler. `UIAlertAction`: `init(title:style:handler:)` (`default`, `cancel`,
  `destructive`), `isEnabled`.
- `UIViewController.present` / `dismiss` for any controller: `modalPresentationStyle`
  `pageSheet`, `formSheet` and `automatic` show the page sheet card; `fullScreen`,
  `overFullScreen` and the context styles fill the window; a tap outside a sheet dismisses it
  unless `isModalInPresentation`. Appearance callbacks run for presented controllers.
  Presented with `animated`, an alert scales in from 1.15 with a spring over 0.4 s while the
  dimming fades in, and leaves scaling to 0.9 and fading over 0.25 s; a sheet slides up from
  the bottom, eased out over 0.45 s, and back down over 0.4 s (followed, not measured: the
  goldens hold the end states, and the harness settles 1.2 s). `completion` and an alert
  action's handler run when the animation ends; `presentedViewController` clears at once. A
  controller that is already presenting refuses a second `present` (UIKit logs "Attempt to
  present ... which is already presenting ..." and does the same); the first stays. The
  presentation container holds its controller weakly and leaves the window if the controller
  is released while presented.
- Custom transitions (2026-10-04, `Containers/Transitioning.swift`): a presented controller's
  `transitioningDelegate` returning an animator from `animationController(forPresented:
  presenting:source:)` or `animationController(forDismissed:)` drives the presentation itself:
  `UIViewControllerAnimatedTransitioning.animateTransition(using:)` gets a
  `UIViewControllerContextTransitioning` whose `containerView` is the presentation container
  (its dimming is clear for the `custom` style, as the container lays out), with the
  controllers and views by key, `initialFrame(for:)` / `finalFrame(for:)` (the presented view's
  frame as the container laid it out) and `completeTransition`, after which `animationEnded`
  and the presenter's `completion` run and, for a dismissal, the container leaves the window.
  Interaction controllers and `UIPresentationController` are accepted and ignored (transitions
  run to completion; the container still places the presented view). `NavigationPolishTests`.

- Sheet detents, popovers and anchored action sheets (2026-10-04, `Containers/
  PresentationControllers.swift`): `presentationController` is a `UISheetPresentationController`
  for the sheet styles (`detents` with `.medium()`, `.large()` and `.custom(resolver:)`,
  `selectedDetentIdentifier`, `prefersGrabberVisible`, `preferredCornerRadius`,
  `animateChanges`, the delegate; `largestUndimmedDetentIdentifier` keeps the tint behind; the
  scrolling options are accepted) and a `UIPopoverPresentationController` for `popover` and action sheets
  (`sourceView`/`sourceRect`, `barButtonItem`, `permittedArrowDirections`, `arrowDirection`,
  the delegate). A popover adapts to the page sheet on the iPhone unless its delegate answers
  `.none` from `adaptivePresentationStyle`; the adaptive delegate's `shouldDismiss`,
  `willDismiss`, `didDismiss` and `didAttemptToDismiss` run for taps outside a sheet or popover.
  `UIPresentationController` subclasses are accepted (the container lays out). The geometry is
  measured below. `SheetTests`. The alert `severity`
  badge is a Mac Catalyst look (iPhone alerts show none): accepted, not drawn.

## Measured (iOS 27.2)

Frames come from UIKit's own views, read twice each on an iPhone SE, in windows from 320 × 400
to 375 × 667 there, and on an iPhone 17 and 17 Pro Max. The fixtures are 320 × 500.

**Page sheet** (`uikit/sheet/page`, `uikit/popover/adapted`, `uikit/dark/sheet`)
- From the top safe area (62 on the iPhone 17s), 20 where there is none, to the bottom. The top
  corners are 38 pt; the bottom ones are square on all three phones.
- In a short window every sheet covers it. That was seen at heights of 400 to 460 and no longer
  at 480; the switch is drawn at 470.

**Sheet at a detent** (`uikit/sheet/medium`)
- It floats 8 in from the sides and the bottom: laid out at the window's width and scaled by
  (width − 16) / width.
- Its unscaled height is the detent plus the bottom safe area. A custom detent's resolver is
  told the window's height less the sheet's top (647 of 667; with a bottom safe area, taken as
  less that too, not measured).
- The medium detent is 0.63 of that room at window heights 480, 500, 560 and 568, and 0.56 at
  570, 667, 874 and 956. Both shares are fitted; they give every height to the pixel. The
  switch lies between 568 and 570 and does not depend on the width.
- Corners, fitted: 37 on screen at the top; at the bottom 19 on the SE and 53 on the iPhone 17s,
  whose display is round. We take the round ones where there is a bottom safe area.
- The grabber is 60 × 4 before scaling, 6 below the top. Its dark colour is not measured.

**Popover** (`uikit/popover/basic`, `uikit/dark/popover`)
- The presented view is its preferred content size (240 × 120) and no longer spans the arrow,
  which is 24 × 13 and bare glass whatever the view's background. 34 pt corners, no dim.

**Grounds.** On a sheet at a detent and on a popover the system backgrounds are steps on glass,
whichever view inside has them (`Views/PresentedGround.swift`):

| | nothing | primary | secondary | tertiary |
|---|---|---|---|---|
| light | 227 to 231, popover 250 to 254 | 255 | 240 | 245 |
| dark | 32 | 63 | 47 | 63 |
| dark, inside a primary one | 63 | 94 | 78 | 94 |

  The plain and the grouped family read alike; `systemGray6` and an app's own colours do not
  change. Ours are fitted translucent colours, up to 5 levels off in the nested rows. A
  full-height sheet takes the elevated dark backgrounds instead: 28, 44 and 58.
- Our glass is opaque. On iOS what lies behind shows through: a dark popover over white reads
  152 where ours is 63.

**Shadow and edge**, fitted: beside a popover on white the screen reads 244, 250 above and 239
below; around a sheet 193, 196 and 188 on the dimmed 204. The hairline round the glass darkens
the screen by 27 to 37 % at the sides and about 10 % at the top and bottom; we draw 20 % all
round, and nothing for the light rim the dark glass has at its top and bottom. An alert casts a
shadow like a sheet's; ours casts none.

**Dim and tint.** The dim is 20 % black, 48 % in the dark (white reads 204 and 133). Behind an
alert, a sheet or a popover the tint turns grey: `tintAdjustmentMode` reads `.dimmed` there. The
grey is the colour's mean at 80 %, fitted to the system blue: 155 on white as on iOS, 106 on black
where iOS shows 112. Other tints are not measured.

**Alerts** (`uikit/alert/basic`, `sheet`, `textfield`, `textfields`, `uikit/dark/alert`)
- The card is 320 wide on every phone measured, centred, 34 pt corners; 237 over the dim on
  white and 32 on black. Action sheets are laid out the same way.
- A title over a message is 17 pt semibold and leading, 30 in, 23.5 down, 24.5 tall. The message
  is 7 below it, 15 pt in the secondary label's colour, 21 tall for one line and 23 more per
  line (ours draws the lines at the font's own pitch inside that height). The header ends 3
  under it: 79 with one line.
- A title alone is 17 pt regular and centred in a 50 pt header. A message alone is not measured.
- The actions are 48 pt grey capsules, 16 in, 8 apart and 16 from the bottom, with 17 pt medium
  titles, the cancel action like the others. Only `preferredAction` is filled with the tint,
  under a white semibold title. Two share a row, in an action sheet too. iOS may stack two long
  titles; that is not measured and ours stay side by side.
- Text fields share one grey pill, 15 in, 12 under the header and 20 above the actions, 48 per
  field with a 1 pt line between two; the 17 pt field is 35 tall, 15 in and 7 down. iOS focuses
  the first field as the alert appears; ours waits for a tap. The goldens hide the blinking
  caret (`UIKitFixture.hidesCaret()`).
- Anchored to a source (`uikit/alert/anchored`) the card is 240 wide with a 48.5 pt header, on
  the popover's ground, without the cancel action; its two actions stack.

Pixels off the iOS 27.2 goldens, natively, in each fixture's worst step (against the iOS 26
goldens before): `alert/basic` 0.44 % (1.65), `sheet` 0.53 (0.72), `textfield` 0.44 (1.80),
`textfields` 0.75 (1.31), `anchored` 0.54 (0.61), `dark/alert` 0.55 (1.81), `sheet/page` 0.16
(0.38), `sheet/medium` 0.27 (0.78), `dark/sheet` 0.15 (0.36), `popover/basic` 0.15 (0.28),
`popover/adapted` 0.11 (0.25), `dark/popover` 0.24 (0.27).

Open: the medium sheet's drag between detents.

## System sheets (2026-10-12, `uikit/sheets/pickers`, Phase 9 item 43)

`Containers/SystemSheets.swift`: `UIActivityViewController` (`activityItems`, the completion
handler, `UIActivityType`, `UIActivity` and `UIActivityItemSource` accepted),
`UIDocumentPickerViewController` (`forOpeningContentTypes:` with `UTType`s — the type now
lives in WebGraphics so both frameworks share it — `allowsMultipleSelection`,
`forExporting:`, `UIDocumentPickerDelegate`) and `UIImagePickerController` (`sourceType`,
`isSourceTypeAvailable`, `UIImagePickerControllerDelegate` with `originalImage`, `imageURL`
and `mediaType`), and `UIColorPickerViewController` (2026-11-30, Dime: `selectedColor`,
`supportsAlpha`, `UIColorPickerViewControllerDelegate`; `HostedScene.colorPanelHandler`, the
same chooser SwiftUI's `ColorPicker` opens). None draws a sheet of its own: presenting one asks the host from
`viewDidAppear` and dismisses itself when the host answers. The hosts (`HostedScene`'s
`shareHandler`, `fileOpenHandler`, `fileSaveHandler`; a hosting SwiftUI runtime hands its own
to hosted UIKit trees through `_PlatformViewTree.connectHostServices`, and a
`UIHostingController` the scene's to its runtime):

- Browser: the share sheet is Web Share (`navigator.share` with the texts, the first link as
  `url`, a subject as `title`, images and data as files where `canShare` allows), absent in
  some browsers and outside a user gesture, when the sheet completes uncompleted. The
  document picker is a file input (`accept` from the types' extensions, `multiple` for
  several), the image picker an `image/*` input, which a phone offers from its photo library;
  the chosen files' bytes land in memory (`memory:` URLs on wasm, which `Data(contentsOf:)`
  reads) and reach the delegate as URLs named after the originals. Exporting downloads the file.
  The camera is never a source (`isSourceTypeAvailable(.camera)` is false).
- macOS (native host): `NSSharingServicePicker`, `NSOpenPanel` (image types for the image
  picker) and `NSSavePanel`; the picked files' own URLs reach the delegate.
- Headless and the simulator harness: no host services, so the sheets complete uncompleted
  or cancelled at once.
- The colour picker presents a clear full-screen view (`overFullScreen`) and asks for the
  browser's `<input type="color">` or `NSColorPanel`. Each pick becomes `selectedColor`, with
  the selected colour's alpha kept because neither chooser picks opacity, and reaches the
  delegate (`continuously` is false: the choosers do not say whether the user is dragging).
  The chooser closing, or a tap on the clear view, dismisses the picker and finishes it. In a
  representable the runtime's chooser opens and passes the answers for requests no well made
  to the scene (`_HostServices.color`, `answerColor`). Without a chooser the picker finishes at
  once. `DimeUIKitTests` and `HostedSystemSheetTests` cover it.

`SystemSheetTests` (the requests and completions), `HostedSystemSheetTests` (through a
representable — a presented controller in a hosted tree now appears, so its `viewDidAppear`
runs), `Playwright/uikit-sheets-probe.mjs` (Web Share stubbed, files set on the input).
Pixels 1.03 % at rest.

Open: an app's own `UIActivity`s (hosts show their sheets), the share sheet's chosen activity
(hosts do not say), the picker's directories and `asCopy: false`, editing in the image picker,
`PHPickerViewController`, `UIPrintInteractionController`.
