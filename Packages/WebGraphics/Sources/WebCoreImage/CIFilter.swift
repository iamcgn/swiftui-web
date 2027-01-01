// Filters by name, Docs/elements/CoreImage.md. A filter holds its inputs by key, as Apple's
// does, and its output image is the input's recipe with one more step. The built-in filters
// here are the ones a display list can draw: colour matrices (colour controls, exposure,
// colour matrix, invert, monochrome effects, sepia), Gaussian blur, source-over and blend-mode
// composites, constant colours, QR codes and Code 128 barcodes (CIBarcodes.swift), affine transforms and crops, and the photo filters
// in CIFilterEffects.swift. Any other name gives nil.

#if !canImport(CoreGraphics) || os(WASI)
import WebFoundation
import WebGraphics

public let kCIInputImageKey = "inputImage"
public let kCIInputBackgroundImageKey = "inputBackgroundImage"
public let kCIInputColorKey = "inputColor"
public let kCIInputBrightnessKey = "inputBrightness"
public let kCIInputContrastKey = "inputContrast"
public let kCIInputSaturationKey = "inputSaturation"
public let kCIInputEVKey = "inputEV"
public let kCIInputRadiusKey = "inputRadius"
public let kCIInputIntensityKey = "inputIntensity"
public let kCIInputTransformKey = "inputTransform"
public let kCIInputExtentKey = "inputExtent"
public let kCIInputAngleKey = "inputAngle"
public let kCIInputCenterKey = "inputCenter"
public let kCIInputScaleKey = "inputScale"
public let kCIInputAmountKey = "inputAmount"
public let kCIInputBiasVectorKey = "inputBiasVector"
public let kCIInputAspectRatioKey = "inputAspectRatio"
public let kCIInputWidthKey = "inputWidth"
public let kCIInputSharpnessKey = "inputSharpness"
public let kCIOutputImageKey = "outputImage"
public let kCICategoryBuiltIn = "CICategoryBuiltIn"
public let kCICategoryColorAdjustment = "CICategoryColorAdjustment"
public let kCICategoryColorEffect = "CICategoryColorEffect"
public let kCICategoryBlur = "CICategoryBlur"
public let kCICategoryCompositeOperation = "CICategoryCompositeOperation"
public let kCICategoryGenerator = "CICategoryGenerator"
public let kCICategoryGeometryAdjustment = "CICategoryGeometryAdjustment"

/// An image filter: inputs set by key, and the image they make.
open class CIFilter: CustomStringConvertible, NSCopying {
    struct Kind {
        let category: String
        let defaults: [String: Any]
        let make: (CIFilter) -> CIImage?
    }

    /// The filter's name ("CIColorControls").
    open var name: String
    private let kind: Kind?
    private var inputs: [String: Any] = [:]

    /// A built-in filter with its default inputs; nil for a name this module does not know.
    public init?(name: String) {
        guard let kind = CIFilter.kinds[name] else { return nil }
        self.name = name
        self.kind = kind
        inputs = kind.defaults
    }

    public convenience init?(name: String, parameters params: [String: Any]?) {
        self.init(name: name)
        for (key, value) in params ?? [:] { setValue(value, forKey: key) }
    }

    public convenience init?(name: String, withInputParameters params: [String: Any]?) {
        self.init(name: name, parameters: params)
    }

    /// A filter for a subclass to make its own output image.
    public init() {
        name = "CIFilter"
        kind = nil
    }

    private init(name: String, kind: Kind?, inputs: [String: Any]) {
        self.name = name
        self.kind = kind
        self.inputs = inputs
    }

    /// A filter with the same name and inputs, which can change without changing this one
    /// (Nuke applies a copy of a shared filter for each image). A subclass's copy is the
    /// filter itself unless it overrides this: Swift can make an instance of an arbitrary
    /// subclass only through a required initializer, which every app's subclass would then
    /// have to declare.
    open func copy(with zone: NSZone? = nil) -> Any {
        guard kind != nil else { return self }
        return CIFilter(name: name, kind: kind, inputs: inputs)
    }

    /// `copy(with: nil)`, as `NSObject` gives it on Apple platforms.
    open func copy() -> Any { copy(with: nil) }

    open var inputKeys: [String] { inputs.keys.sorted() }
    open var outputKeys: [String] { [kCIOutputImageKey] }
    open var attributes: [String: Any] { ["CIAttributeFilterName": name, "CIAttributeFilterCategories": [kind?.category ?? kCICategoryBuiltIn]] }

