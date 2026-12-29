// MapLibre's style layer classes, each property an expression stored under its MapLibre style
// JSON name, with a transition for each paint property.
@_exported import UIKit
#if os(WASI)
import WebCoreData
#endif

open class MLNCircleStyleLayer: MLNVectorStyleLayer, @unchecked Sendable {
    public override init(identifier: String, source: MLNSource) { super.init(identifier: identifier, source: source) }
    open override var styleType: String { "circle" }
    open var circleColor: NSExpression! { get { paintValue("circle-color") } set { setPaint("circle-color", newValue) } }
    open var circleColorTransition: MLNTransition { get { transition("circle-color") } set { setTransition("circle-color", newValue) } }
    open var circleRadius: NSExpression! { get { paintValue("circle-radius") } set { setPaint("circle-radius", newValue) } }
    open var circleRadiusTransition: MLNTransition { get { transition("circle-radius") } set { setTransition("circle-radius", newValue) } }
    open var circleOpacity: NSExpression! { get { paintValue("circle-opacity") } set { setPaint("circle-opacity", newValue) } }
    open var circleOpacityTransition: MLNTransition { get { transition("circle-opacity") } set { setTransition("circle-opacity", newValue) } }
    open var circleBlur: NSExpression! { get { paintValue("circle-blur") } set { setPaint("circle-blur", newValue) } }
    open var circleBlurTransition: MLNTransition { get { transition("circle-blur") } set { setTransition("circle-blur", newValue) } }
    open var circleStrokeColor: NSExpression! { get { paintValue("circle-stroke-color") } set { setPaint("circle-stroke-color", newValue) } }
    open var circleStrokeColorTransition: MLNTransition { get { transition("circle-stroke-color") } set { setTransition("circle-stroke-color", newValue) } }
    open var circleStrokeWidth: NSExpression! { get { paintValue("circle-stroke-width") } set { setPaint("circle-stroke-width", newValue) } }
    open var circleStrokeWidthTransition: MLNTransition { get { transition("circle-stroke-width") } set { setTransition("circle-stroke-width", newValue) } }
    open var circleStrokeOpacity: NSExpression! { get { paintValue("circle-stroke-opacity") } set { setPaint("circle-stroke-opacity", newValue) } }
    open var circleStrokeOpacityTransition: MLNTransition { get { transition("circle-stroke-opacity") } set { setTransition("circle-stroke-opacity", newValue) } }
    open var circleTranslation: NSExpression! { get { paintValue("circle-translate") } set { setPaint("circle-translate", newValue) } }
    open var circleTranslationTransition: MLNTransition { get { transition("circle-translate") } set { setTransition("circle-translate", newValue) } }
    open var circlePitchAlignment: NSExpression! { get { paintValue("circle-pitch-alignment") } set { setPaint("circle-pitch-alignment", newValue) } }
    open var circlePitchAlignmentTransition: MLNTransition { get { transition("circle-pitch-alignment") } set { setTransition("circle-pitch-alignment", newValue) } }
    open var circleScaleAlignment: NSExpression! { get { paintValue("circle-pitch-scale") } set { setPaint("circle-pitch-scale", newValue) } }
    open var circleScaleAlignmentTransition: MLNTransition { get { transition("circle-pitch-scale") } set { setTransition("circle-pitch-scale", newValue) } }
    open var circleSortKey: NSExpression! { get { layoutValue("circle-sort-key") } set { setLayout("circle-sort-key", newValue) } }
}

