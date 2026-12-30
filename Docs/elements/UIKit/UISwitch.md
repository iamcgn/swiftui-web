# UISwitch

`Packages/UIKitWeb/Sources/UIKitWebCore/Controls/UISwitch.swift`. Fixture `uikit/controls/basic`
(off, on, disabled on).

## API

`isOn`, `setOn(_:animated:)`, `onTintColor`, `thumbTintColor`, `isEnabled`, `preferredStyle`,
`valueChanged` through `UIAction`; a tap or a horizontal pan toggles it; the semantics tree
exposes it as a switch.

## Measured

iOS 27.2 (simulator, 24B8117; `uikit/controls/basic`, `uikit/controls/intrinsic`,
`uikit/autolayout/hugging`, `uikit/view/traits`, `ios/representable/controls`): the switch is
63 × 28. `sizeToFit`, `intrinsicContentSize` and the fitting size agree, with
`alignmentRectInsets` of 2 on the right (so Auto Layout and SwiftUI align a 61 × 28 rectangle
from the frame's origin; `Docs/elements/Representable.md`) and content hugging of 750 on both
axes. The capsule fills the 63 × 28 frame; the knob is a 37 × 24 white pill 2 pt in, with no
shadow. On, the track is `systemGreen` (52, 199, 89; 48, 209, 88 in dark mode); off in light
mode it is (60, 60, 67) at 30 %, the tertiary label colour; disabled, the switch fades
to 50 % as one picture, so the track does not show through the knob. Off in dark mode it is
(235, 235, 245) at 30 %, the dark tertiary label colour (`uikit/dark/basiccontrols`).

iOS 26.0 drew a 68 × 30 switch (a 66 × 30 alignment rect) with a 38 × 25 knob 2.5 in, the off
track `(120, 120, 128, 16 %)`. A fixture whose golden is still from iOS 26 gets that switch
(decision 0028): `UIKitScene._usesIOS26Metrics` is set by `UIKitFixtureRunner` for the names in
the generated `UIKitGoldenBaselines.previous` (`scripts/golden-baselines.py --write`) and by
SwiftUI's representables under the previous platform profile; a switch keeps the metrics it
was made with.

Mac Catalyst draws the Mac switch instead, and the first goldens came from there with the
switch probes carved out; the simulator goldens (decision 0015) compare them exactly. SwiftUI's
`Toggle` on the iOS profile is a different control (`Docs/elements/iOS.md`).