    open func setValue(_ value: Any?, forKey key: String) {
        if key == "name", let value = value as? String { name = value; return }
        inputs[key] = value
    }

    open func value(forKey key: String) -> Any? {
        if key == kCIOutputImageKey { return outputImage }
        if key == "name" { return name }
        return inputs[key]
    }

    open func setValuesForKeys(_ keyedValues: [String: Any]) {
        for (key, value) in keyedValues { setValue(value, forKey: key) }
    }

    /// Puts every input back to its default.
    open func setDefaults() { inputs = kind?.defaults ?? [:] }

    /// The filtered image; nil when a required input is missing.
    open var outputImage: CIImage? { kind?.make(self) }

    open var description: String { "<CIFilter \(name)>" }

    public static func filterNames(inCategory category: String?) -> [String] {
        kinds.filter { category == nil || category == kCICategoryBuiltIn || $0.value.category == category }.keys.sorted()
    }

    public static func filterNames(inCategories categories: [String]?) -> [String] {
        guard let categories, !categories.isEmpty else { return filterNames(inCategory: nil) }
        return categories.flatMap { filterNames(inCategory: $0) }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
    }

    // MARK: Reading inputs

    func image(_ key: String) -> CIImage? { inputs[key] as? CIImage }

    func number(_ key: String) -> Double {
        switch inputs[key] {
        case let v as Double: return v
        case let v as Float: return Double(v)
        case let v as Int: return Double(v)
        #if !os(WASI) || canImport(ObjectiveC)
        case let v as CGFloat: return Double(v)
        #endif
        case let v as NSNumber: return v.doubleValue
        default: return 0
        }
    }

    func color(_ key: String) -> CIColor { inputs[key] as? CIColor ?? .black }

    func vector(_ key: String) -> CIVector? { inputs[key] as? CIVector }

    /// A point input, given as a CIVector (as Core Image keeps it) or a CGPoint.
    func point(_ key: String) -> CGPoint {
        if let point = inputs[key] as? CGPoint { return point }
        return vector(key).map { CGPoint(x: $0.x, y: $0.y) } ?? .zero
    }

    // MARK: The built-ins

    private static func matrix(_ defaults: [String: Any] = [:], category: String = kCICategoryColorAdjustment,
                               _ m: @escaping (CIFilter) -> ColorMatrix) -> Kind {
        Kind(category: category, defaults: defaults) { f in
            f.image(kCIInputImageKey).map { CIImage(.matrix(m(f), $0.recipe)) }
        }
    }

    /// CILinearGradient and CISmoothLinearGradient: white at (0, 0) to black at (200, 200) by default.
    private static func gradient(smooth: Bool) -> Kind {
        Kind(category: kCICategoryGenerator, defaults: [
            "inputPoint0": CIVector(x: 0, y: 0), "inputPoint1": CIVector(x: 200, y: 200),
            "inputColor0": CIColor.white, "inputColor1": CIColor.black,
        ]) { f in
            CIImage(.linearGradient(f.point("inputPoint0"), f.point("inputPoint1"), f.color("inputColor0").rgba,
                                    f.color("inputColor1").rgba, smooth: smooth))
        }
    }

    /// CICheckerboardGenerator and CIStripesGenerator: 80-pixel white and black cells from
    /// (150, 150) by default; the sharpness is kept, and every edge is drawn sharp.
    private static func pattern(stripes: Bool) -> Kind {
        Kind(category: kCICategoryGenerator, defaults: [
            kCIInputCenterKey: CIVector(x: 150, y: 150), "inputColor0": CIColor.white, "inputColor1": CIColor.black,
            kCIInputWidthKey: 80.0, kCIInputSharpnessKey: 1.0,
        ]) { f in
            CIImage(.pattern(f.point(kCIInputCenterKey), f.color("inputColor0").rgba, f.color("inputColor1").rgba,
                             CGFloat(f.number(kCIInputWidthKey)), stripes: stripes))
        }
    }

    private static func blend(_ mode: BlendMode) -> Kind {
        Kind(category: kCICategoryCompositeOperation, defaults: [:]) { f in
            guard let top = f.image(kCIInputImageKey), let bottom = f.image(kCIInputBackgroundImageKey) else { return nil }
            return CIImage(.blend(mode, top.recipe, bottom.recipe))
        }
    }