open class MLNLineStyleLayer: MLNVectorStyleLayer, @unchecked Sendable {
    public override init(identifier: String, source: MLNSource) { super.init(identifier: identifier, source: source) }
    open override var styleType: String { "line" }
    open var lineColor: NSExpression! { get { paintValue("line-color") } set { setPaint("line-color", newValue) } }
    open var lineColorTransition: MLNTransition { get { transition("line-color") } set { setTransition("line-color", newValue) } }
    open var lineWidth: NSExpression! { get { paintValue("line-width") } set { setPaint("line-width", newValue) } }
    open var lineWidthTransition: MLNTransition { get { transition("line-width") } set { setTransition("line-width", newValue) } }
    open var lineOpacity: NSExpression! { get { paintValue("line-opacity") } set { setPaint("line-opacity", newValue) } }
    open var lineOpacityTransition: MLNTransition { get { transition("line-opacity") } set { setTransition("line-opacity", newValue) } }
    open var lineBlur: NSExpression! { get { paintValue("line-blur") } set { setPaint("line-blur", newValue) } }
    open var lineBlurTransition: MLNTransition { get { transition("line-blur") } set { setTransition("line-blur", newValue) } }
    open var lineDashPattern: NSExpression! { get { paintValue("line-dasharray") } set { setPaint("line-dasharray", newValue) } }
    open var lineDashPatternTransition: MLNTransition { get { transition("line-dasharray") } set { setTransition("line-dasharray", newValue) } }
    open var lineGapWidth: NSExpression! { get { paintValue("line-gap-width") } set { setPaint("line-gap-width", newValue) } }
    open var lineGapWidthTransition: MLNTransition { get { transition("line-gap-width") } set { setTransition("line-gap-width", newValue) } }
    open var lineOffset: NSExpression! { get { paintValue("line-offset") } set { setPaint("line-offset", newValue) } }
    open var lineOffsetTransition: MLNTransition { get { transition("line-offset") } set { setTransition("line-offset", newValue) } }
    open var lineGradient: NSExpression! { get { paintValue("line-gradient") } set { setPaint("line-gradient", newValue) } }
    open var lineGradientTransition: MLNTransition { get { transition("line-gradient") } set { setTransition("line-gradient", newValue) } }
    open var lineTranslation: NSExpression! { get { paintValue("line-translate") } set { setPaint("line-translate", newValue) } }
    open var lineTranslationTransition: MLNTransition { get { transition("line-translate") } set { setTransition("line-translate", newValue) } }
    open var linePattern: NSExpression! { get { paintValue("line-pattern") } set { setPaint("line-pattern", newValue) } }
    open var linePatternTransition: MLNTransition { get { transition("line-pattern") } set { setTransition("line-pattern", newValue) } }
    open var lineCap: NSExpression! { get { layoutValue("line-cap") } set { setLayout("line-cap", newValue) } }
    open var lineJoin: NSExpression! { get { layoutValue("line-join") } set { setLayout("line-join", newValue) } }
    open var lineMiterLimit: NSExpression! { get { layoutValue("line-miter-limit") } set { setLayout("line-miter-limit", newValue) } }
    open var lineRoundLimit: NSExpression! { get { layoutValue("line-round-limit") } set { setLayout("line-round-limit", newValue) } }
    open var lineSortKey: NSExpression! { get { layoutValue("line-sort-key") } set { setLayout("line-sort-key", newValue) } }
}

open class MLNFillStyleLayer: MLNVectorStyleLayer, @unchecked Sendable {
    public override init(identifier: String, source: MLNSource) { super.init(identifier: identifier, source: source) }
    open override var styleType: String { "fill" }
    open var fillColor: NSExpression! { get { paintValue("fill-color") } set { setPaint("fill-color", newValue) } }
    open var fillColorTransition: MLNTransition { get { transition("fill-color") } set { setTransition("fill-color", newValue) } }
    open var fillOpacity: NSExpression! { get { paintValue("fill-opacity") } set { setPaint("fill-opacity", newValue) } }
    open var fillOpacityTransition: MLNTransition { get { transition("fill-opacity") } set { setTransition("fill-opacity", newValue) } }
    open var fillOutlineColor: NSExpression! { get { paintValue("fill-outline-color") } set { setPaint("fill-outline-color", newValue) } }
    open var fillOutlineColorTransition: MLNTransition { get { transition("fill-outline-color") } set { setTransition("fill-outline-color", newValue) } }
    open var fillAntialiased: NSExpression! { get { paintValue("fill-antialias") } set { setPaint("fill-antialias", newValue) } }
    open var fillAntialiasedTransition: MLNTransition { get { transition("fill-antialias") } set { setTransition("fill-antialias", newValue) } }
    open var fillPattern: NSExpression! { get { paintValue("fill-pattern") } set { setPaint("fill-pattern", newValue) } }
    open var fillPatternTransition: MLNTransition { get { transition("fill-pattern") } set { setTransition("fill-pattern", newValue) } }
    open var fillTranslation: NSExpression! { get { paintValue("fill-translate") } set { setPaint("fill-translate", newValue) } }
    open var fillTranslationTransition: MLNTransition { get { transition("fill-translate") } set { setTransition("fill-translate", newValue) } }
    open var fillSortKey: NSExpression! { get { layoutValue("fill-sort-key") } set { setLayout("fill-sort-key", newValue) } }
}

