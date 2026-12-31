/// Platform constants that SwiftUI does not document. Every value here must be backed by a
/// fixture in `Fixtures/Sources` and recorded in `Docs/elements/`; until measured, a value is
/// marked `// unverified`. The values below are macOS's (the reference profile); `iOS` in
/// PlatformMetricsIOS.swift overrides the ones measured on iOS goldens. Nodes read them through
/// `PlatformMetrics.<name>` (PlatformMetricsAccessors.swift, generated), which resolves against
/// the table of the profile currently laying out: `ViewNode` selects it from its environment's
/// `platformProfile` on every layout and paint entry, so a subtree can render in another
/// platform's look (`.environment(\.platformProfile, .iOS)`).
package final class PlatformMetricsTable: @unchecked Sendable {
    package init() {}

    /// `.padding()` with no length.
    package var defaultPadding: CGFloat = 16          // macOS 26.2: fixture layout/padding-default
    package var scenePadding: CGFloat = 20            // macOS 27.0.1: fixture layout/scene-padding (every edge, .minimum too)
    /// Default stack spacing and `Spacer` minimum length.
    package var defaultSpacing: CGFloat = 8           // macOS 26.2: fixtures layout/spacing-default, layout/spacer-min-length
    /// `Divider` thickness.
    package var dividerThickness: CGFloat = 1         // macOS 26.2: fixture layout/divider
    /// `Divider`'s colour where it is not the ink at `dividerAlpha` (iOS), in light and in dark.
    package var dividerColor: RGBA?
    package var dividerColorDark: RGBA?
    package var dividerAlpha = 25.0 / 255             // macOS 27.0.1: layout/divider, dark/divider (white in dark)

    // Bordered buttons (macOS 26.2: fixtures button/basic, button/styles; pixels sampled from goldens)
    package var buttonHeight: CGFloat = 24
    package var buttonHorizontalPadding: CGFloat = 12
    package var buttonLabelSize: CGFloat = 13              // label line is 16 pt: point-size metrics, not .body
    package var buttonCornerRadius: CGFloat = 6
    package var buttonFill = Color(storage: .system(.controlInk), opacityMultiplier: 19.0 / 255)
    package var buttonPressedFill = Color(storage: .system(.controlInk), opacityMultiplier: 43.0 / 255)   // held (macOS 27.0.1 window, light and dark)
    package var buttonPressedOverlayAlpha = 0.1                      // held: the ink over a filled bezel (prominent, a toggle that is on, a checked box)
    package var buttonTintedPressedFillAlpha = 38.0 / 255            // held: the tint's fill, 13/255 at rest
    package var buttonBorderlessPressedAlpha = 217.0 / 255           // held: the borderless label's ink, half at rest
    package var buttonBorderlessDisabledAlpha = 64.0 / 255           // a disabled borderless or accessory bar label's ink
    package var buttonPlainPressedAlpha = 0.75                       // held: a plain label, whatever its colour
    package var toggleBorderlessOnDisabledAlpha = 102.0 / 255        // a disabled borderless toggle that is on: middle grey at this alpha, in dark too
    package var toggleButtonOnQuietFill = Color(storage: .system(.controlInk), opacityMultiplier: 32.0 / 255)   // an accessory bar toggle that is on
    /// A borderless button's label: the ink at half strength (button/styles `borderless`,
    /// button/looks `destructiveBorderless`: black at 128 of 255).
    package var buttonBorderlessLabel = Color(storage: .system(.borderlessLabel))   // the ink at 128 of 255, at 140 in dark (the secondary label)
    /// A bordered button is its label plus 4 pt above and below (32 for a 24 pt Label, label/basic).
    package var buttonVerticalPadding: CGFloat = 4
    // Control sizes (button/looks, macOS 27.0.1): 13, 20, 24, 28 and 36 pt bezels for mini to
    // extra large around 9, 11, 13, 13 and 13 pt labels padded 8, 10, 12, 14 and 18; the mini and
    // small bezels' corners are 4 and 5, and the large and extra large ones are capsules. iOS
    // overrides measure ios/button/looks.
    package var buttonMiniHeight: CGFloat = 13
    package var buttonSmallHeight: CGFloat = 20
    package var buttonLargeHeight: CGFloat = 28
    package var buttonExtraLargeHeight: CGFloat = 36
    package var buttonMiniFontSize: CGFloat = 9
    package var buttonSmallFontSize: CGFloat = 11
    package var buttonLargeFontSize: CGFloat = 13
    package var buttonMiniHorizontalPadding: CGFloat = 8
    package var buttonSmallHorizontalPadding: CGFloat = 10
    package var buttonLargeHorizontalPadding: CGFloat = 14
    package var buttonExtraLargeHorizontalPadding: CGFloat = 18
    package var buttonMiniVerticalPadding: CGFloat = 1               // an 11 pt line in 13
    package var buttonSmallVerticalPadding: CGFloat = 3              // a 14 pt line in 20
    package var buttonLargeVerticalPadding: CGFloat = 6              // a 16 pt line in 28
    package var buttonExtraLargeVerticalPadding: CGFloat = 10        // a 16 pt line in 36
    package var buttonMiniCornerRadius: CGFloat = 4
    package var buttonSmallCornerRadius: CGFloat = 5
    package var buttonSmallUsesTextStyle = false                     // iOS: mini and small labels are the subheadline
    // The disabled look (button/looks, macOS 27.0.1): the label at a third of its 86 % (73 of
    // 255 for 219) over the fill at half strength (10 of 255); a prominent button keeps its
    // accent at 69 % under a white label at half strength; a plain button's label at 50 %. iOS
    // overrides measure ios/button/looks.
    package var buttonDisabledLabelAlpha = 1.0 / 3
    package var buttonProminentDisabledLabelAlpha = 0.5
    package var buttonProminentDisabledFillAlpha = 176.0 / 255
    package var buttonProminentDisabledKeepsTint = true              // iOS: the bordered fill with a faint label
    package var buttonPlainDisabledAlpha = 0.5
    package var buttonDisabledFillAlpha = 0.5
    package var buttonProminentDisabledUsesPlainFill = false         // iOS: a disabled prominent button wears the bordered fill
    // button/looks, macOS 27.0.1: a destructive role changes nothing in the harness's window (the
    // bordered label stays the label colour, the prominent fill the accent, the borderless label
    // grey). iOS tints all three red (ios/button/looks).
    package var buttonDestructiveTintsLabel = false

    // Toggle (macOS 26.2: fixtures toggle/basic, toggle/styles; pixels sampled from goldens, Docs/elements/Toggle.md)
    package var checkboxSize: CGFloat = 16
    package var checkboxBaseline: CGFloat = 13                   // a bare checkbox's first text baseline (a LabeledContent row puts it 1 below the label's top, label/corners)
    package var checkboxLabelSpacing: CGFloat = 5
    package var checkboxCornerRadius: CGFloat = 5                // from the corner ramp at 2×, approximate
    package var checkboxFillOn = 36.0 / 255
    package var checkboxFillOff = 25.0 / 255
    package var checkboxPressedFillOff = 48.0 / 255                  // held (macOS 27.0.1 window, light and dark)
    package var checkboxDisabledFillOn = 18.0 / 255              // approximate
    package var checkboxDisabledFillOff = 13.0 / 255
    // Control sizes (toggle/sizes, macOS 27.0.1): 12 / 14 / 16 / 18 / 18 pt boxes for mini to
    // extra large with 9 / 11 / 13 / 13 / 13 pt labels. The mixed state (toggle/looks on macOS
    // 26.6): a 2 pt dash across the box's middle.
    package var checkboxMiniSize: CGFloat = 12
    package var checkboxSmallSize: CGFloat = 14
    package var checkboxLargeSize: CGFloat = 18
    // The label sits 1 pt from a mini box and 4 from a small one (5 from the others): the
    // toggles are 48.5 and 60.5 wide around 35.5 and 42.5 pt labels.
    package var checkboxMiniLabelSpacing: CGFloat = 1
    package var checkboxSmallLabelSpacing: CGFloat = 4
    package var controlMiniFontSize: CGFloat = 9
    package var controlSmallFontSize: CGFloat = 11
    package var checkboxMixedDashInset: CGFloat = 4                 // the dash from 4 to 12 of a 16 pt box
    package var checkboxMixedDashWidth: CGFloat = 2
    // Switch sizes (toggle/sizes, macOS 27.0.1): tracks 36 × 16, 44 × 20, 54 × 24, 64 × 28 and
    // 80 × 36 for mini to extra large; pill knobs 21 × 13 inset 1.5, 26 × 16, 32 × 20 and 38 × 24
    // inset 2, and 47 × 30 inset 3.
    package var switchMiniSize = CGSize(width: 36, height: 16)
    package var switchMiniKnobSize = CGSize(width: 21, height: 13)
    package var switchMiniKnobInset: CGFloat = 1.5
    package var switchSmallSize = CGSize(width: 44, height: 20)
    package var switchSmallKnobSize = CGSize(width: 26, height: 16)
    package var switchLargeSize = CGSize(width: 64, height: 28)
    package var switchLargeKnobSize = CGSize(width: 38, height: 24)
    package var switchExtraLargeSize = CGSize(width: 80, height: 36)
    package var switchExtraLargeKnobSize = CGSize(width: 47, height: 30)
    package var switchExtraLargeKnobInset: CGFloat = 3
    // The knob's soft shadow (toggle/styles pixels: the track reads 51 / 255 next to the knob and
    // 44 two points away, over its 36): two rings around the knob.
    package var switchKnobShadowRingAlpha = 0.045
    package var switchKnobShadowRingSpread: CGFloat = 1
    package var checkboxAccentCheckAlpha = 1.0                      // an active window's checkbox: the accent fill with a white check (unverified)
    package var checkMarkWidth: CGFloat = 2                       // approximate
    package var checkMarkAlpha = 222.0 / 255
    package var checkMarkDisabledAlpha = 66.0 / 255               // approximate
    package var switchSize = CGSize(width: 54, height: 24)
    package var switchKnobSize = CGSize(width: 32, height: 20)
    package var switchKnobInset: CGFloat = 2
    package var switchLabelSpacing: CGFloat = 8
    package var switchTrackOn = 36.0 / 255
    package var switchTrackOff = 25.0 / 255
    /// Disabled control labels keep 30 % of their alpha (66/216 for the primary label colour).
    package var disabledLabelOpacity = 0.3
    /// The ink of a disabled control's label where the platform has a colour for it rather than
    /// the label's own at `disabledLabelOpacity`. iOS 27.2: tertiaryLabel, (60, 60, 67) or in dark
    /// (235, 235, 245) at 76/255 (ios/color/tint-states, ios/controls/disabled-more and their dark twins).
    package var disabledInk: Color? = nil
    /// The share of `disabledInk` a bordered or prominent button's label keeps over its fill.
    /// iOS 27.2: the label and the (118, 118, 124) at 41/255 fill read (80, 80, 86) at 89/255
    /// together, so the label is at 0.224 = 0.75 of its 0.3 (dark: (173, 173, 183) at 121/255).
    package var buttonBorderedDisabledInkScale = 1.0

    // TextField (macOS 26.2: fixtures textfield/basic, textfield/styles; pixels sampled, Docs/elements/TextField.md)
    package var textFieldHeight: CGFloat = 24
    /// A field's text at mini and small, and its border's and fill's corners at every size but
    /// regular (textfield/sizes, macOS 27.0.1): the height is the line and 8.
    package var textFieldFontSizes: [ControlSize: CGFloat] = [.mini: 9, .small: 11]
    /// A small field's line: a point under the 14 a small `Text` takes (textfield/sizes).
    package var textFieldLineHeights: [ControlSize: CGFloat] = [.small: 13]
    package var textFieldSizedBorderRadii: [ControlSize: CGFloat] = [.mini: 5, .small: 6, .large: 8, .extraLarge: 10]
    /// A vertical field with several lines: the padding around its lines (textfield/vertical,
    /// ios/textfield/vertical `rounded`).
    package var textFieldMultilinePadding: CGFloat = 8
    /// The ideal width adds this each side of the shown text (textfield/formatted, macOS; iOS unmeasured).
    package var textFieldIdealInset: CGFloat = 2
    package var textFieldHorizontalPadding: CGFloat = 6
    package var textFieldVerticalPadding: CGFloat = 4
    package var textFieldCornerRadius: CGFloat = 5                // approximate: the border ramp reads 5–6 pt
    package var textFieldLinePadding: CGFloat?                        // iOS: a one-line bezelled field's own horizontal padding
    package var textFieldLineCornerRadius: CGFloat?                   // iOS: and its corner radius
    package var textFieldBorderWidth: CGFloat = 1                 // drawn outside the frame
    package var textFieldBorderAlpha = 38.0 / 255                 // textfield/basic (macOS 27.0.1): black, enabled and disabled
    package var textFieldBezelRadius: CGFloat = 5.75              // continuous, fitted with the border's to textfield/basic's corner (0.9 of 255 a pixel)
    package var textFieldBezelBorderRadius: CGFloat = 7
    package var textFieldBorderAlphaDark = 23.0 / 255             // dark/disabled-inputs: white
    package var textFieldDisabledFillAlpha: Double = 1            // macOS 27.0.1: as enabled (26: 192/255)
    package var textFieldFill = RGBA(r: 255, g: 255, b: 255, a: 249.0 / 255)        // textfield/basic
    package var textFieldFillDark = RGBA(r: 23, g: 23, b: 23, a: 249.0 / 255)       // dark/disabled-inputs
    package var textFieldPlainTextAlpha: Double? = 249.0 / 255        // macOS 27.0.1 (textfield/styles `plain`): black at 249/255; nil where the label colour stands
    package var textFieldPlainPlaceholderAlpha: Double? = 191.0 / 255 // `plainEmpty`: black at 191/255
    package var textFieldPlainDisabledTextAlpha = 112.0 / 249         // button/disabled-inputs `plainField`: black at 112/255
    package var secureBulletDiameter: CGFloat = 5.5
    package var secureBulletPitch: CGFloat = 8
    package var secureBulletInset: CGFloat = 1.5                  // first bullet's ink starts 7.5 pt in
    package var secureBulletBaselineOffset: CGFloat = 5           // centre 5 pt above the baseline
    // AppKit's keyboard focus ring, measured 2026-10-04 by drawing `NSFocusRingPlacement.only`
    // into a bitmap: a solid 3 pt band outside the shape in `keyboardFocusIndicatorColor` at
    // 50 % ((0, 103, 244) light, (26, 169, 255) dark; Docs/elements/Keyboard.md).
    // hoverEffect (iPadOS pointer effects, approximate: the simulator has no pointer; sw-hover-looks 2026-10-11)
    package var hoverEffectDuration = 0.2
    package var hoverHighlightAlpha = 0.1                         // the translucent rounded rect under a highlighted view
    package var hoverHighlightPadding: CGFloat = 4
    package var hoverHighlightCornerRadius: CGFloat = 8
    package var hoverHighlightScale: CGFloat = 1.03
    package var hoverLiftScale: CGFloat = 1.15
    package var hoverLiftShadowAlpha = 0.2
    package var hoverLiftShadowRadius: CGFloat = 12
    package var hoverLiftShadowOffset: CGFloat = 8
    package var focusRingWidth: CGFloat = 3
    package var focusRingOpacity = 0.5
    package var focusRingColor = Color(storage: .dynamic(light: RGBA(r: 0, g: 103, b: 244, a: 1), dark: RGBA(r: 26, g: 169, b: 255, a: 1)))   // NSColor.keyboardFocusIndicatorColor in Aqua and Dark Aqua (read 2026-10-11; both at 0.498, the opacity above)
    package var focusRingCornerRadius: CGFloat = 6                // unverified: the ring follows the control's own corners
    package var listFocusedSelectionFill = RGBA(r: 0, g: 100, b: 225)     // macOS 27.0.1, a focused list's or table's selected rows: selectedContentBackgroundColor
    package var listFocusedSelectionFillDark = RGBA(r: 0, g: 89, b: 209)
    package var listFocusedSeparatorAlpha = 92.0 / 255                    // white, between two selected rows of a focused list
    package var menuHighlightAlpha = 0.1                          // unverified: the keyboard-highlighted menu row
    package var menuHighlightInset: CGFloat = 5
    package var menuHighlightCornerRadius: CGFloat = 4

    // List (macOS 26.2: fixtures list/*, pixels sampled, Docs/elements/List.md)
    package var listInsetMargin: CGFloat = 16
    package var listPlainMargin: CGFloat = 8
    package var listPlainLeadingExtraRTL: CGFloat = 1                         // macOS: right to left a plain row starts 9 from the right edge (layout/rtl-list-styles)
    package var listBorderedMargin: CGFloat = 7
    package var listBorderWidth: CGFloat = 1
    package var listBorderColor = Color(storage: .system(.controlInk), opacityMultiplier: 63.0 / 255)
    package var listTopInset: CGFloat = 10
    package var listRowVerticalInset: CGFloat = 4
    package var listRowMinimumHeight: CGFloat = 24
    package var listSidebarRowHeight: CGFloat = 32
    // A sidebar list's ground and row ink follow the appearance: the light ones measured, the dark
    // ones the sidebar column's dark fill and the light ink's white mirror (dark unverified).
    package var listSidebarBackground = Color(storage: .dynamic(light: RGBA(r: 240, g: 240, b: 240), dark: RGBA(r: 40, g: 40, b: 40)))
    package var listSidebarForeground = Color(storage: .dynamic(light: RGBA(r: 0, g: 0, b: 0, a: 0.7), dark: RGBA(r: 255, g: 255, b: 255, a: 0.7)))
    package var listSectionHeaderPadding: CGFloat = 6
    package var listSectionSpacing: CGFloat = 20
    package var listSeparatorThickness: CGFloat = 1
    package var listSeparatorAlpha = 25.0 / 255
    /// The separator in dark where it is not the ink at `listSeparatorAlpha` (iOS).
    package var listSeparatorDark: RGBA?
    package var listSelectionInset: CGFloat = 10
    package var listSelectionCornerRadius: CGFloat = 8                 // continuous, fitted within 0.02 of every pixel's coverage; focused too
    package var listSelectionAlpha = 35.0 / 255
    package var listPinnedHeaderHeight: CGFloat = 27
    package var listPinnedHeaderTextTop: CGFloat = 6                    // list/prominence: the pinned title's line starts 6 down
    package var listAlternateRowFill: RGBA = RGBA(r: 244, g: 245, b: 245)   // NSColor.alternatingContentBackgroundColors[1], macOS 27.0.1
    package var listAlternateRowFillDark: RGBA = RGBA(r: 255, g: 255, b: 255, a: 12.0 / 255)   // and in dark: white at 0.047
    package var listOutlineIndent: CGFloat = 9                          // list/outline: rows move in for the chevron column
    package var listOutlineLevelIndent: CGFloat = 13                    // and 13 more per level
    package var listOutlineChevronCentre: CGFloat = 18.5                // the chevron's centre from the list's leading edge, 1 pt grey (127)
    package var listOutlineChevronSize = CGSize(width: 5, height: 5.5)
    package var listOutlineChevronHitRadius: CGFloat = 8                // a press this close to the chevron's centre toggles; the rest of the row selects (sw-list-looks-rest)
    package var listOutlineChevronAlpha = 128.0 / 255
    package var listPinnedHeaderLine: CGFloat = 1
    package var listPinnedHeaderShadowAlpha = 7.0 / 255
    package var listPinnedHeaderLineAlpha = 48.0 / 255
    package var listLabelIconWidth: CGFloat = 16                        // 13 pt font; list/basic `label`
    package var listLabelIconSpacing: CGFloat = 6
    package var listLabelIconScale: Image.Scale? = nil                  // iOS: .large (ios/label/list)
    package var listSeparatorStartsAtText = true                        // macOS 27.0.1 and iOS 27.2: at the row's first text (list/separator-leading, ios/list/separator-leading)
    package var listLabelIsTitleHeight = false                          // iOS 27.2: the icon overflows the title's line (ios/label/list)
    package var listIdealWidth: CGFloat = 200                           // unverified along one axis; offered nothing on both, a macOS list is 0 × 0 (progress/ideal-sizes)

    // Controls with labels (Picker, Slider, Stepper; macOS 26.2, Docs/elements/{Picker,Slider,Stepper}.md)
    package var controlLabelSpacing: CGFloat = 8

    // Picker: pop-up button (fixtures picker/*)
    package var popUpHeight: CGFloat = 24
    package var popUpBaseline: CGFloat = 16.75                          // the pop-up's first text baseline (a LabeledContent row puts it 2.75 above an 18.5 label line, label/corners)
    package var popUpTextInset: CGFloat = 12
    package var popUpChevronGap: CGFloat = 18                           // widest option to chevron
    package var popUpChevronWidth: CGFloat = 7
    package var popUpChevronTrailing: CGFloat = 10.5
    package var popUpChevronHalfHeight: CGFloat = 3.5                    // one chevron's rise
    package var popUpChevronOffset: CGFloat = 2.5                        // centre line to chevron base
    package var popUpChevronStroke: CGFloat = 1.5
    package var popUpCornerRadius: CGFloat = 6
    package var popUpFill = 20.0 / 255
    package var popUpDisabledFill = 10.0 / 255
    package var popUpDisabledTextAlpha = 73.0 / 255
    /// The macOS pop-up button at the other control sizes (picker/sizes, macOS 27.0.1): heights
    /// 16, 20, 28 and 36, the option text at 9, 11, 13 and 13 pt, corners 4 and 5 and then a
    /// capsule, as the bordered button's. The chevrons are read from their ink at 2×. The
    /// fields above are the regular size's on a profile without this table's entry.
    package var popUpGeometries: [ControlSize: PopUpGeometry] = [
        .mini: PopUpGeometry(height: 16, fontSize: 9, textInset: 8, chevronGap: 11.75, chevronWidth: 4.75, chevronTrailing: 7,
                             chevronRise: 2.5, upFeet: 1.125, downFeet: 1.625, stroke: 1.25, cornerRadius: 4, baseline: 11.5),
        .small: PopUpGeometry(height: 20, fontSize: 11, textInset: 10, chevronGap: 15.75, chevronWidth: 4.75, chevronTrailing: 9,
                              chevronRise: 2.5, upFeet: 1.125, downFeet: 1.625, stroke: 1.25, cornerRadius: 5, baseline: 14),
        // Regular (picker/basic, macOS 27.0.1, re-read 2026-12-27): each chevron's ink is 7.15 × 4.5
        // with 2 pt between the two, centred 13.85 before the trailing edge; the button's width
        // is unchanged (gap + width + trailing = 35.5).
        .regular: PopUpGeometry(height: 24, fontSize: 13, textInset: 12, chevronGap: 18.75, chevronWidth: 5.75, chevronTrailing: 11,
                                chevronRise: 2.75, upFeet: 1.75, downFeet: 1.75, stroke: 1.5, cornerRadius: 6, baseline: 16.75),
        .large: PopUpGeometry(height: 28, fontSize: 13, textInset: 14, chevronGap: 22.25, chevronWidth: 7.75, chevronTrailing: 11.5,
                              chevronRise: 3.5, upFeet: 2.375, downFeet: 1.875, stroke: 1.75, cornerRadius: nil, baseline: 18.75),
        .extraLarge: PopUpGeometry(height: 36, fontSize: 13, textInset: 18, chevronGap: 29.25, chevronWidth: 7.75, chevronTrailing: 14.5,
                                   chevronRise: 3.5, upFeet: 2.375, downFeet: 1.875, stroke: 1.75, cornerRadius: nil, baseline: 22.75)
    ]
    // Pop-ups in a grouped form (macOS 27.0.1, 2026-12-29): the chevrons' round button, its fills
    // the pop-up's, and the quieter ink of a tinted one and of a menu without an indicator.
    package var roundPopUpSizes: [ControlSize: CGSize] = [.mini: CGSize(width: 12, height: 16), .small: CGSize(width: 16, height: 20),
                                                          .regular: CGSize(width: 20, height: 20), .large: CGSize(width: 24, height: 24)]
    package var roundPopUpTrailing: CGFloat = 3.5
    package var roundPopUpQuietAlpha = 138.0 / 255
    package var roundPopUpQuietAlphaDark = 149.0 / 255
    // Picker: segmented control
    package var segmentPadding: CGFloat = 24                             // segment = widest option + 24 (macOS 26.2: 21)
    package var segmentImagePadding: CGFloat = 10                        // symbol-only options: widest + 10 (picker/palette, macOS 27.0.1: 26.5 pt segments)
    package var segmentedHeight: CGFloat = 24
    package var segmentedPressedFillAlpha = 43.0 / 255               // a held segment, over the track
    package var segmentedFill = 20.0 / 255
    package var segmentedSelectedFill = 50.0 / 255
    package var segmentedDisabledSelectedFill = 35.0 / 255           // macOS, disabled: the selected segment reads this over the unchanged 20/255 track (button/disabled-more)
    package var segmentedDisabledTextAlpha = 66.0 / 255              // ... and both titles are the ink at this alpha
    package var segmentedCornerRadius: CGFloat = 6
    // macOS 27 (picker/basic): the titles in the label colour, a 75/255 divider (26.2: 137,
    // 152 and 43)
    package var segmentedTextAlpha = 216.0 / 255
    package var segmentedSelectedTextAlpha = 216.0 / 255
    package var segmentedDividerAlpha = 60.0 / 255                       // macOS 27.0.1, picker/basic: 180 over the track's 235 (75/255 was read against white)
    package var segmentedDividerInset: CGFloat = 5                       // ... and 14 high in the 24 pt control (re-read 2026-12-27; was 6, approximate)
    // The macOS tab bar's dividers keep the values the segmented control had when they were
    // taken from it: no capture shows the bar (Docs/elements/TabView.md).
    package var tabDividerAlpha = 75.0 / 255
    package var tabDividerInset: CGFloat = 6
    // Picker: radio group
    package var radioSize: CGFloat = 16
    /// The control sizes but regular (picker/choice-sizes, macOS 27.0.1, 2026-12-31).
    package var choiceGeometries: [ControlSize: ChoiceGeometry] = [
        .mini: ChoiceGeometry(segmentHeight: 16, segmentCornerRadius: 4, segmentBaseline: 11.5, radioSize: 12, radioDotSize: 4, radioLabelSpacing: 1, fontSize: 9, radioRowHeight: 12),
        .small: ChoiceGeometry(segmentHeight: 20, segmentCornerRadius: 5, segmentBaseline: 14, radioSize: 14, radioDotSize: 5, radioLabelSpacing: 4, fontSize: 11, radioRowHeight: 14.124755859375),
        .large: ChoiceGeometry(segmentHeight: 28, segmentCornerRadius: 14, segmentBaseline: 19, radioSize: 18, radioDotSize: 5, radioLabelSpacing: 5),
        .extraLarge: ChoiceGeometry(segmentHeight: 36, segmentCornerRadius: 18, segmentBaseline: 23, radioSize: 18, radioDotSize: 5, radioLabelSpacing: 5),
    ]
    package var radioLabelSpacing: CGFloat = 5
    package var radioRowSpacing: CGFloat = 6
    package var radioFillOff = 25.0 / 255
    package var radioFillOn = 36.0 / 255
    package var radioDotSize: CGFloat = 5
    package var radioDotAlpha = 216.0 / 255

    // Slider (fixtures slider/*)
    package var sliderHeight: CGFloat = 16
    package var sliderTrackHeight: CGFloat = 6                       // macOS 27.0.1 (slider/basic: pixels 65 … 77 of the first row; 26.2 drew 5)
    package var sliderKnobSize = CGSize(width: 20, height: 16)           // slider/basic: 20 wide on 26.2 and 27
    package var sliderKnobInset: CGFloat = 10                            // knob centre travel, each end
    /// The other control sizes, and a mini or small slider with steps, whose knob is upright
    /// (slider/sizes, macOS 27.0.1, 2026-12-30). Regular is the metrics around this one.
    package var sliderGeometries: [ControlSize: SliderGeometry] = [
        .mini: SliderGeometry(height: 12, trackHeight: 4, knob: CGSize(width: 16, height: 12), tickTop: 12),
        .small: SliderGeometry(height: 14, trackHeight: 4, knob: CGSize(width: 18, height: 14), tickTop: 14),
        .large: SliderGeometry(height: 20, trackHeight: 6, knob: CGSize(width: 24, height: 20), tickTop: 16),
        .extraLarge: SliderGeometry(height: 20, trackHeight: 6, knob: CGSize(width: 24, height: 20), tickTop: 16),
    ]
    package var sliderSteppedGeometries: [ControlSize: SliderGeometry] = [
        .mini: SliderGeometry(height: 16, trackHeight: 4, knob: CGSize(width: 8, height: 16), tickTop: 12),
        .small: SliderGeometry(height: 18, trackHeight: 4, knob: CGSize(width: 10, height: 18), tickTop: 14),
    ]
    package var sliderFilledAlpha = 58.0 / 255
    package var sliderTrackAlpha = 25.0 / 255
    package var sliderDisabledFilledAlpha = 37.0 / 255                   // macOS 27 (26.2: 42): what the disabled fill reads, with no track under it
    package var sliderDisabledKnobKeepsShadow = true                     // macOS 27 (slider/basic): the disabled knob is drawn as the enabled one
    package var sliderValueLabelSpacing: CGFloat? = 4                    // macOS 27 (slider/basic): a minimum or maximum value label to the track; nil: controlLabelSpacing
    package var sliderKnobShadowAlpha = 25.0 / 255                       // the knob's blurred shadow (sw-slider-stepper, measured)
    package var sliderKnobShadowRadius: CGFloat = 2
    package var sliderKnobShadowOffset: CGFloat = -1                     // macOS 27: the shadow sits above the knob (26.2: a point below)
    package var sliderTickSize: CGFloat = 2
    package var sliderTickTop: CGFloat = 14
    package var sliderStepDotOffset: CGFloat = 8.75                      // iOS 26: a stepped slider's dots, their centres under the row's centre line
    package var sliderStepDotAlpha = 57.0 / 255                          // (198, 198, 200) over white
    package var sliderIdealWidth: CGFloat = 100                          // Apple's is 30 (macOS 27.0.1, measured 2026-12-28 under fixedSize()); not applied: a labelled slider's row shares its width from this value

    // Stepper (fixtures stepper/*)
    package var stepperSize = CGSize(width: 20, height: 24)                 // macOS 27 (stepper/sizes; 26.2 drew it 26 tall)
    /// The macOS stepper at each control size (stepper/sizes, macOS 27.0.1): 13 × 16, 17 × 20,
    /// 20 × 24, 23 × 28 and 30 × 36, the corners a quarter of the height, the chevrons read from
    /// their ink at 2×. The mini bezel is drawn 2 pt past its frame above and below, as AppKit
    /// draws it.
    package var stepperGeometries: [ControlSize: StepperGeometry] = [
        // The other sizes' chevrons from stepper/sizes (macOS 27.0.1, 2026-12-27): ink 7.5 × 4.5 pt (mini), 9 × 5.5 (small), 11.5 × 6.5 (large and extra large, as regular).
        .mini: StepperGeometry(size: CGSize(width: 13, height: 16), bezelOverflow: 2, dividerInset: 2, chevronLeading: 3.5, chevronTrailing: 9, chevronRise: 3, upBase: 4.75, downBase: 11.75),
        .small: StepperGeometry(size: CGSize(width: 17, height: 20), bezelOverflow: 0, dividerInset: 3, chevronLeading: 5, chevronTrailing: 12, chevronRise: 4, upBase: 7.25, downBase: 13.25),
        // Regular, from the pixel rows of stepper/basic `hidden` (2026-12-26): 45° arms meeting in a
        // mitre 3.65 down, a quarter point right of centre, feet 4.85 either side at 8.5 and 15.5.
        .regular: StepperGeometry(size: CGSize(width: 20, height: 24), bezelOverflow: 0, dividerInset: 3.1, chevronLeading: 5.3, chevronTrailing: 15, chevronRise: 4.85, upBase: 8.5, downBase: 15.5),
        .large: StepperGeometry(size: CGSize(width: 23, height: 28), bezelOverflow: 0, dividerInset: 4, chevronLeading: 7, chevronTrailing: 16.5, chevronRise: 5, upBase: 9.75, downBase: 18.75),
        .extraLarge: StepperGeometry(size: CGSize(width: 30, height: 36), bezelOverflow: 0, dividerInset: 5, chevronLeading: 10.5, chevronTrailing: 20, chevronRise: 5, upBase: 11.75, downBase: 24.75),
    ]
    package var stepperBaseline: CGFloat = 16.5                             // the control's first text baseline: a grouped form row aligns its label on it, the 24 pt control 2.5 above the label (form/grouped, macOS 27)
    /// A held stepper repeats after the delay, once per interval (NSStepper's autorepeat).
    package var stepperRepeatDelay: Double = 0.5
    package var stepperRepeatInterval: Double = 0.1
    package var stepperCornerRadius: CGFloat = 5
    package var stepperPressedFill = 43.0 / 255                      // the held half (macOS)
    package var stepperFill = 20.0 / 255
    package var stepperDisabledFill = 10.0 / 255
    package var stepperChevronAlpha = 127.0 / 255                        // (118) on the (235) bezel (stepper/basic, macOS 27.0.1)
    package var stepperDisabledChevronAlpha = 132.0 / 255
    package var stepperChevronInset: CGFloat = 4.5                       // x, each side
    package var stepperChevronRise: CGFloat = 5                          // chevron height
    package var stepperChevronStroke: CGFloat = 1.5
    package var stepperUpChevronBase: CGFloat = 9.25                     // y of the up chevron's feet
    package var stepperDownChevronBase: CGFloat = 17.25                  // y of the down chevron's feet
    package var stepperDividerAlpha = 35.0 / 255                         // (203) on the (235) bezel (macOS 27.0.1; 26.2: 43)
    package var stepperDividerInset: CGFloat = 3

    // Default stack spacing of controls (macOS 26.2: form/basic, form/sections row gaps; the 13 pt
    // text spacings 4.7421875 above / 8.15087890625 below, Docs/elements/Form.md)
    package var controlSpacingAbove: CGFloat = 4.7421875
    package var controlSpacingBelow: CGFloat = 8.15087890625
    package var checkboxSpacing: CGFloat = 6
    // macOS 27 (toggle/spacing): a checkbox keeps 6 from other controls and leaves a text its
    // own distance (8.15 under a text, 4.74 above one), as a text field does above a text;
    // 26.2 put the 6 next to text too.
    package var controlsKeepSixFromText = false
    // macOS 27 keeps the accent on a slider's fill, a checked box and a selected radio button
    // in the harness's window, which 26.2 drew as an inactive one, in greys (slider/basic,
    // picker/basic, toggle/basic; progress bars and selections stay grey on both).
    // `Runtime.windowIsActive` overrides it.
    package var inactiveControlsKeepAccent = true
    // paint/accent, dark/accent (macOS 27.0.1; the same in a key window): what a checkbox, a
    // radio button and a slider's fill paint, and a prominent button's fill, beside
    // `Color.accentColor`'s (0, 122, 255). nil: the accent colour itself (iOS).
    package var controlAccentColor: RGBA? = RGBA(r: 0, g: 120, b: 249)
    package var controlAccentColorDark: RGBA? = RGBA(r: 6, g: 126, b: 255)
    package var placeholderInkAlpha = 0.137                          // a redaction bar: the ink at this alpha (redacted/placeholder)
    package var placeholderTintedInkAlpha = 41.0 / 255               // a bar on a coloured label (white on a prominent button, iOS's accent on a bordered one): that colour at this alpha; also the white square on a redacted checked checkbox (redacted/controls)
    package var popUpPlaceholderSquare: CGFloat = 10.5                // a redacted pop-up's chevrons: a square of the ink (redacted/controls)
    package var stepperPlaceholderSquare: CGFloat = 16.5              // iOS: a redacted stepper's glyphs (ios/redacted/controls)
    package var textFieldRedactsText = false                          // iOS: a redacted field's text is a bar; macOS keeps the text
    package var controlTintShade = 0.024                             // a tint in a checkbox, radio button or slider: this far towards black (white in dark); paint/tint, dark/tint
    package var buttonTintedFillAlpha = 13.0 / 255                   // a bordered button or pop-up under a tint: the tint at this alpha under a label in the tint (paint/tint)
    package var buttonTintedFillAlphaDark = 13.0 / 255
    package var gaugeAccessoryCapacityKeepsValueGap = true            // macOS: an accessory capacity gauge with no current value label keeps the 6 pt under its bar (button/disabled-more); iOS does not
    package var toggleButtonOnFillAlpha = 46.0 / 255                  // iOS: a button-style toggle that is on, the tint at this alpha in light and dark (ios/toggle/button-style)
    package var buttonTintedFillRedAlphaDark: Double? = nil          // iOS dark: a red tint's fill is fainter than the others' (ios/dark/tint-states)
    package var buttonTintedFillYellowAlpha: Double? = nil           // iOS light: a yellow tint's fill is stronger than the others' (ios/color/tint-states)
    package var buttonTintedDisabledFillAlpha: Double? = 7.0 / 255   // macOS: a disabled bordered button under a tint keeps the tint, the fill at this alpha (paint/tint-states); nil: the plain disabled look (iOS)
    package var buttonTintedDisabledLabelAlpha = 82.0 / 255          // ... and the label in the tint at this alpha
    package var buttonProminentFill: RGBA? = RGBA(r: 0, g: 123, b: 255)
    package var textFieldSpacing: CGFloat = 6

    // Form (macOS 26.2: fixtures form/*, Docs/elements/Form.md)
    // macOS 27.0.1 (form/basic, re-read 2026-12-27): a 17 pt slider row, the track and the label
    // both at its top: "Volume" ink rows 316 … 335 of the 2x image, the row from 306.76 (26.2: 23, 1 and 7)
    package var formSliderRowHeight: CGFloat = 17
    package var formSliderLabelTop: CGFloat = 0
    package var formSliderTrackTop: CGFloat = 0
    package var formGroupedInset: CGFloat = 20
    // macOS 27 (form/grouped-controls): a grouped slider's track is 55 % of the row (165 of
    // 300); a segmented control's title baseline is 17 down its 24, which a grouped row puts on
    // the label's (the control rises 3 above a 21 pt row)
    package var formGroupedValueGap: CGFloat = 10                   // a LabeledContent row's two gaps between label and value, 20 in all
    package var formGroupedValueSpacing: CGFloat = 8                // and between them when the value goes under the label
    package var formGroupedSliderFraction: CGFloat = 0.55
    package var formGroupedPrompt: RGBA? = RGBA(r: 0, g: 0, b: 0, a: 0.75)   // an empty grouped field's prompt (light; dark unmeasured)
    package var formGroupedPromptDark: RGBA? = RGBA(r: 255, g: 255, b: 255, a: 0.8)   // dark/form-grouped: 211 over the card's 37
    package var segmentedBaseline: CGFloat = 17
    package var formGroupedRowPadding: CGFloat = 10
    package var formGroupedRowMinimumHeight: CGFloat = 0                    // a row is its content plus the padding (form/grouped: a 16 pt text makes a 36 pt row); 38.5 for a label line
    package var formGroupedCardCornerRadius: CGFloat = 10                  // approximate
    package var formGroupedCardFill = 8.0 / 255
    package var formGroupedSeparatorAlpha = 20.0 / 255
    package var formGroupedSeparatorAlphaDark = 10.0 / 255                   // white over the 37 card (dark/chrome: 47)
    package var formGroupedSeparatorHeight: CGFloat = 1                     // between rows, not overlapping
    package var formGroupedSwitchSize = CGSize(width: 36, height: 16)        // approximate (form/styles pixels)
    package var formGroupedSwitchKnobSize = CGSize(width: 22, height: 14)    // approximate
    package var formGroupedSectionSpacing: CGFloat = 10                     // form/grouped (26.6 lays the grouped form out as 26.2): cards 10 apart, a footer 10 under its card
    package var formGroupedHeaderSpacing: CGFloat = 10                      // a header's bottom to its card, a footer's top from its card
    package var formGroupedHeaderTop: CGFloat = 20                          // extra room above a header that follows another section (30 from a footer or card)
    package var formGroupedFooterTrailing = false                           // macOS 27: footers sit at the leading edge under the card in the subheadline font, secondary (26.2: right-aligned, 13 pt); headers body bold

    // Presentations (approximate: separate windows on macOS, Docs/elements/Presentation.md)
    // iOS sheets, alerts, dialogs, the tab bar, the date pills and list selection (iOS 26 on the
    // iPhone SE simulator: ios/sheet/, ios/alert/, ios/dialog/, ios/tabs/, ios/datepicker/compact,
    // ios/list/selection; Docs/elements/iOS.md). macOS keeps its own looks: these defaults are
    // the switches off and the values macOS's nodes never read.
    package var sheetsFillWindow = false                          // iOS: the sheet is the window's width, its content centred
    package var sheetTopInset: CGFloat = 0                        // iOS 27 21 (iOS 26: 31): where the large detent's card starts
    package var sheetCornerRadius: CGFloat = 10                   // iOS 39
    package var sheetMediumHeightFraction: CGFloat = 0.5          // iOS 354.5/667: the medium detent's height over the window's (the card and the gap under it)
    package var sheetMediumSideInset: CGFloat = 0                 // iOS 8: the medium card floats in from the sides
    package var sheetMediumBottomInset: CGFloat = 0               // iOS 7.5: and from the bottom
    package var sheetMediumScalesContent = false                  // iOS: the card is the window-wide sheet drawn smaller (content scaled by card width / window width, 359/375)
    package var sheetMediumBottomCornerRadius: CGFloat? = nil     // iOS 21: the floating card's bottom corners (the top ones are sheetCornerRadius scaled)
    package var sheetMediumGlassFill: RGBA? = nil                 // iOS: white at 0.5 over the blurred, dimmed window (204 -> 229.5; measured 226...232)
    package var sheetMediumGlassBlur: CGFloat = 0                 // iOS 1.5: what is behind the card shows through, softened
    package var sheetMediumHairlineStops: [(Double, Double)] = [] // iOS: the ink hairline outside the card, alpha by height (top 191 over 198, sides 125 over 193, bottom 172 over 188)
    package var sheetMediumHighlightStops: [(Double, Double)] = []// iOS: the white line inside the top (252) and bottom (246) edges
    package var sheetGrabberSize: CGSize = CGSize(width: 36, height: 5)   // iOS 57 x 4
    package var sheetGrabberTop: CGFloat = 5                      // iOS 5.5
    package var sheetGrabberAlpha = 0.25                          // iOS 0.26: (170) over the card's 229
    package var presentationGlassFill: RGBA = RGBA(r: 239, g: 239, b: 239)   // iOS: the regular material over the dimmed white
    package var alertCornerRadius: CGFloat = 10                   // iOS 34
    package var alertInsets: EdgeInsets = EdgeInsets(top: 21.5, leading: 13.5, bottom: 13, trailing: 13.5)   // iOS: the buttons' insets
    package var alertTextInset: CGFloat = 15                      // iOS: the texts sit 15 further in than the buttons
    package var alertTitleSize: CGFloat = 17
    package var alertMessageSize: CGFloat = 15
    package var alertTitleMessageGap: CGFloat = 10.5
    package var alertMessageButtonsGap: CGFloat = 27
    package var alertButtonHeight: CGFloat = 46.5
    package var alertButtonGap: CGFloat = 8.5
    package var alertButtonFillAlpha = 16.0 / 255                 // iOS: (224) over the card's 239
    package var alertFill: RGBA? = nil                            // iOS 27: the alert's own glass (237) when set, else presentationGlassFill
    package var alertStackedButtonGap: CGFloat = 8                // iOS 27: one or three or more buttons stack 8 apart; two share a row
    package var alertRowButtonInset: CGFloat = 0                  // iOS 27: the two-button row sits 4 further in than the stack
    package var alertTitleLineSpacing: CGFloat = 0                // iOS 27: a wrapped title's lines 5 further apart (one sample)
    package var alertMessageLineSpacing: CGFloat = 0              // iOS 27: a wrapped message's lines 5 further apart (ios/dialog/basic)
    package var alertTitleFontWeight = 700                        // iOS 27: semibold (600)
    package var alertButtonFontWeight = 400                       // iOS 27: medium (500), the cancel button too
    package var alertCancelFontWeight = 600
    package var alertButtonTextDrop: CGFloat = 0                  // iOS 27: a button's title sits 1 below the capsule's centre
    package var alertCancelFilled = true                          // iOS 26: the cancel button filled with the accent under white; 27: grey like the rest, bold
    package var alertPlainButtonColorIsAccent = true              // iOS 26: plain buttons in the accent; 27: primary
    package var alertDestructiveColor: RGBA = RGBA(r: 255, g: 56, b: 60)
    package var dialogsArePopovers = false                        // iOS: a confirmation dialog is a glass panel above its source
    package var dialogWidth: CGFloat = 238
    package var dialogCornerRadius: CGFloat = 32.5
    package var dialogInsets: EdgeInsets = EdgeInsets(top: 21.5, leading: 13.5, bottom: 13.5, trailing: 13.5)
    package var dialogTextInset: CGFloat = 15
    package var dialogTitleSize: CGFloat = 17
    package var dialogMessageSize: CGFloat = 17
    package var dialogTitleMessageGap: CGFloat = 4
    package var dialogMessageButtonsGap: CGFloat = 19
    package var dialogButtonHeight: CGFloat = 45.5
    package var dialogButtonGap: CGFloat = 10.5
    package var dialogArrowHeight: CGFloat = 13
    package var dialogArrowWidth: CGFloat = 24                    // approximate: the base of the arrow at the panel's edge
    package var dialogSourceGap: CGFloat = 1.25                   // from the arrow's tip to the source's edge
    package var dialogEdgeMargin: CGFloat = 0                     // iOS 27: the panel's distance from the window's sides (ios/dialog/top-trailing)
    package var dialogCentredOnSource = false                     // iOS 27: the panel is centred on its source (no arrow), clamped to the window
    package var dialogGlassFill: RGBA = RGBA(r: 245, g: 246, b: 246)    // iOS: the material over white, no dim
    package var dialogButtonFillAlpha = 16.0 / 255                // (230) over the panel's 245
    package var tabBarAtBottom = false                            // iOS: the floating capsule at the window's bottom
    package var tabBarContentBottomInset: CGFloat = 83            // iOS: the content area ends 83 above the window's bottom
    package var tabBarCapsuleSideInset: CGFloat = 52.5
    package var tabBarCapsuleBottomInset: CGFloat = 23
    package var tabBarCapsuleHeight: CGFloat = 58
    /// The capsule's tint over its blurred ground: white at 31 % (251 over white;
    /// ios/representable/hostingsafearea-tabs over yellow). The glass's refraction is not drawn.
    package var tabBarCapsuleFill: RGBA = RGBA(red: 1, green: 1, blue: 1, alpha: 0.31)
    /// The blur under the capsule (2026-10-09: the UIKit platters' glass, Docs/elements/UIKit/UIView.md).
    package var tabBarGlassSigma: CGFloat = 20
    /// iOS 27.2 (ios/tabs/basic, 2026-12-27): the glass is drawn this far past the capsule the
    /// pills are laid out in; over white it reads 253 at its middle (249 by the ends and under
    /// the top, the refraction, not drawn); its rim is one pixel, 20/255 at the top and 24 at
    /// the bottom (65 at the sides, not drawn); each of the three steps of its shadow is 1/255.
    package var tabBarGlassOutset: CGFloat = 2.5
    package var tabBarGlassShadeAlpha = 2.0 / 255
    package var tabBarRimAlpha = 22.0 / 255
    package var tabBarShadowStepAlpha = 1.0 / 255
    package var tabBarInnerPadding: CGFloat = 5.625               // the slots share the capsule's width less this at each end
    package var tabPillSize: CGSize = CGSize(width: 93.5, height: 53.5)   // the selected tab's pill, 2 below the capsule's top
    package var tabPillTop: CGFloat = 2
    /// The bottom bar's width (ios/tabs/basic, ios/tabs/badges; the rule measured with one to
    /// five tabs on iOS 27.0, four and five again on iOS 27.2): the first pill starts `tabPillEdge` inside the capsule, pills are
    /// `tabPillOverlap` closer than their width, a pill holds the longest label with
    /// `tabPillLabelPadding` at each side, the capsule stays `tabBarCapsuleMinimumSideInset`
    /// off the window's edges by overlapping the pills up to `tabPillMaximumOverlap`.
    package var tabPillEdge: CGFloat = 2
    package var tabPillOverlap: CGFloat = 7.25
    package var tabPillMaximumOverlap: CGFloat = 19.5             // iOS 27.2 (ios/tabs/four: 16.3, the pills whole; ios/tabs/five and badges: pills 80.6, 61.1 apart)
    package var tabPillLabelPadding: CGFloat = 19
    package var tabBarCapsuleMinimumSideInset: CGFloat = 23
    package var tabPillAlpha = 22.0 / 255                         // (233) over the capsule's 253
    package var tabIconSize: CGFloat = 24                         // the symbol's point size (a house is 26.5 × 23.5)
    package var tabIconCentre: CGFloat = 19.5                     // the symbol's centre from the pill's top, whatever its height (an ellipsis as a house)
    package var tabLabelSize: CGFloat = 10
    package var tabLabelBaseline: CGFloat = 44.5                  // from the pill's top (iOS 27.2: the ink ends at 632.5 in the 667 pt window)
    package var datePills = false                                 // iOS: the compact picker's values sit in tinted pills
    package var datePillPadding: CGFloat = 11.75                  // each side of the time's text, 73.5 wide with its tabular figures (13.5 while it was measured plain, 70 wide)
    package var datePillDatePadding: CGFloat = 11.75              // each side of the date's text
    // iOS 27.2 (ios/datepicker/compact): the pills are capsules (the 38.5 pt one's edge runs 476, 448,
    // 441 … at 2x from its top; iOS 26 drew 8 pt corners) and the text sits 0.75 under the centred line.
    package var datePillCornerRadius: CGFloat = 20                // at most half the pill's height
    package var datePillTextDrop: CGFloat = 0.75
    package var datePillFill = RGBA(r: 118, g: 118, b: 128, a: 0.12)      // tertiarySystemFill: (238, 238, 239) over white
    package var datePillFillDark = RGBA(r: 118, g: 118, b: 128, a: 0.24)  // (28, 28, 31) over black (ios/dark/datepicker-graphical)
    package var datePillGap: CGFloat = 4                          // iOS 27.2: 237.5 … 241.5 between the date's and the time's pill (5 on iOS 26)
    package var datePillLeadingExtra: CGFloat = 0.5               // iOS 27.2: a pill is half a point wider than its text and paddings, before the text (124 and 97.5)
    package var datePillHeight: CGFloat = 38.5                    // a date alone
    package var dateTimePillHeight: CGFloat = 40                  // rows holding a time
    package var dateTextSize: CGFloat = 17
    package var listSelectionFill: RGBA? = nil                    // iOS (209, 209, 214): an opaque fill over the row
    // iOS edit mode (ios/list/editing): the delete circle and the reorder grip.
    package var listEditLeadingInset: CGFloat = 0                 // iOS 40: the row content moves right of the delete circle
    package var listEditGripWidth: CGFloat = 0                    // iOS 40: the reorder grip's slot at the trailing edge
    // iOS 27.2 (ios/list/editing, ios/list/multiselect): the red disc 21.5 across, 21 in from
    // the card's edge (37 … 58.5), its top on the pixel under the row's centre − 10.75 (62 …
    // 83.5 in a row centred on 72.5); the minus 10.5 × 1.5 at its centre.
    package var listEditCircleSize: CGFloat = 21.5
    package var listEditCircleInset: CGFloat = 21
    package var listEditCircleFill: RGBA = RGBA(r: 255, g: 56, b: 60)
    package var listEditMinusSize: CGSize = CGSize(width: 10.5, height: 1.5)
    // The grip: three 21.5 × 1.5 lines 4.75 apart about the row's centre, 21.5 in from the
    // card's trailing edge (261 … 282.5; rows 67 … 68.5, 71.75 … 73.25, 76.5 … 78).
    package var listEditGripLineSize: CGSize = CGSize(width: 21.5, height: 1.5)
    package var listEditGripPitch: CGFloat = 4.75
    package var listEditGripTrailingInset: CGFloat = 21.5
    package var listEditGripFill: RGBA = RGBA(r: 197, g: 197, b: 199)
    package var listSelectionCircleFill: RGBA = RGBA(r: 59, g: 134, b: 247)     // ios/list/multiselect (iOS 27): the checked circle; the ring is the grip grey
    package var listSelectionCircleStroke: CGFloat = 1.5
    // iOS swipe actions (iOS 27.2, 2026-12-29; Docs/elements/List.md, Swipe actions).
    package var swipePillGap: CGFloat = 10                       // between the pills and at both ends of the strip
    package var swipePillInset: CGFloat = 4                      // above and below them, at least
    package var swipePillMaxHeight: CGFloat = 80
    package var swipePillIconMaxHeight: CGFloat = 50             // without a plain title among them
    package var swipePillIconMinWidth: CGFloat = 60              // an icon's pill lower than that
    package var swipePillCornerRadius: CGFloat = 16              // with a plain title among them (else capsules)
    package var swipePillPadding: CGFloat = 12                   // each side of the label
    package var swipePillSharedMaxWidth: CGFloat = 100           // the widest pill that sets the others' width
    package var swipePillStackedMinHeight: CGFloat = 30          // titles go under the icons from here (30 or 31)
    package var swipePillTitleSpacing: CGFloat = 4
    package var swipePillTitleHeight: CGFloat = 19
    package var swipePillFontSize: CGFloat = 13
    package var swipePillIconSize: CGFloat = 18                  // fitted: a 17 pt symbol 19.5 wide is drawn 20.5
    package var swipePillFill: RGBA = RGBA(r: 199, g: 199, b: 204)         // no tint (systemGray3)
    package var swipePillFillDark: RGBA = RGBA(r: 72, g: 72, b: 74)
    package var swipedRowFill: RGBA = RGBA(r: 229, g: 229, b: 234)         // the swiped row (systemGray5)
    package var swipedRowFillDark: RGBA = RGBA(r: 44, g: 44, b: 46)
    // macOS swipe cells and pull to refresh (approximate).
    package var swipeActionMinimumWidth: CGFloat = 74            // a cell is at least this wide
    package var swipeActionPadding: CGFloat = 16                 // each side of the label
    package var swipeFullFraction: CGFloat = 0.6                 // a swipe past this fraction of the row performs the first action
    package var swipeSettleDuration: Double = 0.25               // the row eases to rest (or shut) after a swipe (unmeasured; ease-out)
    package var swipeWheelThreshold: CGFloat = 30                // macOS: a trackpad's sideways scroll past this opens the row's strip
    package var reorderLiftShadowRadius: CGFloat = 8             // the lifted row's shadow while reordering (unmeasured)
    package var reorderLiftShadowAlpha: Double = 0.18
    package var reorderLiftScale: CGFloat = 1.02
    package var refreshRubberBandConstant: CGFloat = 0.55        // UIScrollView's rubber band: offset = (1 − 1 / (x·c/d + 1)) · d
    package var refreshThreshold: CGFloat = 60                   // the resisted pull that starts a refresh
    package var refreshHeight: CGFloat = 60                      // the band the content moves down while refreshing
    package var refreshPullResistance: CGFloat = 0.5             // the finger's distance past the top counts this much

    package var presentationPadding: CGFloat = 20                 // secondary windows and iOS; macOS 27 sheets, alerts and popovers pad nothing (`sheetsCentred`)
    package var sheetsCentred = true                              // macOS 27: sheets and alerts are windows centred in the window, popovers windows with a margin (sw-mac-presentation-looks)
    package var popoverWindowMargin: CGFloat = 13                 // macOS 27 (presentation/mac-popover): the popover window around its content (the arrow and shadow live in it)
    package var presentationCornerRadius: CGFloat = 10
    package var presentationDimAlpha = 0.0                        // macOS 27 (presentation/mac-sheet, mac-alert): the parent window is not dimmed behind a sheet or an alert; iOS dims 20 %
    package var presentationShadowAlpha = 0.12
    package var presentationBorderAlpha = 0.15
    package var sheetMargin: CGFloat = 20
    package var alertWidth: CGFloat = 260                         // macOS 27 (presentation/mac-alert): 260 wide, title 13 bold then 13 the message, 28 pt capsule buttons
    package var alertMacTopInset: CGFloat = 20.5
    package var alertMacTitleMessageGap: CGFloat = 13
    package var alertMacMessageButtonsGap: CGFloat = 17.5
    package var alertMacButtonHeight: CGFloat = 28
    package var alertMacButtonGap: CGFloat = 8
    package var alertMacSideInset: CGFloat = 16
    package var alertMacBottomInset: CGFloat = 16                 // 127 in all with the 20.5 top (the capture: labels centred at 183, the window ending at 213)
    package var alertMacDestructiveFill: RGBA = RGBA(r: 255, g: 220, b: 220)   // the destructive button's capsule (approximate: the capture shows the label's tint)
    package var alertMacButtonFill: RGBA = RGBA(r: 229, g: 229, b: 229)
    package var popoverArrowHeight: CGFloat = 10
    package var popoverArrowWidth: CGFloat = 24
    package var menuGap: CGFloat = 2
    package var menuCornerRadius: CGFloat = 6
    package var menuRowHeight: CGFloat = 22
    package var menuCheckWidth: CGFloat = 22
    package var menuTrailingPadding: CGFloat = 16
    package var menuMinimumWidth: CGFloat = 92.5
    package var menuVerticalPadding: CGFloat = 4
    package var menuSeparatorHeight: CGFloat = 11                       // 5 above and below the line
    package var menuSeparatorInset: CGFloat = 8
    package var menuSeparatorAlpha = 0.1
    package var menuSubmenuChevronGap: CGFloat = 12
    package var menuSubmenuChevronSize = CGSize(width: 4, height: 8)
    package var menuSubmenuChevronStroke: CGFloat = 1.5

    // Menu pull-down button (macOS 26.2: fixture menu/basic, Docs/elements/Menu.md). Shares the
    // pop-up's box, insets and chevron gap; one chevron centred 12 pt before the trailing edge.
    package var pullDownChevronTrailing: CGFloat = 12
    package var pullDownChevronHalfHeight: CGFloat = 1.75
    // macOS 27 (menu/basic `primary`, 94.5 wide; 26.2: 8, 0.12, 24, 11.25 and 1)
    package var menuSplitGap: CGFloat = 12.25                           // label to divider
    package var menuSplitDividerWidth: CGFloat = 1
    package var menuSplitDividerInset: CGFloat = 5
    package var menuSplitDividerAlpha = 75.0 / 255
    package var menuSplitTrailing: CGFloat = 22.75                         // divider to trailing edge
    package var menuSplitChevronTrailing: CGFloat = 11.875
    package var menuSplitChevronStroke: CGFloat = 1.5

    // ProgressView (macOS 26.2: fixtures progress/*, Docs/elements/ProgressView.md; the greys of
    // the inactive golden window)
    package var progressRowHeight: CGFloat = 20
    package var progressTrackColor: RGBA? = nil                        // nil: the ink at progressTrackAlpha
    package var progressTrackColorDark: RGBA? = nil                    // nil: progressTrackColor in the dark appearance too
    package var progressFillsWithAccent = false
    package var progressLabelSpacing: CGFloat = 0                      // the linear style's label to its bar
    package var progressCircularIsSpinner = false                      // iOS: the circular style is always the spinner
    package var progressRingRegularDiameter: CGFloat = 32
    package var progressBarHeight: CGFloat = 8
    package var progressBarIdealWidth: CGFloat = 0                    // macOS 27.0.1 (progress/ideal-sizes): a bar offered no width has none
    package var progressTrackAlpha = 15.0 / 255
    package var progressFillAlpha = 85.0 / 255
    package var progressFillDark = RGBA(r: 170, g: 170, b: 170)                          // opaque in the dark appearance (dark/controls)
    package var progressFillLight: RGBA? = RGBA(r: 170, g: 170, b: 170)                  // macOS 27: opaque in light too (progress/basic); nil: the ink at progressFillAlpha
    package var progressTrackEdgeAlpha = 18.0 / 255                    // macOS 27: a half-point line inside the track's edge, reading 32/255 over the track's 15 (progress/basic)
    package var progressTrackEdgeAlphaDark = 10.0 / 255                // dark: 29/255 over the track's 20 (dark/controls)
    package var progressRingFillLight: RGBA? = RGBA(r: 185, g: 185, b: 185)              // macOS 27: the ring's arc, opaque (progress/basic); dark not measured
    package var progressIndeterminateSegment: CGFloat = 8
    package var progressRingStroke: CGFloat = 5
    package var progressRingTrackAlpha = 13.0 / 255
    package var progressRingFillAlpha = 70.0 / 255
    package func progressRingDiameter(_ size: ControlSize) -> CGFloat {
        switch size {
        case .mini: return progressRingMiniDiameter
        case .small: return progressRingSmallDiameter
        case .regular: return progressRingRegularDiameter
        case .large, .extraLarge: return progressRingLargeDiameter ?? progressRingRegularDiameter
        }
    }
    package var spinnerSpokes = 8
    package var spinnerPeriod = 1.0                                 // one revolution a second: the dark spoke steps every eighth (approximate)
    package var progressIndeterminatePeriod = 1.5                   // the indeterminate bar's segment crosses the track in 1.5 s (approximate)
    package var spinnerInnerRadius: CGFloat = 6.5                     // approximate: the spinner animates
    package var spinnerOuterRadius: CGFloat = 14
    package var spinnerSpokeWidth: CGFloat = 3
    package var spinnerTrail: Int?                                    // iOS: the spokes over which the fade runs; nil = all of them
    package var spinnerHeadOffset = 0                                 // iOS: eighths of a turn from pointing left to the darkest spoke at rest
    package var spinnerFadeDirection = 1.0                            // 1: the fainter spokes follow clockwise; -1 (iOS): anticlockwise
    package var spinnerMaxAlpha = 53.0 / 255
    package var spinnerMinAlpha = 17.0 / 255
    // macOS 27.0.1 control sizes (progress/sizes, 2026-12-28): the ring is 16 at mini and small
    // and 32 from regular up, its stroke 5 at every size; the spinner 10, 16 and 32; the bar a
    // 6 pt pill in a 12 pt row at mini and small; a small view's label is 11 pt.
    package var progressRingMiniDiameter: CGFloat = 16
    package var progressRingSmallDiameter: CGFloat = 16
    package var progressRingLargeDiameter: CGFloat?                   // nil: the regular diameter
    /// iOS: the spokes of the small and the large spinner, which are not the regular one scaled:
    /// (the side of the square they are drawn in, from the frame's top left; the inner and the
    /// outer radius of a spoke's centre line; its width).
    package var spinnerSmallSpokes: (box: CGFloat, inner: CGFloat, outer: CGFloat, width: CGFloat)?
    package var spinnerLargeSpokes: (box: CGFloat, inner: CGFloat, outer: CGFloat, width: CGFloat)?
    package var spinnerColorLight: RGBA?                              // iOS: the spokes' colour in the light appearance, at the spinner's alphas; nil: the ink
    package var spinnerColorDark: RGBA?                               // iOS: the same in the dark appearance (ios/dark/progress); nil: the ink
    package var spinnerTintAlphaScale: Double?                        // iOS: under a tint the spokes are the tint at the spinner's alphas times this; nil: a tint changes nothing
    package var progressValueLabelStyle: Font.TextStyle?              // iOS: the linear style's current value label; nil: the environment's font
    package var spinnerMiniDiameter: CGFloat? = 10                    // nil: the ring's mini diameter
    package var progressRowHeightSmall: CGFloat? = 12                 // the bar's row at mini and small; nil: the regular row
    package var progressBarHeightSmall: CGFloat? = 6
    package var progressSmallLabelSize: CGFloat? = 11                 // a small view's label, when no font is set; nil: the environment's font
    package var progressMiniLabelSize: CGFloat? = 9                   // a mini view's label (progress/size-labels)
    package var gaugeIdealWidth: CGFloat = 100                        // unverified: a linear gauge offered no width
    package var listCollapsesUnproposed = true                        // macOS: a list offered nothing on both axes is 0 × 0 (iOS unmeasured)

    // TabView (macOS 26.2: fixtures tabview/*, Docs/elements/TabView.md)
    package var tabBarHeight: CGFloat = 24
    package var tabBarCornerRadius: CGFloat = 6
    package var tabSegmentPadding: CGFloat = 12                   // each side of a title
    package var tabDividerWidth: CGFloat = 1
    package var tabSelectedInset: CGFloat = 0.5
    package var tabBoxTop: CGFloat = 10
    package var tabBoxCornerRadius: CGFloat = 4.5
    package var tabBoxFillAlpha = 8.0 / 255
    package var tabBoxBorderAlpha = 10.0 / 255                    // approximate: the 245 edge on the 247 fill

    // Gauge (macOS 26.2: fixtures gauge/basic, gauge/accessory, Docs/elements/Gauge.md)
    package var gaugeBarHeight: CGFloat = 16
    package var gaugeBarCornerRadius: CGFloat = 1.5                  // from the corner ramp at 2×
    package var gaugeTrackAlpha = 18.0 / 255
    package var gaugeTrackAlphaDark = 26.0 / 255                     // white in the dark appearance (dark/chrome, macOS 27)
    package var gaugeBoundsSpacing: CGFloat = 8                      // bounds labels to the bar
    package var gaugeAccessoryBarHeight: CGFloat = 8
    package var gaugeAccessorySpacing: CGFloat = 6                   // label, capsule and value in the accessory capacity style
    package var gaugeAccessoryValueSize: CGFloat = 17                // semibold, the accessory linear labels
    package var gaugeAccessoryCapacityValueSize: CGFloat = 11        // the secondary value under the capsule (macOS 27.0.1, gauge/accessory: digits 8 tall on a baseline 18 under the capsule; 12 pt digits are 8.5)
    package var gaugeAccessoryCapacityValueHeight: CGFloat? = 15     // ... at the top of a 15 pt frame (the golden's 52 pt height); nil: the text's line
    package var gaugeAccessoryValueExtraGap: CGFloat = 1             // that value sits 7 under the capsule, not 6
    package var gaugePrimaryAlpha = 216.0 / 255                      // the primary label black (39 over white)
    package var gaugeKnobRadius: CGFloat = 4
    package var gaugeKnobHaloRadius: CGFloat = 8
    package var gaugeRingDiameter: CGFloat = 58
    package var gaugeRingRadius: CGFloat = 26.25                     // the stroke's centre line: the ring spans 23.5 to 29 from the centre ...
    package var gaugeRingStroke: CGFloat = 5.5                       // ... 5.5 wide (macOS 27.0.1 and iOS 27.2, read at 2x: 6 to 11.5 of the 58 pt frame on every side)
    package var gaugeRingTrackAlpha = 76.0 / 255                     // 179 over white
    package var gaugeRingTrimDegrees: Double = 14                    // each end, with bounds labels
    package var gaugeMarkerRadius: CGFloat = 2.5
    package var gaugeMarkerHaloRadius: CGFloat = 4.5                 // approximate
    package var gaugeRingValueSize: CGFloat = 24                     // medium, the centre value
    package var gaugeRingLabelSize: CGFloat = 11
    package var gaugeRingValueLift: CGFloat = 0                      // the centre value's lift above the centre: none in a capacity ring (macOS 27.0.1: its ink is centred 0.5 under the centre) ...
    package var gaugeRingOpenValueLift: CGFloat = 1                  // ... and 1 more in an open ring
    package var gaugeRingCapacityValueSize: CGFloat = 25             // a capacity ring's value (macOS 27.0.1: "40" has 25 pt medium's ink, 29.5 × 19; iOS 27.2: 24 like the open ring's)
    /// A ring's value shrinks to fit this width (macOS 27.0.1 and iOS 27.2, both ring styles:
    /// "100" has the ink of 24 pt fitted to between 40 and 41, "1000" is 13 tall, nine digits
    /// 4.5). No smallest size was reached; the factor here is below every one measured (0.25).
    package var gaugeRingValueWidth: CGFloat = 40.5
    package var gaugeRingValueMinimumScale: CGFloat = 0.1
    package var gaugeRingEndOffset: CGFloat = 18.385                 // 26 / √2: the arc ends' x and y from the centre
    package var gaugeRingLabelOffset: CGFloat = 18.385               // the end labels' centre under the ring's
    package var gaugeRingLabelHeight: CGFloat? = nil                 // the end labels' frame; nil: the text's line
    package var gaugeRingValueHeight: CGFloat? = nil                 // the centre value's frame; nil: the text's line
    package var gaugeRingLabelWeight: Font.Weight = .medium          // both systems (gauge/accessory, gauge/ring-values)
    package var gaugeTrackColor: RGBA? = nil                         // nil: the ink at gaugeTrackAlpha
    package var gaugeFillsWithAccent = false                         // else green, or the tint
    package var gaugeAccessoryCapacityBarHeight: CGFloat = 8
    package var gaugeAccessoryCapacityValueStyle: Font.TextStyle? = nil  // nil: gaugeAccessoryCapacityValueSize
    package var gaugeAccessoryValueDesign: Font.Design = .rounded        // macOS 27.0.1 as iOS 27.2 (gauge/accessory: "100" ink 29 wide and 12.5 tall; the default design's is 28 and 13)
    package var listEdgeMarginGiven: CGFloat = 0                     // iOS: how much of its side margin a list set in from the window's edge gives up
    package var linkRowChevronReserve: CGFloat = 22                  // ios/picker/link: a link row's label ends 22 before the content's trailing edge
    package var pickerLinkValueSpacing: CGFloat = 8                   // not measured: the least gap between a link picker's label and value
    package var pickerInlineCheckmarkInset: CGFloat = 2              // ios/picker/form: places the checkmark's ink to end 4.5 before the row's trailing edge, as Apple's
    package var gaugeRowSpacesAsAView = false                        // the bar's row keeps the default distances beside bounds labels

    // DatePicker (macOS 26.2: fixtures datepicker/*, Docs/elements/DatePicker.md; the compact height from 27)
    /// The date field at every control size (datepicker/sizes, datepicker/basic, macOS 27.0.1).
    package var dateFieldGeometries: [ControlSize: DateFieldGeometry] = [
        .mini: DateFieldGeometry(text: .size9, fieldHeight: 16, height: 16, trailing: 17, capsuleTrailing: 11, capsuleTop: 1, capsuleBottom: 1, textTop: 1,
                                 stepper: CGRect(x: 12, y: 1.5, width: 9, height: 13), stepperCornerRadius: 0.7, dividerTop: 6, dividerInset: 0, chevronShift: 0.1, chevronWidth: 3, chevronStroke: 1.2, upApex: 1.62, downApex: 11.12),
        .small: DateFieldGeometry(text: .size11, fieldHeight: 19, height: 18, trailing: 21, capsuleTrailing: 15, capsuleTop: 0, capsuleBottom: 1, textTop: 0,
                                  stepper: CGRect(x: 13, y: 0.5, width: 11, height: 16), stepperCornerRadius: 2.5, dividerTop: 7.5, dividerInset: 1.1, chevronShift: -0.2, chevronWidth: 3.2, chevronStroke: 1.3, upApex: 2.15, downApex: 13.37),
        .regular: DateFieldGeometry(text: .size13, fieldHeight: 21, height: 20, trailing: 23, capsuleTrailing: 17, capsuleTop: 0, capsuleBottom: 1, textTop: 0,
                                    stepper: CGRect(x: 13.5, y: -0.5, width: 13, height: 20), stepperCornerRadius: 5, dividerTop: 9.5, dividerInset: 2.1, chevronShift: -0.2, chevronWidth: 3.2, chevronStroke: 1.3, upApex: 3.15, downApex: 16.37),
        .large: DateFieldGeometry(text: .size13, fieldHeight: 21, height: 24, trailing: 26, capsuleTrailing: 20, capsuleTop: -4, capsuleBottom: 0, textTop: 5,
                                  stepper: CGRect(x: 10, y: -4, width: 23, height: 28), stepperCornerRadius: 7, dividerTop: 13.5, dividerInset: 4.1, chevronShift: 0.2, chevronWidth: 4.9, chevronStroke: 1.7, upApex: 4.32, downApex: 23.3),
        .extraLarge: DateFieldGeometry(text: .size13, fieldHeight: 21, height: 32, trailing: 33, capsuleTrailing: 27, capsuleTop: -4, capsuleBottom: 0, textTop: 13,
                                       stepper: CGRect(x: 10, y: -4, width: 30, height: 36), stepperCornerRadius: 9, dividerTop: 17.5, dividerInset: 5.1, chevronShift: 0.2, chevronWidth: 4.9, chevronStroke: 1.7, upApex: 6.32, downApex: 29.3),
    ]
    package var datePlainFieldCornerRadius: CGFloat = 6              // the plain field's fill (datepicker/sizes); its border's edge is a point out, at 7
    package var dateFieldBorderAlpha = 20.0 / 255                    // macOS 27.0.1 (datepicker/sizes, datepicker/basic): 235 over white, drawn outside like a text field's
    package var dateContentLead: CGFloat = -0.5                      // where the drawn slots start after the content's start
    package var dateFieldInset: CGFloat = 3                          // the field style's content insets
    package var dateFieldTextTop: CGFloat = 1                        // the field style's text line sits 1 pt down, not centred
    package var dateStepperDividerAlpha = 35.0 / 255
    package var dateStepperChevronAlpha = 127.0 / 255
    package var dateSelectionCornerRadius: CGFloat = 2               // unverified: the focused component's highlight
    package var calendarSize = CGSize(width: 138.5, height: 148)
    package var calendarBoxInset = CGSize(width: 0.5, height: 0)
    package var calendarBoxSize = CGSize(width: 137.5, height: 148)
    package var calendarBoxCornerRadius: CGFloat = 3                 // approximate
    package var calendarBoxBorderAlpha = 5.0 / 255                   // approximate: the border is barely there
    package var calendarBoxFillDark = 13.0 / 255                     // the dark appearance fills the box white at 13/255 under a 20/255 edge (dark/chrome)
    package var calendarBoxBorderAlphaDark = 20.0 / 255
    package var calendarCardLine: CGFloat = 0.5                      // macOS 27.0.1 (datepicker/looks): the card's hairlines
    package var calendarCardEdgeAlpha = 20.0 / 255
    package var calendarCardBottomAlpha = 61.0 / 255
    package var calendarCardShadowAlpha = 31.0 / 255
    package var calendarCardEdgeAlphaDisabled = 5.0 / 255           // a disabled calendar (datepicker/disabled-graphical, macOS 27.0.1): the card's edges fade,
    package var calendarCardBottomAlphaDisabled = 27.0 / 255
    package var calendarCardShadowAlphaDisabled = 16.0 / 255
    package var calendarTitleAlphaDisabled = 63.0 / 255             // the month and year are (192),
    package var calendarControlAlphaDisabled = 64.0 / 255           // the arrows and the dot (191); days, weekdays and the selection stay
    package var calendarRuleTop: CGFloat = 37                        // the rule under the weekdays: 37 ... 38 below the frame's top, 2.5 in from the card's edges
    package var calendarRuleInset: CGFloat = 2.5
    package var calendarNeighbourAlpha = 25.0 / 255                  // the rule under the weekdays and a neighbouring month's days outside the range (230); the neighbouring months' other days are the muted 189 on macOS 27.0.1
    package var calendarControlDrop: CGFloat = 0.5                   // the arrows and the dot sit half a point below the title's centre
    package var calendarHeaderLeading: CGFloat = 2.5                 // macOS 27.0.1: the title's ink starts 4.5 in (datepicker/looks, datepicker/graphical)
    package var calendarHeaderCenter: CGFloat = 10                   // the header line's centre below the box's top
    package var calendarWeekdayCenter: CGFloat = 29.5                // macOS 27.0.1: the weekdays' ink spans 25.5 … 33
    package var calendarFirstRowCenter: CGFloat = 47
    package var calendarCellMargin: CGFloat = 4
    package var calendarCellSize = CGSize(width: 18.5, height: 18)
    package var calendarDayTrailing: CGFloat = 2.5                   // macOS 27.0.1, 10 pt days: the ink ends 20.5 into the column and sits half a point under the cell's centre
    package var calendarDayDrop: CGFloat = 0.5
    package var calendarWeekdayTrailing: CGFloat = 2.5               // macOS 27.0.1: the weekdays end with the days (ink 20 … 21 into each 18.5 pt column; the days' 20.5)
    package var calendarWeekdaySize: CGFloat = 10                    // bold
    package var calendarDaySize: CGFloat = 10                           // macOS 27.0.1 (datepicker/graphical, 2026-12-27): "16" is 9.5 pt of ink wide, "20" 11 (11 pt set them 11 and 11.5)
    package var calendarMutedAlpha = 66.0 / 255                      // weekday names and the neighbouring months' days (189)
    package var calendarMutedAlphaDark = 146.0 / 255                 // white in the dark appearance (dark/chrome)
    package var calendarHighlightDark = RGBA(r: 70, g: 70, b: 70)    // the selected day's box in the dark appearance (opaque; dark/chrome)
    package var dateFieldFillDark = RGBA(red: 22.0 / 255, green: 22.0 / 255, blue: 22.0 / 255, alpha: 217.0 / 255)   // the dark field's capsule (dark/chrome)
    package var dateFieldBorderDark = RGBA(red: 35.0 / 255, green: 35.0 / 255, blue: 35.0 / 255, alpha: 219.0 / 255)  // its 1 pt edge outside
    package var calendarOutOfRangeAlpha = 66.0 / 255                 // days outside the picker's range (datepicker/looks: 189 on 26.6, which greys the neighbouring months lighter, 230)
    package var graphicalDateTimeSpacing: CGFloat = 18               // the calendar to the clock when both components are graphical (datepicker/looks `both`: 275.5 wide)
    // The iOS wheel (ios/datepicker/wheel, iPhone SE simulator; re-measured on iOS 27.2,
    // 2026-12-26): a 320 × 216 picker whose rows sit on a cylinder, 31.4, 58.4, 77.5 and 87 from
    // the centre. The 23 pt labels flatten faster than they narrow (0.84, 0.64, 0.40, 0.12 tall;
    // 0.915, 0.9, 0.86, 0.77 wide) and fade; the selected row lies on a 34 pt capsule band 9 in
    // from both sides. Each column's edge also moves a little on every row (`wheelColumnShifts`).
    package var wheelSize = CGSize(width: 320, height: 216)
    package var wheelRowOffsets: [CGFloat] = [0, 31.4, 58.4, 77.5, 87]
    package var wheelRowScales: [CGFloat] = [1, 0.84, 0.64, 0.40, 0.12]      // how tall a row's text is
    package var wheelRowXScales: [CGFloat] = [1, 0.915, 0.9, 0.86, 0.77]    // and how wide
    package var wheelRowAlphas: [Double] = [1, 0.357, 0.325, 0.19, 0.10]
    package var wheelFontSize: CGFloat = 23
    package var wheelDigitWidth: CGFloat = 14.25                     // a tabular figure's cell at 23 pt (the time wheel's hours and minutes)
    package var wheelBandHeight: CGFloat = 34
    package var wheelBandInset: CGFloat = 9
    package var wheelBandCornerRadius: CGFloat = 17
    package var wheelBandFill = RGBA(r: 115, g: 115, b: 128, a: 0.08)
    /// How far each column's anchor edge moves on the rows 0…4 away from the selection: month,
    /// day, year, hour, minute, period.
    package var wheelColumnShifts: [[CGFloat]] = [[0, 7.75, 9, 12.75, 18.5], [0, -3, -4, -5, -6.5], [0, 3, 1.5, 0, 0.3], [0, -2.5, -1.6, -0.25, 1], [0, 0.9, 1.5, 2, 3.5], [0, 1, 1, 1, 1]]
    package var wheelMonthLeading: CGFloat = 27                    // the month names' left edge
    package var wheelDayTrailing: CGFloat = 194                    // the day numbers' right edge
    package var wheelYearLeading: CGFloat = 229
    package var wheelHourTrailing: CGFloat = 99
    package var wheelMinuteLeading: CGFloat = 141
    package var wheelPeriodLeading: CGFloat = 200.5
    package var calendarHighlightAlpha = 35.0 / 255                  // 220
    package var calendarHighlightInset: CGFloat = 1
    package var calendarHighlightCornerRadius: CGFloat = 3           // approximate
    package var calendarArrowSize = CGSize(width: 5.5, height: 7)
    package var calendarDotDiameter: CGFloat = 7
    package var calendarControlGap: CGFloat = 8
    package var calendarControlTrailing: CGFloat = 6
    package var clockSize = CGSize(width: 119, height: 119)
    package var clockCenter = CGPoint(x: 60.25, y: 61.5)             // the dial overflows the view a little
    package var clockShiftBesideCalendar = CGSize(width: -1.25, height: -2)   // datepicker/looks `both`: the dial 155.75 ... 275.75 by 14 ... 134 of the row
    package var clockRadius: CGFloat = 60
    package var clockRingWidth: CGFloat = 6
    package var clockRingTop = RGBA(red: 209.0 / 255, green: 231.0 / 255, blue: 237.0 / 255, alpha: 1)
    package var clockRingBottom = RGBA(red: 118.0 / 255, green: 118.0 / 255, blue: 118.0 / 255, alpha: 1)
    package var clockInnerShadowWidth: CGFloat = 1.5                 // approximate
    package var clockInnerShadowAlpha = 70.0 / 255                   // 185 at the top, fading out at the bottom
    package var clockFaceColor = RGBA(red: 252.0 / 255, green: 253.0 / 255, blue: 254.0 / 255, alpha: 1)
    package var clockNumeralRadius: CGFloat = 43.25                  // macOS 27.0.1 (datepicker/looks): the numerals' ink centres 42.6 … 43.6 from the dial's
    package var clockNumeralSideExtra: CGFloat = 2.1                 // but 3 and 9 sit 45.4 out
    package var clockNumeralLift: CGFloat = 0.5                      // and all of them half a point above the hands' pivot
    package var clockNumeralWeight: Font.Weight = .light             // tabular figures, 8.0323 each at 13 pt
    package var clockNumeralAdvance: CGFloat = 8.0323
    package var clockNumeralInkShift: [String: CGFloat] = ["1": -0.38, "10": 0.58, "11": -0.37, "12": 0.45]   // the ink's centre from the cells' centre in that font
    package var clockPeriodWeight: Font.Weight = .regular
    package var clockPeriodOffset: CGFloat = 17.5
    package var clockPeriodAlpha = 85.0 / 255                        // 170
    package var clockHourHandLength: CGFloat = 32                    // macOS 27.0.1: the ink reaches 33.6 from the cap's centre (ours at 36: 37.7)
    package var clockMinuteHandLength: CGFloat = 50.5                // 51.6 of ink (ours at 52: 53.1)
    package var clockHourHandWidth: CGFloat = 3.1                    // both hands read 2.95 across where ours at 3.5 read 3.31
    package var clockMinuteHandWidth: CGFloat = 3.1
    package var clockCapRadius: CGFloat = 3.4                        // 3.0 of ink at the same threshold (ours at 3.75: 3.35)

    // TextEditor (macOS 26.2: fixtures texteditor/*, Docs/elements/TextEditor.md)
    package var textEditorInset: CGFloat = 5                          // the text view's line fragment padding
    package var textEditorTextKitLines = true                         // macOS: the text view's own default font, and each line the font's rounded ascent plus rounded descent and leading (TextKit); false (iOS) keeps the factors below
    package var textEditorRoundsLines = true                          // AppKit: whole-point ascents and descents; UIKit: the font's own
    package var textEditorStyleLines: [FontTextStyle: (baseline: CGFloat, height: CGFloat)] = [:]   // text styles whose line in the text view is not the font table's (iOS)
    package var textEditorTopInset: CGFloat = 0                       // iOS: the text view's 8 pt container inset
    package var textEditorDefaultFamily: String? = "Helvetica"               // macOS 27.0.1: with no font in the environment the NSTextView keeps AppKit's default, Helvetica 12 (read from the text view; texteditor/basic)
    package var textEditorDefaultSize: CGFloat = 12
    package var textEditorMonospacedFamily: String = "Menlo"               // ... and `monospaced()` makes that Menlo 12
    /// A face's ascent and its descent with leading as shares of the size (Core Text, macOS 27.0.1).
    package var textEditorFaceRatios: [String: (ascent: CGFloat, descent: CGFloat)] = [
        "Helvetica": (0.77, 0.23), "Menlo": (0.928, 0.236),
        "system": (0.9668, 0.2109), "system-rounded": (0.9668, 0.2109), "system-monospaced": (0.9668, 0.2109), "system-serif": (0.9521, 0.2412),
    ]
    package var textEditorLineFactor: CGFloat = 0.955                 // iOS only now (unverified)
    package var textEditorBaseSize: CGFloat = 13
    package var textEditorTopGap: CGFloat = 0                         // iOS: the text view's container inset and line box above the cap height
    package var textEditorTopGrowth: CGFloat = 0.944                  // the 22 pt title's cap top sits 8.5 down; 13 pt's at the top
    package var textEditorTextColor = RGBA(red: 0, green: 0, blue: 0, alpha: 1)   // pure black, unlike SwiftUI text
    package var textEditorIdealSize = CGSize(width: 100, height: 100)  // Apple's is 0 × 12 for a 13 pt editor (macOS 27.0.1, measured 2026-12-28 under fixedSize()); not applied: stacks share width from this value (texteditor/sizing)

    // Table (macOS 26.2: fixtures table/*, Docs/elements/Table.md)
    package var tableHeaderHeight: CGFloat = 28
    package var tableHeaderTitleInset: CGFloat = 10
    package var tableLineAlpha = 26.0 / 255                          // the header's bottom line and dividers (229)
    package var tableDividerInset: CGFloat = 6                       // the dividers run from 6 to 22
    package var tableRowsTop: CGFloat = 5                            // rows start 33 down
    package var tableRowHeight: CGFloat = 24
    package var tableSectionHeaderHeight: CGFloat = 28              // a section's header row (table/sections, macOS 27.0.1)
    package var tableSectionSpacing: CGFloat = 20                   // above it, unless it is the table's first row
    package var tableSectionHeaderBaseline: CGFloat = 18            // the title's baseline below the header row's top
    package var tableSectionHeaderInset: CGFloat = 16               // the title starts where the first column's text does
    package var tableCellInset: CGFloat = 8                          // a cell's leading inset in its column
    package var tableCellTrailingInset: CGFloat = 6                  // NSTableColumn.width = the SwiftUI width + 14
    package var tableIntercellSpacing: CGFloat = 3                   // between columns; the divider is its last point
    package var tableCellTop: CGFloat = 4
    package var tableLeadingMargin: CGFloat = 8
    package var tableTrailingMargin: CGFloat = 7                     // columns fill the width less 15
    package var tableColumnIdealWidth: CGFloat = 100                 // automatic columns: pitch 117
    package var tableColumnMinWidth: CGFloat = 10                    // unverified (NSTableColumn's default)
    package var tableBandInset: CGFloat = 10
    package var tableBandCornerRadius: CGFloat = 8                   // continuous, as a list's selection; 0 in the bordered style
    package var tableBandAlpha = 11.0 / 255                          // 244
    package var tableSelectionAlpha = 35.0 / 255                     // 220, the inactive window's selection
    package var tableChevronSize = CGSize(width: 7, height: 4)
    package var tableChevronTrailing: CGFloat = 8                    // from the header cell's end (the next column, or the last column's content end)
    package var tableChevronStroke: CGFloat = 1.5
    package var tableIdealSize = CGSize(width: 300, height: 200)     // unverified
    // sw-table (macOS 27, table/corners and table/outline, 2026-10-11)
    package var tableHiddenHeadersRowsTop: CGFloat = 5               // without headers the rows start 5 down
    package var tableBorderAlpha = 63.0 / 255                        // the bordered style's 1 pt border (192)
    package var tableBorderedColumnExtra: CGFloat = 17                // a column's pitch past its width; 2 less at the leading edge, 3 less at the trailing
    package var tableBorderedMargin: CGFloat = 1                     // its columns run from the border to the border
    package var tableBorderedHeaderTitleOffset: CGFloat = 1          // its titles a point lower
    package var tableHeaderFontSize: CGFloat = 11                    // the titles (26.2 too; drawn at 13 before sw-table)
    package var tableHeaderLineThickness: CGFloat = 1.5              // macOS 27: the header line is 1.5 pt (26.2: 1), from 27; from 28 in the bordered style
    package var tableBorderedFirstColumnIndent: CGFloat = -2         // its first column's title and cells 2 pt less in (9 and 7 from the edge)
    package var tableBorderedRowsTop: CGFloat = 1                    // its rows start 29 down, under a 1 pt line at 28
    package var tableSeparatorAlpha = 25.0 / 255                     // the bordered style's row separators (230)
    package var tableOutlineIndent: CGFloat = 9                      // an outline table's first column: title and cells 9 further in
    package var tableOutlineLevelIndent: CGFloat = 16                // each level of children (unmeasured: the harness cannot expand a row)
    package var tableOutlineChevronOffset: CGFloat = 8.5             // the disclosure chevron's outer edge from the first column's (16.5 to 21.5)
    package var tableOutlineChevronSize = CGSize(width: 5, height: 8)
    package var tableOutlineChevronAlpha = 0.5

    // Painting: a scroll view skips subtrees further than this outside its viewport.
    package var scrollCullMargin: CGFloat = 256

    // ColorPicker (macOS 26.2: fixtures colorpicker/*, Docs/elements/ColorPicker.md)
    package var colorWellSize = CGSize(width: 48, height: 24)
    /// The well's height at the other control sizes (colorpicker/sizes, macOS 27.0.1): twice as
    /// wide, its corners a point under half the height.
    package var colorWellHeights: [ControlSize: CGFloat] = [.mini: 16, .small: 20, .large: 28, .extraLarge: 36]
    package var colorWellIsRing = false                              // iOS: a disc inside a rainbow ring
    package var colorWellRingWidth: CGFloat = 3                      // ios/colorpicker/basic: radii 14 to 11
    package var colorWellRingGap: CGFloat = 2                        // then the disc, radius 9
    package var colorWellCornerRadius: CGFloat = 11
    package var colorWellAlpha = 25.0 / 255                          // the well's grey (230)
    package var colorWellActiveColor = Color(storage: .dynamic(light: RGBA(r: 71, g: 145, b: 248, a: 1), dark: RGBA(r: 26, g: 169, b: 255, a: 1)))   // the 3 pt frame while the colour panel targets the well (macOS 27, probed 2026-10-11; dark unverified)
    package var colorWellSwatchInset: CGFloat = 3                    // 42 × 18, concentric corners
    package var colorWellStrokeAlpha = 0.1                           // the 0.5 pt inner stroke
    package var colorWellTopShadeAlpha = 0.15                        // the extra shade along the swatch's top
    package var colorWellDisabledOpacity = 134.0 / 255                // colorpicker/basic `disabled`: the swatch at 134/255
    package var colorWellBaseline: CGFloat = 22.5                    // a form's row is laid out with the label 1.5 pt above the well's bottom (27 tall)
    package var colorWellFormLabelDrop: CGFloat = 1.5                // macOS 27.0.1 (colorpicker/form, 2026-12-27): and the label is drawn that much lower, its baseline on the well's bottom, the frames unchanged
    package var colorPanelSwatchSize: CGFloat = 22                   // unverified: the popover cannot be captured
    package var colorPanelSwatchSpacing: CGFloat = 6

    // NavigationSplitView (macOS 27, regenerated 2026-10-11: fixtures splitview/*, Docs/elements/NavigationSplitView.md;
    // 26.2 floated a white 140 pt panel inset 8 with 7.5 pt corners)
    package var sidebarDefaultWidth: CGFloat = 144                // the sidebar column, from the window's edge
    package var splitContentDefaultWidth: CGFloat = 200
    package var sidebarInset: CGFloat = 0
    package var sidebarCornerRadius: CGFloat = 0
    package var sidebarPanelColor = RGBA(red: 251.0 / 255, green: 251.0 / 255, blue: 251.0 / 255, alpha: 1)   // the sidebar's fill (dark unverified)
    package var sidebarDividerColor = RGBA(red: 201.0 / 255, green: 201.0 / 255, blue: 201.0 / 255, alpha: 1)  // the half-point line after the sidebar
    package var sidebarPanelColorDark = RGBA(r: 40, g: 40, b: 40)       // the sidebar's fill in the dark appearance (unverified)
    package var sidebarDividerColorDark = RGBA(r: 0, g: 0, b: 0)        // its line in the dark appearance (unverified)
    package var sidebarDividerThickness: CGFloat = 0.5
    package var splitDividerAlpha = 25.0 / 255                    // the 1 pt divider after the content column; black, unverified hue

    // ContentUnavailableView (macOS 26.2: fixture unavailable/basic, Docs/elements/ContentUnavailableView.md)
    package var unavailableSpacing: CGFloat = 12
    package var unavailableTopPadding: CGFloat = 20
    /// macOS 27 / iOS (unavailable/corners, probed 2026-10-11): the symbol's size (36 pt: the
    /// tray is 50 × 37.5 against Apple's 50.5 × 36.5) and its gap to the title; the description
    /// 6 below the label and 12 above what follows; the actions 6 below; the bottom padding of
    /// the view's own height, 20 when there are actions (label 129.5, + description 169.5,
    /// + actions 153.5, all three 193.5).
    package var unavailableIconSize: CGFloat = 36
    package var unavailableIconGap: CGFloat = 24
    package var unavailableDescriptionGap: CGFloat = 6
    package var unavailableDescriptionBottom: CGFloat = 12
    package var unavailableActionsGap: CGFloat = 6
    package var unavailableBottomPadding: CGFloat = 26
    package var unavailableActionsBottomPadding: CGFloat = 20
    /// iOS 27 (ios/unavailable/sizes, probed 2026-12-23): the title in the primary colour and the
    /// symbol in the secondary one (macOS: secondary and tertiary), the actions at the small
    /// control size (a plain button's title in the subheadline style, 36.5 × 21 for "Retry").
    package var unavailableTitleIsPrimary = false
    package var unavailableIconIsSecondary = false
    package var unavailableActionsAreSmall = false

    // Lazy grids (macOS 26.2: fixture lazy/grids, Docs/elements/Lazy.md)
    package var gridItemSpacing: CGFloat = 8

    // DisclosureGroup (macOS 26.2: fixture disclosure/basic, Docs/elements/DisclosureGroup.md)
    package var disclosureRowPadding: CGFloat = 4
    package var disclosureChevronWidth: CGFloat = 6.5              // the chevron's slot before the 5 pt gap
    package var disclosureChevronHeight: CGFloat = 8
    package var disclosureAnimation: Animation = .default                // the row's press expands or collapses with it (unverified timing)
    package var disclosureChevronSpacing: CGFloat = 5
    package var disclosureChevronSpan: CGFloat = 5.5               // approximate: the chevron's width across its arms
    package var disclosureChevronRise: CGFloat = 3
    package var disclosureChevronStroke: CGFloat = 1.5
    package var disclosureChevronAlpha = 64.0 / 255                // 191 over white
    /// iOS: the chevron stands at the row's trailing edge in the label colour, and the label
    /// takes the accent (ios/disclosure/basic).
    package var disclosureChevronTrailing = false

    // Link (macOS 26.2: fixture link/basic, Docs/elements/Link.md)
    package var linkDisabledOpacity = 0.5                            // a disabled link: the plain button style's 50 % (`buttonPlainDisabledAlpha`)

    // GroupBox (macOS 26.2: fixture groupbox/basic, Docs/elements/GroupBox.md)
    package var groupBoxPadding: CGFloat = 5
    package var groupBoxCornerRadius: CGFloat = 12
    package var groupBoxFillAlpha = 8.0 / 255
    package var groupBoxLabelInset: CGFloat = 10
    package var groupBoxLabelSpacing: CGFloat = 3

    // Label (macOS 26.2: fixture label/basic, Docs/elements/Label.md)
    package var labelIconSpacing: CGFloat = 8

    // Text fields' caret and selection (Docs/elements/TextField.md), painted by the scene so the
    // native and browser renders match; unverified (the goldens never focus a field).
    package var textCaretWidth: CGFloat = 1
    /// The caret's own colour, without a tint and in light (nil: the text's or the accent), its height and whether its ends are round.
    package var textCaretColor: RGBA? = nil
    package var textCaretHeight: CGFloat? = nil               // nil: the line's
    package var textCaretIsRounded = false
    package var textCaretUsesAccent = false                   // macOS: the text colour; iOS: the accent
    package var textSelectionColor = RGBA(r: 179, g: 215, b: 255, a: 1)   // NSColor.selectedTextBackgroundColor (approximate)

    // Menu rows (Docs/elements/Menu.md): the check mark in the check column, section headers.
    // Approximate: macOS opens menus in windows the goldens cannot capture.
    package var menuCheckSize = CGSize(width: 9, height: 8)
    package var menuCheckStroke: CGFloat = 1.8
    package var menuCheckInset: CGFloat = 7
    package var menuSectionHeaderSize: CGFloat = 11
    package var menuSectionHeaderHeight: CGFloat = 20
    package var menuIconSize: CGFloat = 13
    package var menuIconGap: CGFloat = 6
    package var menuOpenFillAlpha = 0.08

    // The iOS tab bar's badges (ios/tabs/badges, 2026-10-04): a 20 pt red capsule whose left
    // edge sits 7.5 right of the symbol's centre and whose top 4.5 above the symbol, at least
    // 19.5 wide, its 13 pt text centred.
    package var tabBadgeFontSize: CGFloat = 12                   // medium: caps 8.5 tall (ios/tabs/badges)
    package var tabBadgeHeight: CGFloat = 21.5                    // iOS 27.2 (ios/tabs/badges-all); 20 on iOS 26.0
    package var tabBadgeMinimumWidth: CGFloat = 21.5
    package var tabBadgePadding: CGFloat = 4                    // "New" is 26 wide in a 34 capsule
    package var tabBadgeOverlap: CGFloat = 5.5                    // the capsule starts 5.5 before the symbol's frame ends (1.5 to 3 before its ink)
    package var tabBadgeTop: CGFloat = 2                          // and 2 below the pill's top, whatever the symbol
    package var tabBadgePillOverhang: CGFloat = 4.25              // it ends at most 4.25 after its pill ("New" on the envelope of five)
    package var tabBadgeBarInset: CGFloat = 1                     // and a point before the bar's end ("New" on the last of five)
    package var tabBadgeFill = RGBA(r: 255, g: 56, b: 60)       // systemRed (ios/tabs/badges-all)

    // The page tab view style's indicator (ios/tabs/page, 2026-10-04): 7 pt dots 18 apart on a
    // row 21.5 above the bottom, the current one white, the others white at 45 % (invisible
    // over a white ground: the window behind them is clear).
    package var pageIndicatorDotDiameter: CGFloat = 7
    package var pageIndicatorDotPitch: CGFloat = 18
    package var pageIndicatorBottomInset: CGFloat = 21.5
    package var pageIndicatorColor = RGBA(red: 1, green: 1, blue: 1, alpha: 1)
    package var pageIndicatorCurrentAlpha = 1.0
    package var pageIndicatorAlpha = 0.45
    package var pageSwipeThreshold: CGFloat = 40

    // Scrolling (Docs/elements/ScrollView.md). Overlay scrollers only show while scrolling, so the
    // goldens cannot show them; the knob was measured from `NSScroller.drawKnob` (2026-09-19).
    package var scrollerThickness: CGFloat = 7            // the knob's core across the track
    package var scrollerInset: CGFloat = 2                // the core's gap to the trailing edge
    package var scrollerEndInset: CGFloat = 4             // the core's gap to the ends of the track
    package var scrollerHaloWidth: CGFloat = 1            // the light rim around the core
    package var scrollerHalo = RGBA(red: 1, green: 1, blue: 1, alpha: 0.15)
    package var scrollerMinimumKnobLength: CGFloat = 20   // unverified
    package var scrollerKnob = RGBA(red: 0, green: 0, blue: 0, alpha: 0.5)
    package var scrollerHoldSeconds = 0.6                 // unverified
    package var scrollerFadeSeconds = 0.25                // unverified
    /// A scroll target behaviour carries the content to its target this long (ease out).
    package var scrollTargetSettleSeconds = 0.35          // unverified
    /// Wheel deltas this far apart belong to separate scrolls (the phase ends, a behaviour settles).
    package var scrollWheelIdleSeconds = 0.15             // unverified
    /// Touch momentum: velocity multiplier per millisecond (UIScrollView's `normal` rate).
    package var scrollDecelerationRate = 0.998
    /// Momentum stops below this speed (points per second).
    package var scrollVelocityFloor: CGFloat = 5
    /// Distance a touch travels before it becomes a pan rather than a press.
    package var panSlop: CGFloat = 10                     // unverified
    /// A finger resting this long before lifting leaves no momentum (seconds).
    package var panRestInterval = 0.1                     // unverified
    /// A finger resting this long on a drag-tracking control (a slider) before moving keeps
    /// the touch from the scroll view around it (UIScrollView's content-touch delay, seconds).
    package var touchHoldInterval = 0.15

    // Geometry and colours only the iOS code paths read (PlatformMetricsIOS.swift sets them from
    // the ios/ goldens); macOS keeps its look through the values above.
    /// iOS 27.2: a borderless button spaces as its label does below too (ios/layout/controls:
    /// 14.81 to the bordered button under it, a text's distance; 8 on iOS 26.0).
    package var buttonLabelSpacesBelow = false
    package var switchFrameSize = CGSize(width: 54, height: 24)     // the switch's layout frame; the painted capsule is switchSize
    package var switchOnColor = RGBA(r: 52, g: 199, b: 89)          // iOS systemGreen
    package var switchOnColorDark = RGBA(r: 48, g: 209, b: 88)      // ios/dark/controls
    package var switchOffColor = RGBA(r: 118, g: 118, b: 124, a: 41.0 / 255)        // ios/toggle/basic
    package var switchOffColorDark = RGBA(r: 118, g: 118, b: 128, a: 82.0 / 255)    // ios/dark/controls: (38, 38, 41) on black
    package var switchKnobShadowAlpha = 0.0                          // iOS 26: none (ios/toggle/basic, ios/dark/controls); was 0.15, a dark line under the knob
    package var sliderFillsWithAccent = false
    package var sliderDisabledAccentAlpha = 0.5
    package var stepperPillInset = CGSize(width: 0, height: 0)
    package var stepperDividerVerticalInset: CGFloat = 4.5
    package var stepperGlyphSize: CGFloat = 13
    package var stepperGlyphStroke: CGFloat = 2
    package var stepperPlusDrop: CGFloat = 0                           // how far the plus sits below the control's centre
    package var stepperGlyphAlpha = 218.0 / 255
    package var stepperDisabledDims = true                         // iOS: false, the simulator draws a disabled stepper like an enabled one
    package var stepperFillDark: RGBA?                               // iOS dark (ios/dark/controls): (230, 230, 242) at 20/255, the glyphs opaque white
    package var textFieldDisabledDimsText = true                     // iOS: a disabled field keeps its text's colour (ios/dark/controls)
    package var stepperMinusCenterX: CGFloat = 23.5
    package var stepperPlusCenterX: CGFloat = 70
    package var textFieldTextOffset: CGFloat = 0
    package var textFieldPlainExtraHeight: CGFloat = 0
    package var textFieldPlainEmptyExtraHeight: CGFloat = 0
    /// iOS: controls keep the plain 8 pt spacing to their neighbours and let a text's own
    /// distances win (ios/layout/controls: 14.54 under a body text, 8.04 above one).
    package var controlsUsePlainSpacing = false
    package var textFieldPlainTextOffset: CGFloat = 0
    package var textFieldPlainDrawOffset: CGFloat = 0
    /// A bordered vertical (`axis: .vertical`) field's text: its offset from the centred position
    /// when it differs from a one-line field's, and how far sideways it is drawn from where it
    /// wraps (iOS 26, `ios/textfield/vertical`: 1 up, 1.5 out).
    package var textFieldVerticalTextOffset: CGFloat? = nil
    package var textFieldVerticalTextShift: CGFloat = 0
    /// iOS: a bordered vertical field's border, a point wide across the frame's edge at this alpha.
    package var textFieldVerticalBorderAlpha: Double? = nil
    /// iOS: a vertical field's placeholder in the light appearance, placeholderText over white (197, 197, 199).
    package var textFieldVerticalPlaceholder: RGBA? = nil
    package var textFieldBorderInside = false
    package var textFieldPlaceholder: RGBA? = nil
    package var textFieldPlaceholderDark: RGBA? = nil
    package var segmentedSelectedInset = CGSize(width: 0, height: 0)
    package var segmentedSelectedIsWhite = false
    package var segmentedTint: RGBA?                                 // iOS: the capsule's colour, at `segmentedFill` (dark: `segmentedTintAlphaDark`)
    package var segmentedTintAlphaDark = 0.0
    package var segmentedBottomOverflow: CGFloat = 0                 // iOS: the capsule is drawn this far past its frame's bottom
    package var segmentedFontSize: CGFloat = 13
    package var segmentedFontWeight = 400
    package var segmentedSelectedFontWeight = 400
    package var segmentedTextTop: CGFloat = 0                        // 0: centred in the segment
    package var popUpRowChevronRoom: CGFloat = 13                    // iOS: what a list row's menu value adds for its chevrons (ios/form/basic)
    package var popUpRowChevronTrailing: CGFloat = 0                 // iOS 27.2: 2.75 between the chevrons and the row's trailing edge
    package var popUpRowChevronDrop: CGFloat = 0                     // iOS 27.2: −0.25, the chevrons a quarter point above the row's centre
    package var popUpTextDrop: CGFloat = 0                           // iOS: the menu button's value under its centred position
    package var popUpChevronRise: CGFloat = 0                        // 0: the macOS chevron pair
    package var destructiveColor = RGBA(r: 255, g: 57, b: 59)
    // iOS lists, forms and navigation bars (ios/list/*, ios/form/basic, ios/nav/*; Docs/elements/iOS.md).
    package var segmentedSelectedDark = RGBA(r: 235, g: 235, b: 245, a: 0.3)   // ios/dark/controls, ios/dark/accent: the selected segment over the fill reads (193, 193, 204) at 119/255, which is this over the fill's (117, 117, 130) at 61/255
    /// macOS 27 centres every layer of a navigation stack in the stack's frame (the top screen's
    /// size); 26.6 centred them in a box as large as the largest layer, anchored at the frame's
    /// top-left (nav/path-change).
    package var navigationLayersCentreInFrame = true
    package var listGroupedMargin: CGFloat = 16                        // the card's inset from the list's edges
    package var listGroupedContentInset: CGFloat = 20                  // a row's content inside the card (iOS 27.2; 16 through 27.0)
    package var listGroupedCornerRadius: CGFloat = 26
    package var listGroupedRowHeight: CGFloat = 56                     // minimum; else content + 2 × padding
    package var listGroupedRowPadding: CGFloat = 15
    package var listGroupedTopInset: CGFloat = 35                      // above a first card without a header
    package var listGroupedHeaderTop: CGFloat = 27.5                   // card bottom to the next header's text
    package var listGroupedFirstHeaderTop: CGFloat = 10
    package var listGroupedFooterTop: CGFloat = 8                      // card bottom to the footer text (ios/list/footer)
    package var listGroupedFooterToHeader: CGFloat = 16                // a footer's slot to the next header's text (ios/list/footer-header)
    package var menuIsPlainLabel = false                               // iOS: a menu button is its label in the accent colour (ios/menu/basic)
    package var menuDisabledLabelAlpha = 0.0                           // iOS: black at 67/255 when disabled
    package var listGroupedFooterBottom: CGFloat = 23.5                // the footer slot to the next card
    package var listFooterSlotHeight: CGFloat = 21                     // UIKit's footer label for an 18.5 pt footnote line
    package var listGroupedHeaderBottom: CGFloat = 10
    package var listGroupedSectionSpacing: CGFloat = 17.5              // ios/list/spacing: the default `listSectionSpacing`; a header block is 10 + text + 10 below it
    package var listGroupedHeaderPadding: CGFloat = 10
    package var listGroupedCompactSectionSpacing: CGFloat = 12         // ios/list/compact (iOS 27): `.compact` cards 12 apart
    package var listGroupedCompactHeaderTop: CGFloat = 16              // and a header's text 16 below the previous card (27.5 by default)
    package var listPlainHeaderTop: CGFloat = 32
    package var listPlainContentInset: CGFloat = 16
    package var listPlainSeparatorTrailing: CGFloat = 16                // iOS 27.2: plain separators stop 16 short of the edge (ios/list/plain, separator-leading-plain: 16 … 304 of 320)
    package var listLinkChevronSize = CGSize(width: 7, height: 12)
    package var listLinkChevronTrailing: CGFloat = 2
    package var listLinkChevronAlpha = 0.3
    package var listLinkChevronColor = RGBA(r: 60, g: 60, b: 67)       // tertiaryLabel: (197, 197, 199) over white at 0.3 (ios/nav/basic, ios/controls/settings)
    package var listLinkChevronColorDark = RGBA(r: 235, g: 235, b: 245) // the dark tertiaryLabel (UIKit's documented value; no dark golden shows a chevron)
    package var disabledLinkRowOpacity = 0.5                       // a link row with no stack above it: label and chevron (iOS 26/27, macOS 27)
    package var navigationBarLargeHeight: CGFloat = 117
    package var navigationBarInlineHeight: CGFloat = 64
    package var navigationLargeTitleTop: CGFloat = 65.5
    package var navigationTitleInset: CGFloat = 20
    package var navigationLargeTitleCollapse: CGFloat = 53             // the large title's own height: scrolled past it, the bar is the inline one (ios/nav/scroll)
    package var navigationLargeTitleGlassBlur: CGFloat = 0             // iOS: the sigma the bar's glass blurs the scrolling large title with
    // iOS 27.2 (ios/nav/scroll, ios/nav/ignores `row8`): the collapsed bar is a material over the
    // content, not 26's tint: what is behind it blurred under the window colour at this alpha
    // (black text reads 229 to 243 through it, a (242, 242, 247) ground 251), with a hairline
    // along its bottom edge. 0 keeps iOS 26's tint.
    package var navigationBarMaterialAlpha: Double = 0
    package var navigationBarMaterialBlur: CGFloat = 3
    package var navigationBarHairline: RGBA? = nil
    // The dark appearance (ios/dark/nav-scroll): the material's own fill (black content reads 8
    // through it; a (28, 28, 30) list card 18 to 19, from a capture outside the golden set) and
    // its hairline (33 over the black's 8).
    package var navigationBarMaterialDark: RGBA? = nil
    package var navigationBarMaterialBlurDark: CGFloat = 3              // fitted: white row text reads 26 at most through the dark bar
    package var navigationBarHairlineDark: RGBA? = nil
    package var navigationGlassHeight: CGFloat = 80                    // iOS 26: the bar's tint over scrolled content eases out this far down (ios/nav/scroll)
    // `navigationSubtitle` in the iOS bar (ios/nav/subtitle, ios/nav/subtitle-inline, ios/nav/subtitle-scroll; iOS 27 simulator).
    package var navigationSubtitleLargeExtra: CGFloat = 22.5           // the large bar grows by this (139 against 116.5) and so does the collapse distance
    package var navigationSubtitleLargeTitleShift: CGFloat = 4.5       // the large title sits this much lower over a subtitle
    package var navigationSubtitleLargeBaseline: CGFloat = 18          // the subtitle's baseline below the large title's
    package var navigationSubtitleInlineTitleBaseline: CGFloat = 28.25 // the inline title's baseline from the bar's top (15 pt semibold)
    package var navigationSubtitleInlineBaseline: CGFloat = 48.25      // the inline subtitle's baseline from the bar's top (12 pt)
    // The back button of a pushed screen (ios/nav/push, ios/nav/push-inline): a glass circle at the
    // bar's leading edge with a chevron; the slide of a push or pop is not measurable from goldens.
    // Toolbar items in an iOS navigation bar (ios/sheet/nav, iOS 27 on the iPhone SE, 2026-10-12):
    // 36 pt glass pills 14 down from the bar's top and 20 in from the window's sides, the label in
    // the body size (semibold for a confirmation action), 12 pt of pill either side of it.
    package var navigationBarItemTop: CGFloat = 14
    package var navigationBarItemHeight: CGFloat = 36
    package var navigationBarItemInset: CGFloat = 20
    package var navigationBarItemPadding: CGFloat = 12
    package var navigationBarItemSpacing: CGFloat = 8                  // between two items' frames (unmeasured)
    // iOS 27.2 (ios/nav/toolbar-items, -principal, -large): the glass under a bar button, the
    // buttons of a group, the bottom bar's row, an inline title that cannot be centred.
    package var navigationBarGlassOutset = CGSize(width: 4.5, height: 4)   // past the 36 pt frame: 44 high, 15.5 from the window's side
    package var navigationBarItemWeight: Font.Weight = .medium             // stems 1.81 pt at 17 pt (regular 1.45, semibold 2.07)
    package var navigationBarGroupSpacing: CGFloat = 16                    // between a group's buttons, which share one capsule
    package var navigationBarGroupItemPadding: CGFloat = 7.25              // a symbol's width at the large scale and this either side (a plus, 22.5: 37; a gear, 28.5: 43)
    package var navigationBarGlassRimAlpha = 18.0 / 255                    // the rim along the flat sides (237 on white)
    package var navigationBarGlassRimEndAlpha = 65.0 / 255                 // ... and where the edge is vertical (190 on white)
    package var navigationBarGlassShadowAlpha = 0.03
    package var navigationBarTitleGap: CGFloat = 11.5                      // an inline title that does not fit centred starts this far after the leading glass (80 after 68.5)
    package var bottomBarItemInset: CGFloat = 32                           // the bottom bar's frames from the window's sides (glass at 27.5)
    package var navigationBarGroupTitlePadding: CGFloat = 7                // a title sharing a capsule: 7 either side, the cell at least 36 wide
    package var bottomBarGroupGlassOutset: CGFloat = 6.5                   // a bottom bar's shared capsule reaches 6.5 past its buttons' sides
    package var bottomBarGlassOutset: CGFloat = 6                          // the bottom bar's glass is 48 high
    // A navigation stack inside a sheet (ios/sheet/nav): its bar, title and items sit 5.5 lower
    // than at the window's top (the row under an inline untitled bar at 104.5 from the card's
    // top, under the large title at 122; 99 and 116.5 at the window's top).
    package var sheetNavigationBarTopInset: CGFloat = 0
    package var navigationBarWindowGap: CGFloat = 10                      // in the bar's heights: the gap over it at a window's edge with no safe area; none under a status bar (iOS 27.2)
    package var navigationBackButtonInset: CGFloat = 10
    package var navigationBackButtonDiameter: CGFloat = 44
    package var navigationBackFill = RGBA(r: 246, g: 246, b: 246, a: 0.66)    // white → 249.5, the grey ground → 243
    package var navigationBackFillDark = RGBA(r: 70, g: 70, b: 70, a: 0.66)   // unmeasured
    package var navigationBackPressedAlpha = 0.1
    package var navigationBackChevronSize = CGSize(width: 8, height: 16)      // tip to tip; 11 × 19 with the stroke
    package var navigationBackChevronOffset = CGPoint(x: -1, y: 0)            // its centre from the circle's (iOS 27.2: ink 31 to 42, 22.5 to 41.5)
    package var navigationBackChevronOffsetRTL: CGFloat = 0.5                 // right to left: ink 277.5 to 288.5 in a circle centred at 282.5
    package var navigationBackButtonLeading: CGFloat = 15.5                   // the glass starts where a bar item's does
    package var navigationBackChevronInk = RGBA(r: 15, g: 15, b: 15, a: 1)    // light: the label colour on the glass
    package var navigationBackChevronStroke: CGFloat = 3
    package var navigationPushDuration = 0.35
    package var navigationPushParallax: CGFloat = 0.3                         // the lower screen's travel, as a fraction of the width
    package var navigationPushDim = 0.1                                       // black over the lower screen at the end of a push
    // Search (ios/search, iPhone SE simulator, iOS 26, 2026-10-04): a navigation stack's
    // `searchable` field is a 46 pt capsule at the bottom of the screen; presented, it moves
    // down next to a 48 pt cancel circle, the bar hides and the content starts 10 down (54 with
    // the scope bar's band); suggestions replace the content as a plain list in the accent
    // colour. macOS keeps the field in the window toolbar (these metrics are iOS's).
    package var searchBandHeight: CGFloat = 86                                // the band the field takes at rest (iOS 27.2; 76 before)
    package var searchPresentedBandHeight: CGFloat = 86                       // while presented (the capture has no keyboard)
    package var searchPresentedTopInset: CGFloat = 10                         // the content's top while the bar hides
    package var searchFieldHeight: CGFloat = 48                                // iOS 27.2; 46 before, about the same centre
    package var searchFieldInset: CGFloat = 28                                // from the window's sides at rest
    package var searchPresentedFieldInset: CGFloat = 28                        // iOS 27.2 keeps the resting inset; 12 before
    package var searchFieldTop: CGFloat = 10                                  // below the band's top at rest
    package var searchPresentedFieldTop: CGFloat = 10
    package var searchFieldFill = RGBA(r: 253, g: 253, b: 254, a: 0.5)        // iOS 27.2: (247, 247, 252) over the grey ground, 253 over white
    package var searchFieldEdgeAlpha = 0.0                                    // a 0.5 pt dark edge: its ink at the capsule's ends…
    package var searchFieldEdgeEndAlpha = 0.0                                 // …and at its top and bottom (iOS 27.2's glass)
    package var searchFieldRimAlpha = 0.0                                     // a 1 pt white rim inside the top and bottom edges
    package var searchMagnifierWeight: Font.Weight = .regular
    package var searchGlyphsArePrimary = false                                // the magnifier in the label colour, the clear button black
    package var searchPlaceholder: RGBA? = nil                                // nil: a text field's placeholder colour
    package var searchFieldShadowAlpha = 0.02
    package var searchFieldShadowRadius: CGFloat = 4
    package var searchFieldShadowOffset: CGFloat = 4
    package var searchMagnifierInset: CGFloat = 13                            // the magnifier's left edge from the capsule's
    package var searchMagnifierSize: CGFloat = 15.5                           // its symbol's point size (a 16 × 16.5 glyph)
    package var searchTextInset: CGFloat = 40.5                               // the text's left edge from the capsule's
    package var searchTextLineHeight: CGFloat = 24.5                          // the body line, centred in the capsule
    package var searchCancelDiameter: CGFloat = 48
    package var searchCancelTop: CGFloat = 10                                 // below the band's top (iOS 27.2: level with the field; 0 before)
    package var searchCancelGap: CGFloat = 12                                 // between the capsule and the cancel circle
    package var searchCancelGlyphSize: CGFloat = 17
    package var searchClearDiameter: CGFloat = 17
    /// A search too long for the resting field fades out over the first of these, ending the second before its room does, beside the clear circle (ios/search/long).
    package var searchTextFadeWidth: CGFloat = 50
    package var searchTextFadeTrailing: CGFloat = 0.5
    package var searchClearShowsAtRest = true                                 // iOS 27.2: a resting field with text has its clear circle (ios/search/long `settled`)
    /// The text an edited field keeps in sight after its caret (iOS 27.2: 9, one measured place).
    package var textFieldScrollMargin: CGFloat = 0
    /// macOS: a caret leaving the visible part is brought to the field's middle (AppKit's field editor, 27.0.1).
    package var textFieldScrollCentersCaret = true
    package var searchTextWeight: Font.Weight = .regular
    /// How much higher than a plain text field's a search field's text and its prompt stand.
    package var searchTextRise: CGFloat = 0
    package var searchPromptRise: CGFloat = 0
    package var searchClearGap: CGFloat = 0                                   // between the text's end and the clear circle
    package var searchClearTrailing: CGFloat = 15                             // the clear circle's right edge from the capsule's
    package var searchClearGlyphSize: CGFloat = 9
    package var searchTokenHeight: CGFloat = 28.5
    package var searchTokenPadding: CGFloat = 4.5
    package var searchTokenGap: CGFloat = 3
    package var searchTokenLeading: CGFloat = 1.5                             // the first token after the text's start (iOS 27.2; 0 before)
    package var searchTokenTextGap: CGFloat = 4                               // from the last token to the text
    package var searchTokenCornerRadius: CGFloat = 6
    package var searchEmptyCaretGap: CGFloat? = nil                         // from the caret's middle to the text's start in a field holding only tokens (nil: at the start)
    package var searchMagnifierLead: CGFloat = 0                            // the magnifier drawn this much nearer the leading edge than its inset
    package var searchRunTokenTextGap: CGFloat = 2.5                         // right to left: from the last token to the text
    package var searchRunCaretGap: CGFloat = 2.5                            // right to left: from the caret's middle to the run's left end
    package var searchRunRestInset: CGFloat = 39.5                           // right to left at rest: the first token's left edge from the capsule's
    package var searchRunTextLeading: CGFloat = 2                            // …and text without tokens starts this much before that
    package var searchTokenFill = RGBA(r: 142, g: 142, b: 147)
    package var searchScopeBandHeight: CGFloat = 36                            // iOS 27.2 (the list starts 36 lower with scopes); 44 before
    package var searchScopeBandInk = 7.0 / 255                                // (248) over white
    package var searchScopeBarTop: CGFloat = 2
    package var searchScopeBarHeight: CGFloat = 32
    package var searchScopeInset: CGFloat = 16
    package var searchScopeSelectedInset: CGFloat = 2
    package var searchScopeFill = RGBA(r: 252, g: 252, b: 252)
    package var searchScopeSelectedFill = RGBA(r: 234, g: 234, b: 234)
    package var searchScopeFontSize: CGFloat = 15
    package var searchScopeShadowAlpha = 0.08
    package var searchScopeShadowRadius: CGFloat = 5
    package var searchScopeShadowOffset: CGFloat = 4
    package var searchSuggestionSeparatorInset: CGFloat = 16                  // the list's top separator, from both sides
}

