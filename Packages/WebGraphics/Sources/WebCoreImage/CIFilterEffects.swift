// More of Core Image's built-in filters, Docs/elements/CoreImage.md: the ones photo editors and
// image-filter apps reach for. Each is drawn with what a display list has (colour matrices,
// Gaussian blur, gradients and blend modes):
// - exact as colour matrices: CIHueAdjust, CIColorMonochrome, CIFalseColor, CIMaskToAlpha;
// - close: CIBoxBlur and CIDiscBlur as Gaussian blurs of the same spread, CIVibrance as a
//   saturation change, CITemperatureAndTint as channel gains between two white points, CIBloom
//   and CIGloom as a blurred copy screened or multiplied over the image, CIVignette and
//   CIVignetteEffect as a radial gradient multiplied over it;
// - looks, not Apple's exact curves: CIPhotoEffectChrome, Fade, Instant, Process and Transfer;
// - kept as given, the image drawn unchanged: CIPixellate, CICrystallize, CIEdges,
//   CITwirlDistortion, CIUnsharpMask, CISharpenLuminance and CIMotionBlur's direction (it blurs
//   evenly), as a display list has no per-pixel kernels.

#if !canImport(CoreGraphics) || os(WASI)
import WebFoundation
import WebGraphics

public let kCIInputNeutralKey = "inputNeutral"
public let kCIInputTargetNeutralKey = "inputTargetNeutral"
public let kCICategoryStylize = "CICategoryStylize"
public let kCICategorySharpen = "CICategorySharpen"
public let kCICategoryDistortionEffect = "CICategoryDistortionEffect"

extension CIFilter {
    private static func colorKind(_ defaults: [String: Any] = [:], category: String = kCICategoryColorEffect,
                                  _ m: @escaping (CIFilter) -> ColorMatrix) -> Kind {
        Kind(category: category, defaults: defaults) { f in
            f.image(kCIInputImageKey).map { CIImage(.matrix(m(f), $0.recipe)) }
        }
    }

    /// A filter whose inputs are kept and whose image is its input, unchanged.
    private static func unchanged(_ defaults: [String: Any], category: String) -> Kind {
        Kind(category: category, defaults: defaults) { f in f.image(kCIInputImageKey) }
    }

    /// A Gaussian blur of `sigma(f)`, which leaves the image as it is at 0.
    private static func blurKind(_ defaults: [String: Any], _ sigma: @escaping (CIFilter) -> Double) -> Kind {
        Kind(category: kCICategoryBlur, defaults: defaults) { f in
            f.image(kCIInputImageKey).map { $0.applyingGaussianBlur(sigma: sigma(f)) }
        }
    }

    /// A blurred copy of the image, its alpha scaled by the intensity, screened (bloom) or
    /// multiplied (gloom) over the image and kept to the image's extent.
    private static func glow(_ mode: BlendMode) -> Kind {
        Kind(category: kCICategoryStylize, defaults: [kCIInputRadiusKey: 10.0, kCIInputIntensityKey: 0.5]) { f in
            guard let input = f.image(kCIInputImageKey) else { return nil }
            let intensity = max(0, min(1, f.number(kCIInputIntensityKey)))
            let radius = f.number(kCIInputRadiusKey)
            guard intensity > 0, radius > 0 else { return input }
            let fade = ColorMatrix([1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, intensity, 0])
            let glow = CIImage.Recipe.matrix(fade, .blur(CGFloat(radius), input.recipe))
            let blended = CIImage(.blend(mode, glow, input.recipe))
            return input.extent.isInfinite ? blended : blended.cropped(to: input.extent)
        }
    }

    /// The image under a radial gradient from white at `inner` to a grey `intensity` darker at
    /// `outer`, multiplied (a negative intensity lightens, screening a grey over the edges).
    static func _vignette(_ input: CIImage, center: CGPoint, inner: CGFloat, outer: CGFloat, intensity: Double) -> CIImage {
        let amount = max(-1, min(1, intensity))
        guard amount != 0, outer > inner, !input.extent.isInfinite, !input.extent.isNull else { return input }
        let shade: CIImage.Recipe
        let mode: BlendMode
        if amount > 0 {
            shade = .radialGradient(center, inner, outer, RGBA(red: 1, green: 1, blue: 1, alpha: 1),
                                    RGBA(red: 1 - amount, green: 1 - amount, blue: 1 - amount, alpha: 1))
            mode = .multiply
        } else {
            shade = .radialGradient(center, inner, outer, RGBA(red: 0, green: 0, blue: 0, alpha: 1),
                                    RGBA(red: -amount, green: -amount, blue: -amount, alpha: 1))
            mode = .screen
        }
        return CIImage(.blend(mode, shade, input.recipe)).cropped(to: input.extent)
    }