open class MLNFillExtrusionStyleLayer: MLNVectorStyleLayer, @unchecked Sendable {
    public override init(identifier: String, source: MLNSource) { super.init(identifier: identifier, source: source) }
    open override var styleType: String { "fill-extrusion" }
    open var fillExtrusionColor: NSExpression! { get { paintValue("fill-extrusion-color") } set { setPaint("fill-extrusion-color", newValue) } }
    open var fillExtrusionColorTransition: MLNTransition { get { transition("fill-extrusion-color") } set { setTransition("fill-extrusion-color", newValue) } }
    open var fillExtrusionHeight: NSExpression! { get { paintValue("fill-extrusion-height") } set { setPaint("fill-extrusion-height", newValue) } }
    open var fillExtrusionHeightTransition: MLNTransition { get { transition("fill-extrusion-height") } set { setTransition("fill-extrusion-height", newValue) } }
    open var fillExtrusionBase: NSExpression! { get { paintValue("fill-extrusion-base") } set { setPaint("fill-extrusion-base", newValue) } }
    open var fillExtrusionBaseTransition: MLNTransition { get { transition("fill-extrusion-base") } set { setTransition("fill-extrusion-base", newValue) } }
    open var fillExtrusionOpacity: NSExpression! { get { paintValue("fill-extrusion-opacity") } set { setPaint("fill-extrusion-opacity", newValue) } }
    open var fillExtrusionOpacityTransition: MLNTransition { get { transition("fill-extrusion-opacity") } set { setTransition("fill-extrusion-opacity", newValue) } }
    open var fillExtrusionPattern: NSExpression! { get { paintValue("fill-extrusion-pattern") } set { setPaint("fill-extrusion-pattern", newValue) } }
    open var fillExtrusionPatternTransition: MLNTransition { get { transition("fill-extrusion-pattern") } set { setTransition("fill-extrusion-pattern", newValue) } }
}

open class MLNHeatmapStyleLayer: MLNVectorStyleLayer, @unchecked Sendable {
    public override init(identifier: String, source: MLNSource) { super.init(identifier: identifier, source: source) }
    open override var styleType: String { "heatmap" }
    open var heatmapColor: NSExpression! { get { paintValue("heatmap-color") } set { setPaint("heatmap-color", newValue) } }
    open var heatmapColorTransition: MLNTransition { get { transition("heatmap-color") } set { setTransition("heatmap-color", newValue) } }
    open var heatmapIntensity: NSExpression! { get { paintValue("heatmap-intensity") } set { setPaint("heatmap-intensity", newValue) } }
    open var heatmapIntensityTransition: MLNTransition { get { transition("heatmap-intensity") } set { setTransition("heatmap-intensity", newValue) } }
    open var heatmapOpacity: NSExpression! { get { paintValue("heatmap-opacity") } set { setPaint("heatmap-opacity", newValue) } }
    open var heatmapOpacityTransition: MLNTransition { get { transition("heatmap-opacity") } set { setTransition("heatmap-opacity", newValue) } }
    open var heatmapRadius: NSExpression! { get { paintValue("heatmap-radius") } set { setPaint("heatmap-radius", newValue) } }
    open var heatmapRadiusTransition: MLNTransition { get { transition("heatmap-radius") } set { setTransition("heatmap-radius", newValue) } }
    open var heatmapWeight: NSExpression! { get { paintValue("heatmap-weight") } set { setPaint("heatmap-weight", newValue) } }
    open var heatmapWeightTransition: MLNTransition { get { transition("heatmap-weight") } set { setTransition("heatmap-weight", newValue) } }
}

