// The previous golden baseline's metrics (decision 0028). The goldens move from macOS 26.2 and
// iOS 26.0 to macOS 27.0.1 and iOS 27.2 family by family; `PlatformMetricsTable.macOS` and
// `.iOS` are the model the runtime ships and follow the families that have moved. A fixture
// whose golden is still from the previous baseline (FixtureKit's `GoldenBaselines.previous`)
// is run against the tables below, which put back the value a moved family changed.
//
// When a family's PR changes a metric to its 27 value, it sets the old value here (in
// `applyMacOS26` for a macOS default, in `applyIOS26` for an iOS override), naming a fixture
// that still needs it. Nothing here is read by an app. The file goes when no golden is left on
// the previous baseline.

extension PlatformMetricsTable {
    /// macOS 26.2's values of the metrics the macOS 27.0.1 goldens moved.
    package static func applyMacOS26(to t: PlatformMetricsTable) {
        // macOS 26.6 centred a navigation stack's layers in a box as large as the largest one
        // (nav/path-change on its 26.6.2 golden; any fixture still on that baseline).
        t.navigationLayersCentreInFrame = false
        // macOS 26.2 drew the harness's inactive window in greys: sliders, checked boxes and
        // selected radio buttons without the accent, dimmed segment titles (any control
        // fixture still on that baseline).
        t.inactiveControlsKeepAccent = false
        t.segmentedTextAlpha = 137.0 / 255
        t.segmentedSelectedTextAlpha = 152.0 / 255
        t.segmentedDividerAlpha = 43.0 / 255
        t.segmentedDividerInset = 6
        t.tabDividerAlpha = 43.0 / 255
        // macOS 26.2: a segment 21 wider than its title, the slider knob's shadow below it, a
        // checkbox 6 from a text on either side.
        t.segmentPadding = 21
        t.sliderKnobShadowOffset = 1
        t.sliderDisabledFilledAlpha = 42.0 / 255
        t.controlsKeepSixFromText = true
        // macOS 26.2's split menu button and form slider row.
        t.menuSplitGap = 8
        t.menuSplitDividerAlpha = 0.12
        t.menuSplitTrailing = 24
        t.menuSplitChevronTrailing = 11.25
        t.menuSplitChevronStroke = 1
        t.formSliderRowHeight = 23
        t.formSliderLabelTop = 7
        t.formSliderTrackTop = 1
        t.formGroupedPrompt = nil   // unmeasured on 26.2: the field's own prompt colour
        t.formGroupedPromptDark = nil
    }

    /// iOS 26.0's values of the metrics the iOS 27.2 goldens moved.
    package static func applyIOS26(to t: PlatformMetricsTable) {
        // iOS 27.2 starts a grouped row's content 20 inside its card; 26.0 and 27.0 drew it 16 in
        // (ios/nav/basic, ios/dark/list, ios/representable/list).
        t.listGroupedContentInset = 16
        // iOS 26.0's bar over scrolled content: a grey tint easing out over 80 pt, the large
        // title blurred under it (ios/dark/nav, ios/representable/hostingnav).
        t.navigationLargeTitleGlassBlur = 1.5
        t.navigationBarMaterialAlpha = 0
        t.navigationBarHairline = nil
        // iOS 26.0's search field: 46 pt in a 76 pt band (60 presented, 12 from the sides), a
        // flat fill with a soft shadow, a grey regular magnifier (ios/search/active).
        t.searchBandHeight = 76
        t.searchPresentedBandHeight = 60
        t.searchFieldHeight = 46
        t.searchPresentedFieldInset = 12
        t.searchFieldTop = 1
        t.searchPresentedFieldTop = 0.5
        t.searchFieldFill = RGBA(r: 252, g: 253, b: 255, a: 0.8)
        t.searchFieldEdgeAlpha = 0
        t.searchFieldEdgeEndAlpha = 0
        t.searchFieldRimAlpha = 0
        t.searchMagnifierWeight = .regular
        t.searchGlyphsArePrimary = false
        t.searchPlaceholder = nil
        t.searchFieldShadowAlpha = 0.08
        t.searchFieldShadowRadius = 8
        t.searchMagnifierInset = 20
        t.searchMagnifierSize = 17
        t.searchTextInset = 48
        t.searchClearTrailing = 21
        t.searchScopeBandHeight = 44
        t.searchCancelTop = 0
        t.searchTokenLeading = 0
        // Measured on iOS 27.2 only: 26 keeps what it had.
        t.searchTextWeight = .regular
        t.searchTokenPadding = 4.5
        t.searchTokenTextGap = 4
        t.searchRunTokenTextGap = 2.5
        t.searchEmptyCaretGap = nil
        t.searchMagnifierLead = 0
        t.searchTokenCornerRadius = 6
        t.searchTokenFill = RGBA(r: 142, g: 142, b: 147)
        t.searchTextRise = 0
        t.searchPromptRise = 0
        t.searchClearGap = 0
        t.searchCancelGlyphSize = 17
        t.searchClearShowsAtRest = false
        t.textCaretColor = nil
        t.textCaretHeight = nil
        t.textCaretIsRounded = false
        // iOS 26.0's switch (and 27.0's): a 66 × 30 frame (ios/representable/controls).
        t.switchFrameSize = CGSize(width: 66, height: 30)
        t.switchSize = CGSize(width: 68, height: 30)
        t.switchKnobSize = CGSize(width: 38, height: 25)
        t.switchKnobInset = 2.5
        t.switchOffColor = RGBA(r: 118, g: 118, b: 124, a: 41.0 / 255)
        t.switchOffColorDark = RGBA(r: 118, g: 118, b: 128, a: 82.0 / 255)
        // iOS 26.0: an empty plain field is 26 pt like one with text, and a borderless button
        // keeps the plain 8 below it (ios/representable/controls).
        t.textFieldPlainEmptyExtraHeight = 1.5
        t.buttonLabelSpacesBelow = false
    }

    package static let macOS26: PlatformMetricsTable = {
        let t = PlatformMetricsTable()
        applyMacOS26(to: t)
        return t
    }()

    /// iOS 26 inherits what it does not measure from macOS 26.2, as iOS does from macOS.
    package static let iOS26: PlatformMetricsTable = {
        let t = PlatformMetricsTable()
        applyMacOS26(to: t)
        applyIOS(to: t)
        applyIOS26(to: t)
        return t
    }()
}

extension PlatformProfile {
    /// The macOS profile as the macOS 26.2 goldens measured it (decision 0028).
    package static let macOS26: PlatformProfile = {
        var profile = PlatformProfile.macOS
        profile.metrics = .macOS26
        return profile
    }()

    /// The iOS profile as the iOS 26.0 goldens measured it (decision 0028).
    package static let iOS26: PlatformProfile = {
        var profile = PlatformProfile.iOS
        profile.metrics = .iOS26
        return profile
    }()

    /// Whether this profile reproduces the previous golden baseline.
    package var isPreviousBaseline: Bool { metrics === PlatformMetricsTable.macOS26 || metrics === PlatformMetricsTable.iOS26 }
}
