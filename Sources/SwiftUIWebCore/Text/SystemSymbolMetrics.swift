// The layout size of a symbol image (Docs/elements/Image.md): measured sizes from
// SystemSymbolMetricsTable at the macOS text-style point sizes, 13 pt weights and image scales,
// scaled linearly for anything else.

package enum SystemSymbolMetrics {
    package struct Size: Equatable, Sendable {
        package var width: CGFloat
        package var height: CGFloat
        /// How far the frame's bottom sits below the text baseline.
        package var descent: CGFloat

        package init(width: CGFloat, height: CGFloat, descent: CGFloat) {
            self.width = width
            self.height = height
            self.descent = descent
        }
    }

    /// The measured star at 13 pt, the stand-in for symbols with a glyph but no measurement.
    package static let fallback = Size(width: 16.5, height: 16, descent: 3)

    private static let semiboldIndex = 8, boldIndex = 9, smallIndex = 10, largeIndex = 11, bodyIndex = 3
    // The columns after the first twelve (`SystemSymbolMetricsTable.extendedValueCount`): 20, 28
    // and 34 pt, then 17 pt in five weights and at the two image scales, then 36 pt.
    private static let largeBodyIndex = 5, lightIndex17 = 15, mediumIndex17 = 16, semiboldIndex17 = 17, boldIndex17 = 18, heavyIndex17 = 19, smallIndex17 = 20, largeIndex17 = 21
    /// The regular-weight point sizes and their columns, ascending, for a short or a full row.
    private static let shortSizes: [(size: Double, index: Int)] = SystemSymbolMetricsTable.pointSizes.enumerated().map { ($0.element, $0.offset) }
    private static let fullSizes: [(size: Double, index: Int)] = (shortSizes + [(20, 12), (28, 13), (34, 14), (36, 22)]).sorted { $0.size < $1.size }

    /// The size of `name` at `pointSize`, `weight` and `scale`, or nil when the symbol was not
    /// measured. Exact at the measured variants; other sizes scale the nearest measured size at
    /// or below linearly, other weights and scales apply the measured ratios of 13 pt (below
    /// 15 pt) or 17 pt, all to the half point.
    /// `iOS` reads the rows iOS lays out differently first.
    package static func size(named name: String, pointSize: CGFloat, weight: Font.Weight, scale: Image.Scale, legacy: Bool = false, iOS: Bool = false, extended: [String: [Double]] = [:]) -> Size? {
        guard let values = SystemSymbolMetricsTable.values(named: name, legacy: legacy, iOS: iOS, extended: extended), values.count >= 36 else { return nil }
        return size(values: values, pointSize: pointSize, weight: weight, scale: scale)
    }

    package static func size(values: [Double], pointSize: CGFloat, weight: Font.Weight, scale: Image.Scale) -> Size {
        func entry(_ index: Int) -> Size {
            Size(width: values[3 * index], height: values[3 * index + 1], descent: values[3 * index + 2])
        }
        // A row of the OS 26 table has the first twelve columns only.
        let full = values.count >= SystemSymbolMetricsTable.extendedValueCount
        // The weight's column at 13 pt and at 17 pt, and whether the 13 pt one is the semibold
        // column applied backwards (a light weight in a short row).
        let weight13: Int?, weight17: Int?
        var inverse13 = false
        switch weight.value {
        case ..<400: weight13 = full ? nil : semiboldIndex; weight17 = lightIndex17; inverse13 = !full
        case ..<500: weight13 = nil; weight17 = nil
        case ..<600: weight13 = nil; weight17 = mediumIndex17
        case ..<700: weight13 = semiboldIndex; weight17 = semiboldIndex17
        case ..<800: weight13 = boldIndex; weight17 = boldIndex17
        default: weight13 = boldIndex; weight17 = heavyIndex17
        }
        let regular = weight.value >= 400 && weight.value < 500
        let scale13: Int? = scale == .small ? smallIndex : scale == .large ? largeIndex : nil
        let scale17: Int? = scale == .small ? smallIndex17 : scale == .large ? largeIndex17 : nil
        if pointSize == 13, !inverse13, full || weight13 != nil || regular {
            switch (weight13, scale13) {
            case (nil, nil) where regular: return entry(bodyIndex)
            case (let w?, nil) where weight.value < 800: return entry(w)
            case (nil, let s?) where regular: return entry(s)
            default: break
            }
        }
        if full, pointSize == 17 {
            switch (weight17, scale17) {
            case (let w?, nil): return entry(w)
            case (nil, let s?) where regular: return entry(s)
            default: break
            }
        }
        let sizes = full ? fullSizes : shortSizes
        let anchor = sizes.last(where: { $0.size <= pointSize }) ?? sizes[0]
        let base = entry(anchor.index)
        let factor = pointSize / anchor.size
        var width = base.width * factor, height = base.height * factor, descent = base.descent * factor
        // The ratios come from the measured size nearer the request: 13 pt below 15 pt, else 17 pt
        // (a full row), and from 17 pt for the weights 13 pt was not measured at.
        func apply(_ variant: Size, over reference: Size, at referenceSize: CGFloat, inverse: Bool = false) {
            guard reference.width > 0, reference.height > 0, variant.width > 0, variant.height > 0 else { return }
            let wr = variant.width / reference.width, hr = variant.height / reference.height
            width *= inverse ? 1 / wr : wr
            height *= inverse ? 1 / hr : hr
            // A short row keeps the rule its sizes were checked with: the step from the size below.
            descent += (variant.descent - reference.descent) * (full ? pointSize / referenceSize : factor) * (inverse ? -1 : 1)
        }
        let large = full && pointSize >= 15
        if !regular {
            if full, let weight17, large || weight13 == nil || weight.value >= 800 {
                apply(entry(weight17), over: entry(largeBodyIndex), at: 17)
            } else if let weight13 {
                apply(entry(weight13), over: entry(bodyIndex), at: 13, inverse: inverse13)
            }
        }
        if large, let scale17 {
            apply(entry(scale17), over: entry(largeBodyIndex), at: 17)
        } else if let scale13 {
            apply(entry(scale13), over: entry(bodyIndex), at: 13)
        }
        func half(_ v: CGFloat) -> CGFloat { (v * 2).rounded() / 2 }
        return Size(width: half(width), height: half(height), descent: half(descent))
    }
}