    /// A colour temperature's white as straight sRGB components (an approximation of the
    /// black body's colour, good from 1,000 K to 40,000 K).
    static func whitePoint(kelvin: Double) -> (red: Double, green: Double, blue: Double) {
        let t = max(1_000, min(40_000, kelvin)) / 100
        let red = t <= 66 ? 255 : 329.698727446 * _pow(t - 60, -0.1332047592)
        let green = t <= 66 ? 99.4708025861 * _log(t) - 161.1195681661 : 288.1221695283 * _pow(t - 60, -0.0755148492)
        let blue = t >= 66 ? 255 : t <= 19 ? 0 : 138.5177312231 * _log(t - 10) - 305.0447927307
        func unit(_ v: Double) -> Double { max(0.001, min(255, v)) / 255 }
        return (unit(red), unit(green), unit(blue))
    }

    /// CITemperatureAndTint's gains: the image's white (`neutral`, a temperature and a tint)
    /// brought to `target`'s, scaled so the luminance stays as it was.
    static func temperatureMatrix(neutral: CGPoint, target: CGPoint) -> ColorMatrix {
        let from = whitePoint(kelvin: Double(neutral.x)), to = whitePoint(kelvin: Double(target.x))
        var gains = (red: to.red / from.red, green: to.green / from.green, blue: to.blue / from.blue)
        // Tint moves green against magenta: a white with more green (a negative tint) loses it.
        gains.green *= max(0.1, 1 + Double(neutral.y - target.y) / 300)
        let (lr, lg, lb) = ColorMatrix.luminance
        let scale = 1 / max(0.001, lr * gains.red + lg * gains.green + lb * gains.blue)
        return ColorMatrix([gains.red * scale, 0, 0, 0, 0, 0, gains.green * scale, 0, 0, 0,
                            0, 0, gains.blue * scale, 0, 0, 0, 0, 0, 1, 0])
    }