open class MLNSymbolStyleLayer: MLNVectorStyleLayer, @unchecked Sendable {
    public override init(identifier: String, source: MLNSource) { super.init(identifier: identifier, source: source) }
    open override var styleType: String { "symbol" }
    open var iconImageName: NSExpression! { get { layoutValue("icon-image") } set { setLayout("icon-image", newValue) } }
    open var iconScale: NSExpression! { get { layoutValue("icon-size") } set { setLayout("icon-size", newValue) } }
    open var iconAllowsOverlap: NSExpression! { get { layoutValue("icon-allow-overlap") } set { setLayout("icon-allow-overlap", newValue) } }
    open var iconIgnoresPlacement: NSExpression! { get { layoutValue("icon-ignore-placement") } set { setLayout("icon-ignore-placement", newValue) } }
    open var iconAnchor: NSExpression! { get { layoutValue("icon-anchor") } set { setLayout("icon-anchor", newValue) } }
    open var iconOffset: NSExpression! { get { layoutValue("icon-offset") } set { setLayout("icon-offset", newValue) } }
    open var iconRotation: NSExpression! { get { layoutValue("icon-rotate") } set { setLayout("icon-rotate", newValue) } }
    open var iconRotationAlignment: NSExpression! { get { layoutValue("icon-rotation-alignment") } set { setLayout("icon-rotation-alignment", newValue) } }
    open var iconPitchAlignment: NSExpression! { get { layoutValue("icon-pitch-alignment") } set { setLayout("icon-pitch-alignment", newValue) } }
    open var iconPadding: NSExpression! { get { layoutValue("icon-padding") } set { setLayout("icon-padding", newValue) } }
    open var iconOptional: NSExpression! { get { layoutValue("icon-optional") } set { setLayout("icon-optional", newValue) } }
    open var iconTextFit: NSExpression! { get { layoutValue("icon-text-fit") } set { setLayout("icon-text-fit", newValue) } }
    open var iconOpacity: NSExpression! { get { paintValue("icon-opacity") } set { setPaint("icon-opacity", newValue) } }
    open var iconOpacityTransition: MLNTransition { get { transition("icon-opacity") } set { setTransition("icon-opacity", newValue) } }
    open var iconColor: NSExpression! { get { paintValue("icon-color") } set { setPaint("icon-color", newValue) } }
    open var iconColorTransition: MLNTransition { get { transition("icon-color") } set { setTransition("icon-color", newValue) } }
    open var iconHaloColor: NSExpression! { get { paintValue("icon-halo-color") } set { setPaint("icon-halo-color", newValue) } }
    open var iconHaloColorTransition: MLNTransition { get { transition("icon-halo-color") } set { setTransition("icon-halo-color", newValue) } }
    open var iconHaloWidth: NSExpression! { get { paintValue("icon-halo-width") } set { setPaint("icon-halo-width", newValue) } }
    open var iconHaloWidthTransition: MLNTransition { get { transition("icon-halo-width") } set { setTransition("icon-halo-width", newValue) } }
    open var iconHaloBlur: NSExpression! { get { paintValue("icon-halo-blur") } set { setPaint("icon-halo-blur", newValue) } }
    open var iconHaloBlurTransition: MLNTransition { get { transition("icon-halo-blur") } set { setTransition("icon-halo-blur", newValue) } }
    open var iconTranslation: NSExpression! { get { paintValue("icon-translate") } set { setPaint("icon-translate", newValue) } }
    open var iconTranslationTransition: MLNTransition { get { transition("icon-translate") } set { setTransition("icon-translate", newValue) } }
    open var text: NSExpression! { get { layoutValue("text-field") } set { setLayout("text-field", newValue) } }
    open var textFontNames: NSExpression! { get { layoutValue("text-font") } set { setLayout("text-font", newValue) } }
    open var textFontSize: NSExpression! { get { layoutValue("text-size") } set { setLayout("text-size", newValue) } }
    open var textAnchor: NSExpression! { get { layoutValue("text-anchor") } set { setLayout("text-anchor", newValue) } }
    open var textOffset: NSExpression! { get { layoutValue("text-offset") } set { setLayout("text-offset", newValue) } }
    open var textAllowsOverlap: NSExpression! { get { layoutValue("text-allow-overlap") } set { setLayout("text-allow-overlap", newValue) } }
    open var textIgnoresPlacement: NSExpression! { get { layoutValue("text-ignore-placement") } set { setLayout("text-ignore-placement", newValue) } }
    open var textJustification: NSExpression! { get { layoutValue("text-justify") } set { setLayout("text-justify", newValue) } }
    open var textLetterSpacing: NSExpression! { get { layoutValue("text-letter-spacing") } set { setLayout("text-letter-spacing", newValue) } }
    open var textLineHeight: NSExpression! { get { layoutValue("text-line-height") } set { setLayout("text-line-height", newValue) } }
    open var maximumTextWidth: NSExpression! { get { layoutValue("text-max-width") } set { setLayout("text-max-width", newValue) } }
    open var maximumTextAngle: NSExpression! { get { layoutValue("text-max-angle") } set { setLayout("text-max-angle", newValue) } }
    open var textOptional: NSExpression! { get { layoutValue("text-optional") } set { setLayout("text-optional", newValue) } }
    open var textPadding: NSExpression! { get { layoutValue("text-padding") } set { setLayout("text-padding", newValue) } }
    open var textRotation: NSExpression! { get { layoutValue("text-rotate") } set { setLayout("text-rotate", newValue) } }
    open var textTransform: NSExpression! { get { layoutValue("text-transform") } set { setLayout("text-transform", newValue) } }
    open var textVariableAnchor: NSExpression! { get { layoutValue("text-variable-anchor") } set { setLayout("text-variable-anchor", newValue) } }
    open var textRadialOffset: NSExpression! { get { layoutValue("text-radial-offset") } set { setLayout("text-radial-offset", newValue) } }
    open var textRotationAlignment: NSExpression! { get { layoutValue("text-rotation-alignment") } set { setLayout("text-rotation-alignment", newValue) } }
    open var textPitchAlignment: NSExpression! { get { layoutValue("text-pitch-alignment") } set { setLayout("text-pitch-alignment", newValue) } }
    open var textColor: NSExpression! { get { paintValue("text-color") } set { setPaint("text-color", newValue) } }
    open var textColorTransition: MLNTransition { get { transition("text-color") } set { setTransition("text-color", newValue) } }
    open var textOpacity: NSExpression! { get { paintValue("text-opacity") } set { setPaint("text-opacity", newValue) } }
    open var textOpacityTransition: MLNTransition { get { transition("text-opacity") } set { setTransition("text-opacity", newValue) } }
    open var textHaloColor: NSExpression! { get { paintValue("text-halo-color") } set { setPaint("text-halo-color", newValue) } }
    open var textHaloColorTransition: MLNTransition { get { transition("text-halo-color") } set { setTransition("text-halo-color", newValue) } }
    open var textHaloWidth: NSExpression! { get { paintValue("text-halo-width") } set { setPaint("text-halo-width", newValue) } }
    open var textHaloWidthTransition: MLNTransition { get { transition("text-halo-width") } set { setTransition("text-halo-width", newValue) } }
    open var textHaloBlur: NSExpression! { get { paintValue("text-halo-blur") } set { setPaint("text-halo-blur", newValue) } }
    open var textHaloBlurTransition: MLNTransition { get { transition("text-halo-blur") } set { setTransition("text-halo-blur", newValue) } }
    open var textTranslation: NSExpression! { get { paintValue("text-translate") } set { setPaint("text-translate", newValue) } }
    open var textTranslationTransition: MLNTransition { get { transition("text-translate") } set { setTransition("text-translate", newValue) } }
    open var symbolPlacement: NSExpression! { get { layoutValue("symbol-placement") } set { setLayout("symbol-placement", newValue) } }
    open var symbolSpacing: NSExpression! { get { layoutValue("symbol-spacing") } set { setLayout("symbol-spacing", newValue) } }
    open var symbolSortKey: NSExpression! { get { layoutValue("symbol-sort-key") } set { setLayout("symbol-sort-key", newValue) } }
    open var symbolZOrder: NSExpression! { get { layoutValue("symbol-z-order") } set { setLayout("symbol-z-order", newValue) } }
    open var symbolAvoidsEdges: NSExpression! { get { layoutValue("symbol-avoid-edges") } set { setLayout("symbol-avoid-edges", newValue) } }
}

