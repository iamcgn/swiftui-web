/// iOS overrides of the platform metrics, measured on the `ios/…` goldens (an iPhone SE
/// simulator on iOS 26, decision 0015; `Docs/elements/iOS.md`). Everything not set here keeps
/// macOS's value until an iOS fixture measures it.
extension PlatformMetricsTable {
    package static let iOS: PlatformMetricsTable = {
        let t = PlatformMetricsTable()
        applyIOS(to: t)
        return t
    }()

    /// Sets the iOS values on `t` (a table holding macOS's).
    package static func applyIOS(to t: PlatformMetricsTable) {
        t.scenePadding = 16                      // not measured on iOS: the default padding, as before
        t.disabledLabelOpacity = 0.24                                   // ios/toggle/basic `disabled`: 52 over the label's 215
        t.disabledInk = Color(storage: .dynamic(light: RGBA(r: 60, g: 60, b: 67, a: 76.0 / 255), dark: RGBA(r: 235, g: 235, b: 245, a: 76.0 / 255)))
        t.buttonBorderedDisabledInkScale = 0.75
        // Buttons (ios/button/basic): body labels, 12 pt sideways and 7 pt vertical padding in a capsule.
        t.buttonHorizontalPadding = 12
        t.buttonVerticalPadding = 7
        t.buttonHeight = 38.5
        // The bordered fill is the system fill grey, not black ink: (118, 118, 124) at 41/255 —
        // (233, 233, 234) on white, where black at 41/255 drew (214) — and (118, 118, 128) at
        // 82/255 in the dark appearance (ios/button/basic, ios/button/looks, ios/dark/controls).
        t.buttonFill = Color(storage: .dynamic(light: RGBA(r: 118, g: 118, b: 124, a: 41.0 / 255), dark: RGBA(r: 118, g: 118, b: 128, a: 82.0 / 255)))
        // Control sizes and the disabled look (ios/button/looks): mini and small are 31 pt capsules
        // of a subheadline label 10 in; large and extra large 54.5 pt capsules of a body label
        // 20 in; a disabled prominent button wears the bordered fill with its label at 17 %,
        // a disabled plain one its label at 50 %.
        t.buttonMiniHeight = 31
        t.buttonSmallHeight = 31
        t.buttonLargeHeight = 54.5
        t.buttonMiniFontSize = 15
        t.buttonSmallFontSize = 15
        t.buttonLargeFontSize = 17
        t.buttonMiniHorizontalPadding = 10
        t.buttonSmallHorizontalPadding = 10
        t.buttonLargeHorizontalPadding = 20
        t.buttonMiniVerticalPadding = 5                                  // the 21 pt subheadline line in 31
        t.buttonSmallVerticalPadding = 5
        t.buttonLargeVerticalPadding = 15
        t.buttonSmallUsesTextStyle = true
        t.buttonDisabledLabelAlpha = 0.24
        t.buttonProminentDisabledLabelAlpha = 0.17
        t.buttonProminentDisabledUsesPlainFill = true
        t.buttonProminentDisabledKeepsTint = false
        t.buttonDestructiveTintsLabel = true
        t.destructiveColor = RGBA(r: 255, g: 57, b: 59)
        t.dividerThickness = 0.5                                        // ios/layout/basics `divider`: a hairline
        // ios/divider/basic, ios/dark/divider (iOS 27.2): UIKit's separator colour, not a list's line.
        t.dividerColor = RGBA(r: 60, g: 60, b: 67, a: 74.0 / 255)
        t.dividerColorDark = RGBA(r: 84, g: 84, b: 88, a: 0.6)
        // Toggle (ios/toggle/basic, ios/controls/settings): iOS 27.2's switch has a 61 × 28 frame
        // at the row's trailing edge and a 63 × 28 capsule from the frame's leading edge (2 past
        // its trailing one), a 37 × 24 white pill knob 2 in from either end, green (52, 199, 89)
        // when on. iOS 26.0 and 27.0: a 66 × 30 frame, a 68 × 30 capsule, a 38 × 25 knob 2.5 in.
        t.switchFrameSize = CGSize(width: 61, height: 28)
        t.switchSize = CGSize(width: 63, height: 28)                    // re-read 2026-12-26: pixels 27 … 55 of the `on` row, the knob 2 in above and below (was 27)
        t.switchKnobSize = CGSize(width: 37, height: 24)
        t.switchKnobInset = 2
        // The off track is the tertiary label colour on 27.2: (60, 60, 67) at 76/255, and
        // (235, 235, 245) at 76/255 in the dark appearance (ios/toggle/basic, ios/dark/controls).
        t.switchOffColor = RGBA(r: 60, g: 60, b: 67, a: 76.0 / 255)
        t.switchOffColorDark = RGBA(r: 235, g: 235, b: 245, a: 76.0 / 255)
        t.switchLabelSpacing = 8
        // Slider (ios/slider/basic, iOS 26): 31 pt rows, a 6 pt track with the accent fill, a
        // 38 × 25 capsule thumb (its shadow 13/255 above, 18/255 below, fading over some 12 pt),
        // 3 pt dots (198, 198, 200) under a stepped slider's track.
        t.sliderHeight = 31
        t.sliderTrackHeight = 6
        t.sliderKnobSize = CGSize(width: 37, height: 24)                // iOS 27.2 (ios/dark/slider-thumb); 38 × 25 was read off the light golden's shadowed edge
        t.sliderKnobInset = 19
        t.segmentPadding = 21
        t.sliderTrackAlpha = 25.0 / 255
        t.sliderTickSize = 3
        t.sliderFillsWithAccent = true
        t.sliderKnobShadowAlpha = 0.12
        t.sliderKnobShadowRadius = 5
        t.sliderKnobShadowOffset = 1
        // Stepper (ios/stepper/basic on the iPhone SE simulator, re-measured 2026-12-23): a 94 × 32
        // frame holding a 93 × 32 capsule filled (238), black − | + glyphs, a divider (185) 4 in
        // from its top and bottom; the disabled one is drawn the same.
        t.stepperSize = CGSize(width: 94, height: 32)
        t.stepperPillInset = CGSize(width: 0.5, height: 0)
        t.stepperCornerRadius = 16
        t.stepperFill = 17.0 / 255
        t.stepperGlyphAlpha = 1
        t.stepperGlyphStroke = 1.75                                     // iOS 27.2: the minus covers 22.06 pt² over its 13 pt (1.7), the plus's upright reads 1.74 across
        t.stepperPlusDrop = 0.5                                         // iOS 27.2: the plus's ink centres 0.46 below the minus's line
        t.stepperDividerVerticalInset = 4
        t.stepperDisabledDims = false
        t.stepperFillDark = RGBA(r: 230, g: 230, b: 242, a: 20.0 / 255)
        t.textFieldDisabledDimsText = false
        t.textFieldPlainTextAlpha = nil
        t.textFieldPlainPlaceholderAlpha = nil
        t.textFieldDisabledFillAlpha = 230.0 / 255                      // ios/controls/disabled-inputs `field`: (250, 250, 250) over the border
        t.stepperDisabledFill = 17.0 / 255
        t.stepperDividerAlpha = 57.0 / 255                              // (185) on the (238) fill
        // TextField (ios/textfield/basic): 34 pt rounded border 0.5 pt inside, 4 pt corners; 26 pt plain.
        t.textFieldHeight = 34
        t.textFieldMultilinePadding = 8
        t.textFieldIdealInset = 0                                       // unmeasured
        t.textFieldHorizontalPadding = 7.5
        t.textFieldVerticalPadding = 4.75
        t.textFieldCornerRadius = 4
        t.textFieldLinePadding = 7                                      // iOS 27.2 (ios/textfield/basic): a one-line field's text is 7 in, its corners 6; a vertical one keeps 7.5 and 4
        t.textFieldLineCornerRadius = 6
        t.textFieldBorderWidth = 0.5
        t.textFieldBorderAlpha = 0.2
        t.textFieldBorderInside = true
        t.textFieldTextOffset = 0.25                                    // the row label's baseline: 23.5 down, not 23.25
        t.textCaretWidth = 2                                            // UIKit's insertion point (ios/search/presented, ios/search/long)
        t.textCaretColor = RGBA(r: 66, g: 107, b: 242)
        t.textCaretHeight = 26
        t.textCaretIsRounded = true
        t.textCaretUsesAccent = true
        t.textSelectionColor = RGBA(r: 0, g: 122, b: 255, a: 0.2)       // unverified: the tint at 20 %
        t.textFieldPlainExtraHeight = 1.5
        t.textFieldPlainEmptyExtraHeight = 0.5                          // ios/dark/controls `emptyField`: 25 with only the placeholder on iOS 27.2 (26 on 26.0, like with text)
        t.buttonLabelSpacesBelow = true
        t.textFieldPlainTextOffset = -0.75
        // ios/texteditor/lines (iOS 27.2): the UITextView's font is the body font; a text style's line is its pitch (body 26, title 42, caption 19)
        // with the baseline its own under the 8 pt container inset (body 26.5 down); a system font's line is the font's own, unrounded (17 pt: 20.29, baseline 24.19 down).
        t.textEditorDefaultFamily = nil
        t.textEditorRoundsLines = false
        t.textEditorTopInset = 8
        // ios/texteditor/styles: four styles sit half a point lower than their table baseline, and the large title's lines are 48.5 apart.
        t.textEditorStyleLines = [.largeTitle: (37, 48.5), .title3: (21.5, 29), .caption: (13.5, 19), .caption2: (12.5, 16)]
        t.textEditorFaceRatios = ["system": (0.9521, 0.2412), "system-rounded": (0.9521, 0.2412), "system-monospaced": (0.9521, 0.2412), "system-serif": (0.9521, 0.2412)]
        t.textEditorBaseSize = 17
        t.textEditorTopGap = 14.5                                       // ios/controls/disabled-inputs `editor`: the body cap top 14.5 below the frame's (other sizes unverified)
        t.textFieldPlainDrawOffset = 1                                  // iOS 27.2: the glyphs' cap top 7 below the frame's top, not 6
        t.textFieldVerticalTextOffset = -1                              // ios/textfield/vertical: the first line's box 3.75 below a bordered field's top
        t.textFieldVerticalTextShift = -1.5
        t.textFieldVerticalBorderAlpha = 28.0 / 255                     // (227) over white
        t.textFieldVerticalPlaceholder = RGBA(r: 197, g: 197, b: 199)
        // iOS 27.2: placeholderText, (60, 60, 67) at 30 % — (197, 197, 199) on white (ios/textfield/basic,
        // ios/controls/settings) and (193, 193, 195) on a disabled field's fill (ios/controls/disabled-inputs).
        t.textFieldPlaceholder = RGBA(r: 60, g: 60, b: 67, a: 0.3)
        // iOS 27.2's search field (ios/search/basic): a glass capsule with a dark edge and a white
        // rim, a black semibold magnifier and a placeholder at (146, 145, 150) over the field.
        t.searchFieldEdgeAlpha = 0.25
        t.searchFieldEdgeEndAlpha = 0.08
        t.searchFieldRimAlpha = 1
        t.searchMagnifierWeight = .medium
        t.searchMagnifierSize = 17
        t.searchCancelGlyphSize = 21
        t.searchTextWeight = .medium
        t.searchTokenPadding = 4                                        // tags of 52 and 38.5 for Fresh and Red (ios/search/tokens)
        t.searchTokenTextGap = 3
        t.searchRunTokenTextGap = 1.5                                   // under the system's right-to-left setting: Fresh to 230.5, ch's ink from 233
        t.searchEmptyCaretGap = 1.5                                     // the caret 164 to 166 after Red's 163.5, text from 166.5 (ios/search/tokens-only)
        t.searchMagnifierLead = 1                                       // ink from 42 left to right, to 278 right to left, at rest and presented (ios/search/basic)
        t.searchTokenCornerRadius = 4
        t.searchTokenFill = RGBA(r: 136, g: 137, b: 143)
        t.searchTextRise = 1
        t.searchPromptRise = 0.5
        t.searchClearGap = 4.5
        t.searchGlyphsArePrimary = true
        t.searchPlaceholder = RGBA(r: 60, g: 60, b: 67, a: 0.54)
        t.textFieldPlaceholderDark = RGBA(r: 235, g: 235, b: 245, a: 0.3)   // placeholderText; ios/dark/controls reads white at 25 %
        t.secureBulletDiameter = 7
        t.secureBulletPitch = 10.5
        t.secureBulletInset = 1.5
        t.secureBulletBaselineOffset = 6.75
        // Picker (ios/picker/basic): the menu is a borderless value + chevrons; the segmented control fills its width.
        t.popUpHeight = 40.5
        t.popUpTextInset = 12
        t.popUpChevronGap = 6.25
        // iOS 27.2 (ios/form/basic `picker`): the value ends 16 before the row's trailing edge (text 218.5 …
        // 268 of 284), the 7 pt chevrons 6.25 after it and 2.75 before the edge (ink 273.5 … 282, 240 … 252.5).
        t.popUpRowChevronRoom = 16
        t.popUpRowChevronTrailing = 2.75
        t.popUpRowChevronDrop = -0.25
        // The menu button's chevrons (ios/picker/basic): ink 8.5 × 12.5, 2.5 between the pair,
        // 14 from the trailing edge and 6.5 after the value, whose text sits a point low.
        t.popUpChevronWidth = 7
        t.popUpChevronTrailing = 14.75
        t.popUpChevronRise = 3.5
        t.popUpChevronStroke = 1.5
        t.popUpChevronOffset = 2
        t.popUpTextDrop = 0.5                                             // iOS 27.2 (ios/picker/basic, text drawn without font smoothing): the value half a point under centre
        t.segmentedHeight = 31
        t.segmentedFill = 31.0 / 255
        t.segmentedCornerRadius = 15.5
        // The capsule is (118, 118, 128) at 31/255 (dark: 61/255), drawn 32 tall from the 31 pt
        // frame's top; the selected pill 2 inside it; titles in the opaque label colour.
        t.segmentedTint = RGBA(r: 118, g: 118, b: 128)
        t.segmentedTintAlphaDark = 61.0 / 255
        t.segmentedBottomOverflow = 1
        t.segmentedSelectedInset = CGSize(width: 2, height: 2)
        t.segmentedSelectedIsWhite = true
        t.segmentedTextAlpha = 1
        t.segmentedSelectedTextAlpha = 1
        // iOS 27.2 (ios/picker/basic): unselected titles in regular, the selected one in medium
        // (ink of "Small" 395 against SF 13 pt regular's 387 and medium's 463; iOS 26 drew
        // medium and semibold).
        t.segmentedFontWeight = 400
        t.segmentedSelectedFontWeight = 500
        t.segmentedTextTop = 8
        // Lists and forms: inset grouped cards on a grey ground, 56 pt rows (ios/list/basic, ios/form/basic).
        t.listRowMinimumHeight = 56
        // Label rows (ios/label/list): the icon at the large image scale, centred in a 24 pt slot
        // (overflowing it), 16 to the title.
        t.listLabelIconWidth = 24
        t.listLabelIconSpacing = 16
        t.listLabelIconScale = .large
        t.listLabelIsTitleHeight = true                                 // row2: a 28.5 pt gear, the label 24.5, the row 56
        t.controlsUsePlainSpacing = true                                // ios/layout/controls
        t.menuIsPlainLabel = true                                       // ios/menu/basic: "Options" is 62 wide, its body label
        t.menuDisabledLabelAlpha = 67.0 / 255
        // ProgressView (ios/progress/basic): a 4 pt accent bar on a (120, 120, 125) 20 % track, no
        // indeterminate segment, the label 4 above; the circular style is the 20 pt spinner even
        // with a value, its label below in the secondary colour.
        t.textFieldScrollMargin = 9
        t.textFieldScrollCentersCaret = false
        t.progressRowHeight = 4
        t.progressBarHeight = 4
        t.progressTrackColor = RGBA(r: 120, g: 120, b: 125, a: 51.0 / 255)
        // ios/dark/form-controls (iOS 27.2): (61, 61, 65) over the (28, 28, 30) card.
        t.progressTrackColorDark = RGBA(r: 120, g: 120, b: 128, a: 92.0 / 255)
        // ios/list/inset-margins (iOS 27.2): forms 4, 12, 16 and 40 pt in have cards 12, 8, 8 and 8
        // from their edge; a plain list 12 in starts its rows 8 in. Each side on its own.
        t.listEdgeMarginGiven = 8
        // ios/colorpicker/basic (iOS 27.2): a 28 pt well, a disc inside a rainbow ring.
        t.colorWellSize = CGSize(width: 28, height: 28)
        t.colorWellIsRing = true
        t.progressFillsWithAccent = true
        t.progressTrackEdgeAlpha = 0
        t.progressTrackEdgeAlphaDark = 0
        t.sliderValueLabelSpacing = nil   // not measured on iOS
        t.progressIndeterminateSegment = 0
        t.progressLabelSpacing = 4
        t.progressCircularIsSpinner = true
        t.progressRingRegularDiameter = 20
        // Gauge (ios/gauge/basic, ios/gauge/accessory; iOS 27.2): a 16 pt capsule in the accent
        // on a (115, 115, 123) 31/255 track; the accessory capacity bar is the progress bar's
        // (4 pt, its label 4 over it and a caption value 4 under); the accessory track, knob
        // and rings are the label colour itself, a capacity ring's track 89/255 of it; the
        // accessory labels are 17 pt semibold rounded; a ring's value sits on its centre in a
        // 31 pt frame, its end labels are 11 pt medium in 16 pt frames 20.3 under the centre.
        t.gaugeBarCornerRadius = 8
        t.controlAccentColor = nil
        t.controlAccentColorDark = nil
        // ios/color/tint, ios/dark/tint (iOS 27.2): controls fill with the tint itself; a
        // bordered button under a tint is the tint at 46/255 (51/255 in dark) under its label.
        t.controlTintShade = 0
        // ios/redacted/controls (iOS 27.2): bars are the ink at 41/255; a field's text is a bar.
        t.placeholderInkAlpha = 41.0 / 255
        t.textFieldRedactsText = true
        t.buttonTintedFillAlpha = 46.0 / 255
        t.buttonTintedFillAlphaDark = 64.0 / 255
        t.buttonTintedFillRedAlphaDark = 51.0 / 255
        t.gaugeAccessoryCapacityKeepsValueGap = false
        t.buttonTintedFillYellowAlpha = 51.0 / 255
        t.buttonTintedDisabledFillAlpha = nil
        t.buttonProminentFill = nil
        t.gaugeTrackColor = RGBA(r: 115, g: 115, b: 123, a: 31.0 / 255)
        t.gaugeFillsWithAccent = true
        t.gaugeRowSpacesAsAView = true
        t.gaugeAccessoryCapacityBarHeight = 4
        t.gaugeAccessorySpacing = 4
        t.gaugeAccessoryValueExtraGap = 0
        t.gaugeAccessoryCapacityValueStyle = .caption
        t.gaugeAccessoryCapacityValueHeight = nil
        t.gaugeAccessoryValueDesign = .rounded
        t.gaugePrimaryAlpha = 1
        t.gaugeRingTrackAlpha = 89.0 / 255
        t.gaugeRingValueLift = 0.25                                     // iOS 27.2, read without font smoothing (2026-12-27): the open rings' value ink 19.5 … 37 of the frame, as Apple's
        t.gaugeRingValueHeight = 31
        t.gaugeRingCapacityValueSize = 24
        t.gaugeRingLabelWeight = .medium
        t.gaugeRingLabelHeight = 16
        t.gaugeRingLabelOffset = 18.8                                   // iOS 27.2 (ios/gauge/accessory): the end labels' ink spans 59 … 67 of the ring's 58 pt frame (was 20.3)
        t.gaugeRingOpenValueLift = 1                                    // iOS 27.2: the open ring's value ink spans 34.5 … 52, the capacity ring's 35 … 53
        t.gaugeRingEndOffset = 17.98
        // iOS 27.2 (ios/progress/basic, 2026-12-27): 2.5 pt capsules from 3.5 to 10 pt out, the
        // darkest 130/255, then 108, 86, 64 and 42 for the rest. The macOS radii had been left
        // in place, which drew a 31 pt spinner in the 20 pt frame.
        t.spinnerInnerRadius = 4.75
        t.spinnerOuterRadius = 8.75
        t.spinnerSpokeWidth = 2.5
        t.spinnerMaxAlpha = 130.0 / 255
        t.spinnerMinAlpha = 42.0 / 255
        t.spinnerTrail = 4
        // iOS 27.2 (ios/progress/forms, 2026-12-28). Control sizes: mini and small are a 14 pt
        // spinner of 2 pt spokes from 3 to 7 out; large and extra large a 37 pt frame holding a
        // 35 pt spinner at its top left, 5 pt spokes from 5 to 17.5 out. The spokes are
        // (60, 60, 66) at the alphas above, and under a tint the tint at 5/3 of them (the left
        // spoke 119/255 plain, 198/255 red). A linear bar's value label is the caption style.
        t.progressRingMiniDiameter = 14
        t.progressRingSmallDiameter = 14
        t.progressRingLargeDiameter = 37
        t.spinnerSmallSpokes = (box: 14, inner: 4, outer: 6, width: 2)
        t.spinnerLargeSpokes = (box: 35, inner: 7.5, outer: 15, width: 5)
        t.spinnerColorLight = RGBA(r: 60, g: 60, b: 66)
        t.spinnerColorDark = RGBA(r: 235, g: 235, b: 245)   // ios/dark/progress (iOS 27.2): the dark secondary label's colour, the same alphas
        t.spinnerTintAlphaScale = 5.0 / 3
        t.progressValueLabelStyle = .caption
        t.spinnerMiniDiameter = nil
        t.progressRowHeightSmall = nil                                  // the bar is 4 pt at every control size
        t.progressBarHeightSmall = nil
        t.progressSmallLabelSize = nil
        t.progressMiniLabelSize = nil
        // Not measured on iOS: the sizes of controls offered nothing keep their earlier values.
        t.progressBarIdealWidth = 100
        t.listCollapsesUnproposed = false
        t.spinnerHeadOffset = 1
        t.spinnerFadeDirection = -1
        // iOS 27.2: 232 over a white row (ios/list/plain, ios/list/basic); in dark 42, 42, 44 over
        // black and 56, 56, 59 over a (28, 28, 30) card (ios/dark/list-plain, ios/dark/list).
        t.listSeparatorAlpha = 23.0 / 255
        // DisclosureGroup (ios/disclosure/basic, ios/disclosure/form; iOS 27.2): a 2 pt black
        // chevron at the trailing edge, 7 × 12 pointing right and 11.5 × 7 pointing down; in a
        // list the children are rows 20 further in and the label keeps the row's own inset.
        t.disclosureChevronTrailing = true
        t.disclosureChevronWidth = 11.5
        t.disclosureChevronHeight = 12
        t.disclosureChevronStroke = 2
        t.disclosureChevronAlpha = 1
        t.listOutlineIndent = 0
        t.listOutlineLevelIndent = 20
        // GroupBox (ios/groupbox/stack, iOS 27.2): the card pads 16 and rounds 8.
        t.groupBoxPadding = 16
        t.groupBoxCornerRadius = 8
        t.listSeparatorDark = RGBA(r: 84, g: 84, b: 88, a: 0.5)
        // Navigation bars (ios/nav/basic, ios/nav/inline): 116.5 with the large title, 64 inline.
        t.navigationBarLargeHeight = 116.5
        t.navigationBarInlineHeight = 64
        t.navigationLargeTitleCollapse = 52.5                           // ios/nav/scroll: the bars' difference
        // iOS 27.2 (ios/nav/scroll): a large title scrolling up stays sharp with nothing over it,
        // and the collapsed bar is a near-opaque material with a hairline under it.
        t.navigationLargeTitleGlassBlur = 0
        t.navigationBarMaterialAlpha = 0.69
        t.navigationBarMaterialBlur = 3
        t.navigationBarHairline = RGBA(r: 230, g: 230, b: 230)
        t.navigationBarMaterialDark = RGBA(r: 12, g: 12, b: 12, a: 0.69)
        t.navigationBarMaterialBlurDark = 6
        t.navigationBarHairlineDark = RGBA(r: 255, g: 255, b: 255, a: 26.0 / 255)
        t.navigationTitleInset = 16                                     // the large title starts 16 in (ios/nav/basic pixels)
        t.navigationLargeTitleTop = 64                                  // its line starts 64 down: the S of Settings ends at 101 (ios/nav/basic pixels)
        t.sheetNavigationBarTopInset = 5.5                              // ios/sheet/nav (iOS 27)
        // Sheets, alerts, dialogs, the tab bar, date pills and list selection (2026-09-18, the iPhone SE
        // simulator: ios/sheet/, ios/alert/, ios/dialog/, ios/tabs/, ios/datepicker/compact, ios/list/selection).
        t.sheetsFillWindow = true
        t.sheetsCentred = false
        t.sheetTopInset = 21
        t.sheetCornerRadius = 39
        t.sheetMediumHeightFraction = 354.5 / 667
        t.sheetMediumSideInset = 8
        t.sheetMediumBottomInset = 7.5
        t.sheetMediumScalesContent = true
        t.sheetMediumBottomCornerRadius = 21
        t.sheetMediumGlassFill = RGBA(red: 1, green: 1, blue: 1, alpha: 0.5)
        t.sheetMediumGlassBlur = 1.5
        t.sheetMediumHairlineStops = [(0, 0.04), (0.12, 0.2), (0.3, 0.35), (0.9, 0.35), (1, 0.1)]
        t.sheetMediumHighlightStops = [(0, 0.85), (0.04, 0), (0.97, 0), (1, 0.6)]
        t.sheetGrabberSize = CGSize(width: 57, height: 4)
        t.sheetGrabberTop = 5.5
        t.sheetGrabberAlpha = 0.26
        t.presentationDimAlpha = 0.2
        // iOS 27 alerts and dialogs (ios/alert/basic, ios/alert/stacked, ios/dialog/basic on the
        // iOS 27 simulator, 2026-10-11): a 320 pt glass panel (237) centred in the window, the
        // 17 pt bold title and 15 pt secondary message leading-aligned 31.5 in, 48 pt capsule
        // buttons (a row of two 20 in and 16 apart, otherwise stacked 16 in and 8 apart), 16 above
        // the bottom; the dialog a 241 pt white panel centred on its source with the same texts
        // and stacked buttons, no arrow, cancel buttons left out.
        t.alertWidth = 320
        t.alertCornerRadius = 34
        t.alertFill = RGBA(r: 237, g: 237, b: 237)
        t.alertInsets = EdgeInsets(top: 26, leading: 16, bottom: 16, trailing: 16)
        t.alertTextInset = 14
        t.alertTitleMessageGap = 10.5
        t.alertMessageButtonsGap = 20
        t.alertButtonHeight = 48
        t.alertButtonGap = 8
        t.alertStackedButtonGap = 8
        t.alertRowButtonInset = 0
        t.alertButtonFillAlpha = 31.0 / 255                             // (206) over 237
        t.alertDestructiveColor = RGBA(r: 216, g: 63, b: 56)
        t.alertTitleLineSpacing = 5
        t.alertMessageLineSpacing = 5
        t.alertTitleFontWeight = 600
        t.alertButtonFontWeight = 500
        t.alertCancelFontWeight = 500
        t.alertButtonTextDrop = 1
        t.alertCancelFilled = false
        t.alertPlainButtonColorIsAccent = false
        t.dialogsArePopovers = true
        t.dialogCentredOnSource = true
        // iOS 27 (ios/dialog/source): the arrow's tip touches the source, 13 from the panel; its base is 31 wide.
        t.dialogSourceGap = 0
        t.dialogArrowHeight = 13
        t.dialogArrowWidth = 31
        t.dialogEdgeMargin = 9.5
        t.dialogWidth = 241
        t.dialogCornerRadius = 32.5
        t.dialogInsets = EdgeInsets(top: 26.5, leading: 16.5, bottom: 16, trailing: 16.5)
        t.dialogTextInset = 13.5
        t.dialogMessageSize = 15
        t.dialogTitleMessageGap = 9.5
        t.dialogMessageButtonsGap = 20.5
        t.dialogButtonHeight = 48
        t.dialogButtonGap = 8
        t.dialogGlassFill = RGBA(r: 254, g: 254, b: 254)
        t.dialogButtonFillAlpha = 31.0 / 255                            // (223) over 254
        t.tabBarAtBottom = true
        t.datePills = true
        t.listSelectionInset = 0
        t.listSelectionCornerRadius = 0
        // ContentUnavailableView (iOS 27, ios/unavailable/sizes probed 2026-12-23): 16 above the
        // symbol (a 56.5 × 40.5 tray), the title 20 below it, the description 3 below the title
        // and 27 above what follows; 19 beneath (label 123.5, + description 181.5), the
        // small actions 3 further down and 16 from the bottom (202.5).
        // 40 pt on the OS 27 symbol table gives the tray 56 × 40.5 (40.5 pt gave it on the OS 26 one).
        t.unavailableIconSize = 40
        t.unavailableTopPadding = 16
        t.unavailableIconGap = 20
        t.unavailableDescriptionGap = 3
        t.unavailableDescriptionBottom = 27
        t.unavailableActionsGap = 3
        t.unavailableBottomPadding = 19
        t.unavailableActionsBottomPadding = 16
        t.unavailableTitleIsPrimary = true
        t.unavailableIconIsSecondary = true
        t.unavailableActionsAreSmall = true
        t.listSelectionFill = RGBA(r: 209, g: 209, b: 214)
        t.listEditLeadingInset = 40
        t.listEditGripWidth = 40
    }
}