    static func effectKinds() -> [String: Kind] {
        let (lr, lg, lb) = ColorMatrix.luminance
        var k: [String: Kind] = [
            "CIHueAdjust": colorKind([kCIInputAngleKey: 0.0], category: kCICategoryColorAdjustment) { f in
                .hueRotation(Angle(radians: f.number(kCIInputAngleKey)))
            },
            // The colour's tint at each pixel's luminance, mixed with the image by the intensity.
            "CIColorMonochrome": colorKind([kCIInputColorKey: CIColor(red: 0.6, green: 0.45, blue: 0.3), kCIInputIntensityKey: 1.0]) { f in
                let c = f.color(kCIInputColorKey).rgba
                let i = max(0, min(1, f.number(kCIInputIntensityKey)))
                var values: [Double] = []
                for (row, tint) in [c.red, c.green, c.blue].enumerated() {
                    let weights = [lr, lg, lb]
                    for col in 0..<3 { values.append((row == col ? 1 - i : 0) + i * tint * weights[col]) }
                    values += [0, 0]
                }
                return ColorMatrix(values + [0, 0, 0, 1, 0])
            },
            // Luminance mapped between two colours.
            "CIFalseColor": colorKind(["inputColor0": CIColor(red: 0.3, green: 0, blue: 0), "inputColor1": CIColor(red: 1, green: 0.9, blue: 0.8)]) { f in
                let c0 = f.color("inputColor0").rgba, c1 = f.color("inputColor1").rgba
                var values: [Double] = []
                for (low, high) in [(c0.red, c1.red), (c0.green, c1.green), (c0.blue, c1.blue)] {
                    let span = high - low
                    values += [span * lr, span * lg, span * lb, 0, low]
                }
                return ColorMatrix(values + [0, 0, 0, 1, 0])
            },
            // White, as opaque as the image is light.
            "CIMaskToAlpha": colorKind() { _ in
                ColorMatrix([0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, lr, lg, lb, 0, 0])
            },
            // Saturation raised or lowered by half the amount: the colours already strong move as
            // much as the dull ones, which Apple's vibrance spares.
            "CIVibrance": colorKind([kCIInputAmountKey: 0.0], category: kCICategoryColorAdjustment) { f in
                .saturation(1 + max(-1, min(1, f.number(kCIInputAmountKey))) * 0.5)
            },
            "CITemperatureAndTint": colorKind([kCIInputNeutralKey: CIVector(x: 6500, y: 0), kCIInputTargetNeutralKey: CIVector(x: 6500, y: 0)],
                                              category: kCICategoryColorAdjustment) { f in
                temperatureMatrix(neutral: f.point(kCIInputNeutralKey), target: f.point(kCIInputTargetNeutralKey))
            },
            "CIPhotoEffectChrome": colorKind { _ in ColorMatrix.saturation(1.2).then(.contrast(1.1)) },
            "CIPhotoEffectFade": colorKind { _ in ColorMatrix.saturation(0.75).then(.contrast(0.85)).then(.brightness(0.05)) },
            "CIPhotoEffectInstant": colorKind { _ in
                ColorMatrix.saturation(0.85).then(.multiply(RGBA(red: 1, green: 0.96, blue: 0.86, alpha: 1))).then(.brightness(0.03))
            },
            "CIPhotoEffectProcess": colorKind { _ in
                ColorMatrix.saturation(0.9).then(ColorMatrix([0.94, 0, 0, 0, 0, 0, 1, 0, 0, 0.01, 0, 0, 1, 0, 0.05, 0, 0, 0, 1, 0]))
            },
            "CIPhotoEffectTransfer": colorKind { _ in
                ColorMatrix.saturation(1.1).then(ColorMatrix([1, 0, 0, 0, 0.04, 0, 1, 0, 0, 0.01, 0, 0, 0.92, 0, 0, 0, 0, 0, 1, 0]))
            },
            // A box of half-width r spreads as a Gaussian of sigma r / √3; a disc of radius r as r / 2.
            "CIBoxBlur": blurKind([kCIInputRadiusKey: 10.0]) { f in f.number(kCIInputRadiusKey) / 3.0.squareRoot() },
            "CIDiscBlur": blurKind([kCIInputRadiusKey: 8.0]) { f in f.number(kCIInputRadiusKey) / 2 },
            "CIMotionBlur": blurKind([kCIInputRadiusKey: 20.0, kCIInputAngleKey: 0.0]) { f in f.number(kCIInputRadiusKey) / 2 },
            "CIBloom": glow(.screen),
            "CIGloom": glow(.multiply),
            // Darkens from about half the image's half-diagonal times (2 − radius) out to its corners.
            "CIVignette": Kind(category: kCICategoryColorEffect, defaults: [kCIInputRadiusKey: 1.0, kCIInputIntensityKey: 0.0]) { f in
                guard let input = f.image(kCIInputImageKey) else { return nil }
                let e = input.extent
                guard !e.isInfinite, !e.isNull else { return input }
                let reach = (e.width * e.width + e.height * e.height).squareRoot() / 2
                let radius = CGFloat(max(0, min(2, f.number(kCIInputRadiusKey))))
                return _vignette(input, center: CGPoint(x: e.midX, y: e.midY), inner: reach * (1 - radius / 2) * 0.9,
                                outer: reach, intensity: f.number(kCIInputIntensityKey))
            },
            // Darkens outside a circle about the centre, the falloff widening the edge it fades over.
            "CIVignetteEffect": Kind(category: kCICategoryColorEffect, defaults: [
                kCIInputCenterKey: CIVector(x: 150, y: 150), kCIInputRadiusKey: 150.0, kCIInputIntensityKey: 1.0, "inputFalloff": 0.5,
            ]) { f in
                guard let input = f.image(kCIInputImageKey) else { return nil }
                let radius = CGFloat(max(0, f.number(kCIInputRadiusKey)))
                let falloff = CGFloat(max(0, min(1, f.number("inputFalloff"))))
                return _vignette(input, center: f.point(kCIInputCenterKey), inner: radius * (1 - falloff),
                                outer: max(radius * (1 + falloff), radius * (1 - falloff) + 1), intensity: f.number(kCIInputIntensityKey))
            },
        ]
        let kept: [(String, [String: Any], String)] = [
            ("CIPixellate", [kCIInputCenterKey: CIVector(x: 150, y: 150), kCIInputScaleKey: 8.0], kCICategoryStylize),
            ("CICrystallize", [kCIInputCenterKey: CIVector(x: 150, y: 150), kCIInputRadiusKey: 20.0], kCICategoryStylize),
            ("CIEdges", [kCIInputIntensityKey: 1.0], kCICategoryStylize),
            ("CITwirlDistortion", [kCIInputCenterKey: CIVector(x: 150, y: 150), kCIInputRadiusKey: 300.0, kCIInputAngleKey: 3.141592653589793],
             kCICategoryDistortionEffect),
            ("CIUnsharpMask", [kCIInputRadiusKey: 2.5, kCIInputIntensityKey: 0.5], kCICategorySharpen),
            ("CISharpenLuminance", [kCIInputSharpnessKey: 0.4, kCIInputRadiusKey: 1.69], kCICategorySharpen),
        ]
        for (name, defaults, category) in kept { k[name] = unchanged(defaults, category: category) }
        return k
    }
}
#endif