open class MLNRasterStyleLayer: MLNForegroundStyleLayer, @unchecked Sendable {
    public override init(identifier: String, source: MLNSource) { super.init(identifier: identifier, source: source) }
    open override var styleType: String { "raster" }
    open var rasterOpacity: NSExpression! { get { paintValue("raster-opacity") } set { setPaint("raster-opacity", newValue) } }
    open var rasterOpacityTransition: MLNTransition { get { transition("raster-opacity") } set { setTransition("raster-opacity", newValue) } }
    open var rasterHueRotation: NSExpression! { get { paintValue("raster-hue-rotate") } set { setPaint("raster-hue-rotate", newValue) } }
    open var rasterHueRotationTransition: MLNTransition { get { transition("raster-hue-rotate") } set { setTransition("raster-hue-rotate", newValue) } }
    open var minimumRasterBrightness: NSExpression! { get { paintValue("raster-brightness-min") } set { setPaint("raster-brightness-min", newValue) } }
    open var minimumRasterBrightnessTransition: MLNTransition { get { transition("raster-brightness-min") } set { setTransition("raster-brightness-min", newValue) } }
    open var maximumRasterBrightness: NSExpression! { get { paintValue("raster-brightness-max") } set { setPaint("raster-brightness-max", newValue) } }
    open var maximumRasterBrightnessTransition: MLNTransition { get { transition("raster-brightness-max") } set { setTransition("raster-brightness-max", newValue) } }
    open var rasterContrast: NSExpression! { get { paintValue("raster-contrast") } set { setPaint("raster-contrast", newValue) } }
    open var rasterContrastTransition: MLNTransition { get { transition("raster-contrast") } set { setTransition("raster-contrast", newValue) } }
    open var rasterSaturation: NSExpression! { get { paintValue("raster-saturation") } set { setPaint("raster-saturation", newValue) } }
    open var rasterSaturationTransition: MLNTransition { get { transition("raster-saturation") } set { setTransition("raster-saturation", newValue) } }
    open var rasterFadeDuration: NSExpression! { get { paintValue("raster-fade-duration") } set { setPaint("raster-fade-duration", newValue) } }
    open var rasterFadeDurationTransition: MLNTransition { get { transition("raster-fade-duration") } set { setTransition("raster-fade-duration", newValue) } }
    open var rasterResamplingMode: NSExpression! { get { paintValue("raster-resampling") } set { setPaint("raster-resampling", newValue) } }
    open var rasterResamplingModeTransition: MLNTransition { get { transition("raster-resampling") } set { setTransition("raster-resampling", newValue) } }
}