    nonisolated(unsafe) static let kinds: [String: Kind] = {
        var k: [String: Kind] = [
            "CIConstantColorGenerator": Kind(category: kCICategoryGenerator, defaults: [kCIInputColorKey: CIColor.black]) { f in
                CIImage(color: f.color(kCIInputColorKey))
            },
            "CIQRCodeGenerator": Kind(category: kCICategoryGenerator, defaults: ["inputCorrectionLevel": "M"]) { f in
                // One pixel a module, black on white, with a one-module margin, as Core Image draws it.
                guard let message = f.inputs["inputMessage"] as? Data else { return nil }
                let level = QRCode.Level(letter: f.inputs["inputCorrectionLevel"] as? String ?? "M") ?? .medium
                guard let symbol = QRCode.encode([UInt8](message), level: level) else { return nil }
                let side = symbol.size + 2
                var pixels = [UInt8](repeating: 255, count: side * side * 4)
                for (y, row) in symbol.modules.enumerated() {
                    for (x, dark) in row.enumerated() where dark {
                        let i = ((y + 1) * side + x + 1) * 4
                        pixels[i] = 0
                        pixels[i + 1] = 0
                        pixels[i + 2] = 0
                    }
                }
                return CIImage(cgImage: CGImage(_content: .bitmap(DisplayBitmap(width: side, height: side, pixels: pixels))))
            },
            "CISourceOverCompositing": Kind(category: kCICategoryCompositeOperation, defaults: [:]) { f in
                guard let top = f.image(kCIInputImageKey), let bottom = f.image(kCIInputBackgroundImageKey) else { return nil }
                return top.composited(over: bottom)
            },
            "CIColorControls": matrix([kCIInputSaturationKey: 1.0, kCIInputBrightnessKey: 0.0, kCIInputContrastKey: 1.0]) { f in
                // Saturation, then brightness, then contrast; a step at its neutral value is left out.
                let (s, b, c) = (f.number(kCIInputSaturationKey), f.number(kCIInputBrightnessKey), f.number(kCIInputContrastKey))
                var m = ColorMatrix.identity
                if s != 1 { m = m.then(.saturation(s)) }
                if b != 0 { m = m.then(.brightness(b)) }
                if c != 1 { m = m.then(.contrast(c)) }
                return m
            },
            "CIExposureAdjust": matrix([kCIInputEVKey: 0.0]) { f in
                let ev = f.number(kCIInputEVKey)
                // Whole stops exactly (wasm's own pow is a series), others through _pow.
                let s = ev == ev.rounded() && abs(ev) < 1000 ? Double(sign: .plus, exponent: Int(ev), significand: 1) : _pow(2, ev)
                return ColorMatrix([s, 0, 0, 0, 0, 0, s, 0, 0, 0, 0, 0, s, 0, 0, 0, 0, 0, 1, 0])
            },
            "CIColorMatrix": matrix() { f in
                let unit: [[CGFloat]] = [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]]
                let keys = ["inputRVector", "inputGVector", "inputBVector", "inputAVector"]
                let bias = f.vector(kCIInputBiasVectorKey)
                var values: [Double] = []
                for (row, key) in keys.enumerated() {
                    let v = f.vector(key)?.values ?? unit[row]
                    values += (0..<4).map { Double($0 < v.count ? v[$0] : 0) } + [Double(bias?.value(at: row) ?? 0)]
                }
                return ColorMatrix(values)
            },
            "CIColorInvert": matrix(category: kCICategoryColorEffect) { _ in .invert },
            "CIPhotoEffectMono": matrix(category: kCICategoryColorEffect) { _ in .saturation(0) },
            "CIPhotoEffectNoir": matrix(category: kCICategoryColorEffect) { _ in .saturation(0).then(.contrast(1.3)) },
            "CIPhotoEffectTonal": matrix(category: kCICategoryColorEffect) { _ in .saturation(0).then(.contrast(0.9)) },
            "CISepiaTone": matrix([kCIInputIntensityKey: 1.0], category: kCICategoryColorEffect) { f in
                let i = max(0, min(1, f.number(kCIInputIntensityKey)))
                let sepia: [Double] = [0.393, 0.769, 0.189, 0.349, 0.686, 0.168, 0.272, 0.534, 0.131]
                var values: [Double] = []
                for row in 0..<3 {
                    for col in 0..<3 { values.append((row == col ? 1 - i : 0) + i * sepia[row * 3 + col]) }
                    values += [0, 0]
                }
                return ColorMatrix(values + [0, 0, 0, 1, 0])
            },
            "CIGaussianBlur": Kind(category: kCICategoryBlur, defaults: [kCIInputRadiusKey: 10.0]) { f in
                f.image(kCIInputImageKey).map { $0.applyingGaussianBlur(sigma: f.number(kCIInputRadiusKey)) }
            },
            "CIAffineTransform": Kind(category: kCICategoryGeometryAdjustment, defaults: [:]) { f in
                guard let input = f.image(kCIInputImageKey) else { return nil }
                let t = f.inputs[kCIInputTransformKey] as? CGAffineTransform ?? f.vector(kCIInputTransformKey)?.cgAffineTransformValue ?? .identity
                return input.transformed(by: t)
            },
            "CICrop": Kind(category: kCICategoryGeometryAdjustment, defaults: [:]) { f in
                guard let input = f.image(kCIInputImageKey) else { return nil }
                return f.vector("inputRectangle").map { input.cropped(to: $0.cgRectValue) } ?? input
            },
            // Scaled by inputScale, and horizontally by inputAspectRatio too, about the origin
            // (the painters resample; Lanczos's own kernel is not run).
            "CILanczosScaleTransform": Kind(category: kCICategoryGeometryAdjustment, defaults: [kCIInputScaleKey: 1.0, kCIInputAspectRatioKey: 1.0]) { f in
                guard let input = f.image(kCIInputImageKey) else { return nil }
                let scale = f.number(kCIInputScaleKey), aspect = f.number(kCIInputAspectRatioKey)
                return input.transformed(by: CGAffineTransform(scaleX: CGFloat(scale * aspect), y: CGFloat(scale)))
            },
            "CILinearGradient": gradient(smooth: false),
            "CISmoothLinearGradient": gradient(smooth: true),
            "CIRadialGradient": Kind(category: kCICategoryGenerator, defaults: [
                kCIInputCenterKey: CIVector(x: 150, y: 150), "inputRadius0": 5.0, "inputRadius1": 100.0,
                "inputColor0": CIColor.white, "inputColor1": CIColor.black,
            ]) { f in
                CIImage(.radialGradient(f.point(kCIInputCenterKey), CGFloat(f.number("inputRadius0")), CGFloat(f.number("inputRadius1")),
                                        f.color("inputColor0").rgba, f.color("inputColor1").rgba))
            },
            "CICheckerboardGenerator": pattern(stripes: false),
            "CIStripesGenerator": pattern(stripes: true),
        ]
        let modes: [String: BlendMode] = [
            "CIMultiplyCompositing": .multiply, "CIMultiplyBlendMode": .multiply, "CIScreenBlendMode": .screen,
            "CIOverlayBlendMode": .overlay, "CIDarkenBlendMode": .darken, "CILightenBlendMode": .lighten,
            "CIColorDodgeBlendMode": .colorDodge, "CIColorBurnBlendMode": .colorBurn, "CISoftLightBlendMode": .softLight,
            "CIHardLightBlendMode": .hardLight, "CIDifferenceBlendMode": .difference, "CIExclusionBlendMode": .exclusion,
            "CIHueBlendMode": .hue, "CISaturationBlendMode": .saturation, "CIColorBlendMode": .color,
            "CILuminosityBlendMode": .luminosity, "CISourceAtopCompositing": .sourceAtop,
        ]
        for (name, mode) in modes { k[name] = blend(mode) }
        for (name, kind) in effectKinds() { k[name] = kind }
        for (name, kind) in barcodeKinds() { k[name] = kind }
        return k
    }()
}

extension ColorMatrix {
    /// This matrix followed by `next`.
    func then(_ next: ColorMatrix) -> ColorMatrix {
        let a = next.values, b = values
        var out = [Double](repeating: 0, count: 20)
        for row in 0..<4 {
            for col in 0..<5 {
                var v = col == 4 ? a[row * 5 + 4] : 0
                for k in 0..<4 { v += a[row * 5 + k] * b[k * 5 + col] }
                out[row * 5 + col] = v
            }
        }
        return ColorMatrix(out)
    }
}
#endif