/// The metrics of the profile currently laying out or painting (see `PlatformMetricsTable`).
package enum PlatformMetrics {
    nonisolated(unsafe) package static var current: PlatformMetricsTable = .macOS

    /// Makes `profile`'s table current; returns the previous one for `restore`.
    @inline(__always)
    package static func select(_ profile: PlatformProfile) -> PlatformMetricsTable {
        let previous = current
        if previous !== profile.metrics { current = profile.metrics }
        return previous
    }
}

extension PlatformMetricsTable {
    package static let macOS = PlatformMetricsTable()
}

/// macOS's date field at one control size (datepicker/sizes, macOS 27.0.1).
package struct DateFieldGeometry: Sendable {
    /// The widths a field's text takes: the whole slots its frame counts, and the advances it is
    /// drawn with, which are the system font's with tabular digits (CoreText, macOS 27.0.1).
    package struct TextWidths: Sendable {
        package var fontSize: CGFloat
        package var digit: CGFloat
        /// "/", ":" and the space.
        package var separator: CGFloat
        /// ", " between the date and the time.
        package var comma: CGFloat
        package var period: CGFloat
        package var digitAdvance: CGFloat
        package var separatorAdvances: [String: CGFloat]
        /// The narrow space before AM or PM (U+202F).
        package var periodGap: CGFloat
        /// Drawn right-aligned in the wider one's slot.
        package var periodAdvances: [String: CGFloat]
        /// How far the font raises a colon between digits.
        package var colonRaise: CGFloat

        // The slots are read from the frames of a date, a time and both; at 9 pt the split between
        // a digit and a separator is not determined, and is the one nearest the drawn advances.
        package static let size9 = TextWidths(fontSize: 9, digit: 5.75, separator: 3, comma: 6, period: 12, digitAdvance: 5.8359,
                                              separatorAdvances: ["/": 2.9092, ":": 2.8389, ".": 2.8389, "-": 4.4121, " ": 2.6982, ", ": 5.5371],
                                              periodGap: 1.4326, periodAdvances: ["AM": 14.2646, "PM": 13.9175], colonRaise: 0.945)
        package static let size11 = TextWidths(fontSize: 11, digit: 7, separator: 3, comma: 7, period: 15.5, digitAdvance: 6.9932,
                                               separatorAdvances: ["/": 3.4160, ":": 3.3301, ".": 3.3301, "-": 5.2529, " ": 3.1582, ", ": 6.4883],
                                               periodGap: 1.6113, periodAdvances: ["AM": 17.1553, "PM": 16.7310], colonRaise: 1.155)
        package static let size13 = TextWidths(fontSize: 13, digit: 8, separator: 4, comma: 8, period: 17, digitAdvance: 8.1123,
                                               separatorAdvances: ["/": 3.8848, ":": 3.7832, ".": 3.7832, "-": 6.0557, " ": 3.5801, ", ": 7.3633],
                                               periodGap: 1.752, periodAdvances: ["AM": 19.9697, "PM": 19.4683], colonRaise: 1.365)
    }
    package var text: TextWidths
    /// The plain field's height.
    package var fieldHeight: CGFloat
    /// The stepper field's height, and its width past the text's slots.
    package var height: CGFloat
    package var trailing: CGFloat
    /// The stepper field's white box: how far its border's edge ends before the frame's trailing
    /// edge, where its top is, and how far its bottom is above the frame's.
    package var capsuleTrailing: CGFloat
    package var capsuleTop: CGFloat
    package var capsuleBottom: CGFloat
    /// The stepper field's text line below the frame's top.
    package var textTop: CGFloat
    /// The stepper's box; x is `trailing` before the frame's trailing edge.
    package var stepper: CGRect
    package var stepperCornerRadius: CGFloat
    package var dividerTop: CGFloat
    package var dividerInset: CGFloat
    /// The chevrons: 45° arms `chevronWidth` either side of a centre `chevronShift` off the box's.
    package var chevronShift: CGFloat
    package var chevronWidth: CGFloat
    package var chevronStroke: CGFloat
    package var upApex: CGFloat
    package var downApex: CGFloat
}