open class MLNHillshadeStyleLayer: MLNForegroundStyleLayer, @unchecked Sendable {
    public override init(identifier: String, source: MLNSource) { super.init(identifier: identifier, source: source) }
    open override var styleType: String { "hillshade" }
    open var hillshadeAccentColor: NSExpression! { get { paintValue("hillshade-accent-color") } set { setPaint("hillshade-accent-color", newValue) } }
    open var hillshadeAccentColorTransition: MLNTransition { get { transition("hillshade-accent-color") } set { setTransition("hillshade-accent-color", newValue) } }
    open var hillshadeExaggeration: NSExpression! { get { paintValue("hillshade-exaggeration") } set { setPaint("hillshade-exaggeration", newValue) } }
    open var hillshadeExaggerationTransition: MLNTransition { get { transition("hillshade-exaggeration") } set { setTransition("hillshade-exaggeration", newValue) } }
    open var hillshadeHighlightColor: NSExpression! { get { paintValue("hillshade-highlight-color") } set { setPaint("hillshade-highlight-color", newValue) } }
    open var hillshadeHighlightColorTransition: MLNTransition { get { transition("hillshade-highlight-color") } set { setTransition("hillshade-highlight-color", newValue) } }
    open var hillshadeShadowColor: NSExpression! { get { paintValue("hillshade-shadow-color") } set { setPaint("hillshade-shadow-color", newValue) } }
    open var hillshadeShadowColorTransition: MLNTransition { get { transition("hillshade-shadow-color") } set { setTransition("hillshade-shadow-color", newValue) } }
}

open class MLNBackgroundStyleLayer: MLNStyleLayer, @unchecked Sendable {
    public override init(identifier: String) { super.init(identifier: identifier) }
    open override var styleType: String { "background" }
    open var backgroundColor: NSExpression! { get { paintValue("background-color") } set { setPaint("background-color", newValue) } }
    open var backgroundColorTransition: MLNTransition { get { transition("background-color") } set { setTransition("background-color", newValue) } }
    open var backgroundOpacity: NSExpression! { get { paintValue("background-opacity") } set { setPaint("background-opacity", newValue) } }
    open var backgroundOpacityTransition: MLNTransition { get { transition("background-opacity") } set { setTransition("background-opacity", newValue) } }
    open var backgroundPattern: NSExpression! { get { paintValue("background-pattern") } set { setPaint("background-pattern", newValue) } }
    open var backgroundPatternTransition: MLNTransition { get { transition("background-pattern") } set { setTransition("background-pattern", newValue) } }
}