/// macOS's segments and radio buttons at one control size (picker/choice-sizes, macOS 27.0.1).
package struct ChoiceGeometry: Sendable {
    /// The segmented control's height, which is also a segment's width past its widest title.
    package var segmentHeight: CGFloat
    package var segmentCornerRadius: CGFloat
    package var segmentBaseline: CGFloat
    package var radioSize: CGFloat
    package var radioDotSize: CGFloat
    package var radioLabelSpacing: CGFloat
    /// The options' font size, and a radio row's height; nil keeps the regular size's body text.
    package var fontSize: CGFloat?
    package var radioRowHeight: CGFloat?
}

/// A macOS slider at one control size: its frame's height, the track, the knob (whose centre
/// travels half its width in from each end) and the ticks' distance from the frame's top.
package struct SliderGeometry: Sendable {
    package var height: CGFloat
    package var trackHeight: CGFloat
    package var knob: CGSize
    package var tickTop: CGFloat

    package init(height: CGFloat, trackHeight: CGFloat, knob: CGSize, tickTop: CGFloat) {
        self.height = height; self.trackHeight = trackHeight; self.knob = knob; self.tickTop = tickTop
    }
}

/// A macOS stepper's geometry at one control size, in points from its frame's origin.
package struct StepperGeometry: Sendable {
    package var size: CGSize
    /// How far the bezel is drawn past the frame above and below.
    package var bezelOverflow: CGFloat
    package var dividerInset: CGFloat
    package var chevronLeading: CGFloat
    package var chevronTrailing: CGFloat
    package var chevronRise: CGFloat
    /// y of the up chevron's feet and of the down chevron's.
    package var upBase: CGFloat
    package var downBase: CGFloat
}

/// A macOS pop-up button's geometry at one control size.
package struct PopUpGeometry: Sendable {
    package var height: CGFloat
    package var fontSize: CGFloat
    package var textInset: CGFloat
    /// The widest option to the chevrons.
    package var chevronGap: CGFloat
    package var chevronWidth: CGFloat
    package var chevronTrailing: CGFloat
    package var chevronRise: CGFloat
    /// The up chevron's feet above the centre line and the down chevron's below it.
    package var upFeet: CGFloat
    package var downFeet: CGFloat
    package var stroke: CGFloat
    /// `nil`: a capsule.
    package var cornerRadius: CGFloat?
    /// The first text baseline from the control's top.
    package var baseline: CGFloat
    /// What the control adds to its widest option.
    package var chrome: CGFloat { textInset + chevronGap + chevronWidth + chevronTrailing }
}
