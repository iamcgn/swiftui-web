// Core Image's typed filters (`import CoreImage.CIFilterBuiltins`): `CIFilter.gaussianBlur()`
// and the others return a filter that is also its protocol, whose properties read and write the
// filter's inputs by key, so `filter.radius = 4` is `setValue(4, forKey: kCIInputRadiusKey)`.
// These are the built-ins this module draws (CIFilter.swift); one class backs them all, since no
// two of their properties share a name with different types.

#if !canImport(CoreGraphics) || os(WASI)
import WebFoundation
import WebGraphics

/// What every typed filter has: the image it makes.
public protocol CIFilterProtocol: AnyObject {
    var outputImage: CIImage? { get }
}

public protocol CIGaussianBlur: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var radius: Float { get set }
}
public protocol CISepiaTone: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var intensity: Float { get set }
}
public protocol CIColorControls: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var brightness: Float { get set }
    var contrast: Float { get set }
    var saturation: Float { get set }
}
public protocol CIExposureAdjust: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var ev: Float { get set }
}
public protocol CIColorMatrix: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var rVector: CIVector { get set }
    var gVector: CIVector { get set }
    var bVector: CIVector { get set }
    var aVector: CIVector { get set }
    var biasVector: CIVector { get set }
}
public protocol CIColorInvert: CIFilterProtocol {
    var inputImage: CIImage? { get set }
}
public protocol CIPhotoEffect: CIFilterProtocol {
    var inputImage: CIImage? { get set }
}
public protocol CICompositeOperation: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var backgroundImage: CIImage? { get set }
}
public protocol CIConstantColorGenerator: CIFilterProtocol {
    var color: CIColor { get set }
}
public protocol CIQRCodeGenerator: CIFilterProtocol {
    var message: Data { get set }
    var correctionLevel: String { get set }
}
public protocol CICode128BarcodeGenerator: CIFilterProtocol {
    var message: Data { get set }
    var quietSpace: Float { get set }
    var barcodeHeight: Float { get set }
}

public protocol CILinearGradient: CIFilterProtocol {
    var point0: CGPoint { get set }
    var point1: CGPoint { get set }
    var color0: CIColor { get set }
    var color1: CIColor { get set }
}
public protocol CISmoothLinearGradient: CIFilterProtocol {
    var point0: CGPoint { get set }
    var point1: CGPoint { get set }
    var color0: CIColor { get set }
    var color1: CIColor { get set }
}
public protocol CIRadialGradient: CIFilterProtocol {
    var center: CGPoint { get set }
    var radius0: Float { get set }
    var radius1: Float { get set }
    var color0: CIColor { get set }
    var color1: CIColor { get set }
}
public protocol CICheckerboardGenerator: CIFilterProtocol {
    var center: CGPoint { get set }
    var color0: CIColor { get set }
    var color1: CIColor { get set }
    var width: Float { get set }
    var sharpness: Float { get set }
}
public protocol CIStripesGenerator: CIFilterProtocol {
    var center: CGPoint { get set }
    var color0: CIColor { get set }
    var color1: CIColor { get set }
    var width: Float { get set }
    var sharpness: Float { get set }
}
public protocol CIAffineTransform: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var transform: CGAffineTransform { get set }
}
public protocol CILanczosScaleTransform: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var scale: Float { get set }
    var aspectRatio: Float { get set }
}

public protocol CIHueAdjust: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var angle: Float { get set }
}
public protocol CIColorMonochrome: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var color: CIColor { get set }
    var intensity: Float { get set }
}
public protocol CIFalseColor: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var color0: CIColor { get set }
    var color1: CIColor { get set }
}
public protocol CIMaskToAlpha: CIFilterProtocol {
    var inputImage: CIImage? { get set }
}
public protocol CIVibrance: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var amount: Float { get set }
}
public protocol CITemperatureAndTint: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var neutral: CIVector { get set }
    var targetNeutral: CIVector { get set }
}
public protocol CIBoxBlur: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var radius: Float { get set }
}
public protocol CIDiscBlur: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var radius: Float { get set }
}
public protocol CIMotionBlur: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var radius: Float { get set }
    var angle: Float { get set }
}
public protocol CIBloom: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var radius: Float { get set }
    var intensity: Float { get set }
}
public protocol CIGloom: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var radius: Float { get set }
    var intensity: Float { get set }
}
public protocol CIVignette: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var intensity: Float { get set }
    var radius: Float { get set }
}
public protocol CIVignetteEffect: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var center: CGPoint { get set }
    var radius: Float { get set }
    var intensity: Float { get set }
    var falloff: Float { get set }
}
public protocol CIPixellate: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var center: CGPoint { get set }
    var scale: Float { get set }
}
public protocol CICrystallize: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var radius: Float { get set }
    var center: CGPoint { get set }
}
public protocol CIEdges: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var intensity: Float { get set }
}
public protocol CITwirlDistortion: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var center: CGPoint { get set }
    var radius: Float { get set }
    var angle: Float { get set }
}
public protocol CIUnsharpMask: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var radius: Float { get set }
    var intensity: Float { get set }
}
public protocol CISharpenLuminance: CIFilterProtocol {
    var inputImage: CIImage? { get set }
    var sharpness: Float { get set }
    var radius: Float { get set }
}

/// The class behind every typed built-in filter.
final class _CIBuiltinFilter: CIFilter, CIGaussianBlur, CISepiaTone, CIColorControls, CIExposureAdjust, CIColorMatrix, CIColorInvert, CIPhotoEffect, CICompositeOperation, CIConstantColorGenerator, CIQRCodeGenerator, CICode128BarcodeGenerator,
                              CILinearGradient, CISmoothLinearGradient, CIRadialGradient, CICheckerboardGenerator, CIStripesGenerator, CIAffineTransform, CILanczosScaleTransform,
                              CIHueAdjust, CIColorMonochrome, CIFalseColor, CIMaskToAlpha, CIVibrance, CITemperatureAndTint, CIBoxBlur, CIDiscBlur, CIMotionBlur, CIBloom, CIGloom, CIVignette, CIVignetteEffect, CIPixellate, CICrystallize, CIEdges, CITwirlDistortion, CIUnsharpMask, CISharpenLuminance {
    private func pointValue(_ key: String) -> CGPoint {
        point(key)
    }
    private func setPoint(_ point: CGPoint, _ key: String) { setValue(CIVector(cgPoint: point), forKey: key) }
    var point0: CGPoint {
        get { pointValue("inputPoint0") }
        set { setPoint(newValue, "inputPoint0") }
    }
    var point1: CGPoint {
        get { pointValue("inputPoint1") }
        set { setPoint(newValue, "inputPoint1") }
    }
    var center: CGPoint {
        get { pointValue(kCIInputCenterKey) }
        set { setPoint(newValue, kCIInputCenterKey) }
    }
    var color0: CIColor {
        get { color("inputColor0") }
        set { setValue(newValue, forKey: "inputColor0") }
    }
    var color1: CIColor {
        get { color("inputColor1") }
        set { setValue(newValue, forKey: "inputColor1") }
    }
    var radius0: Float {
        get { Float(number("inputRadius0")) }
        set { setValue(Double(newValue), forKey: "inputRadius0") }
    }
    var radius1: Float {
        get { Float(number("inputRadius1")) }
        set { setValue(Double(newValue), forKey: "inputRadius1") }
    }
    var width: Float {
        get { Float(number(kCIInputWidthKey)) }
        set { setValue(Double(newValue), forKey: kCIInputWidthKey) }
    }
    var sharpness: Float {
        get { Float(number(kCIInputSharpnessKey)) }
        set { setValue(Double(newValue), forKey: kCIInputSharpnessKey) }
    }
    var scale: Float {
        get { Float(number(kCIInputScaleKey)) }
        set { setValue(Double(newValue), forKey: kCIInputScaleKey) }
    }
    var aspectRatio: Float {
        get { Float(number(kCIInputAspectRatioKey)) }
        set { setValue(Double(newValue), forKey: kCIInputAspectRatioKey) }
    }
    var transform: CGAffineTransform {
        get { value(forKey: kCIInputTransformKey) as? CGAffineTransform ?? (value(forKey: kCIInputTransformKey) as? CIVector)?.cgAffineTransformValue ?? .identity }
        set { setValue(newValue, forKey: kCIInputTransformKey) }
    }
    var angle: Float {
        get { Float(number(kCIInputAngleKey)) }
        set { setValue(Double(newValue), forKey: kCIInputAngleKey) }
    }
    var amount: Float {
        get { Float(number(kCIInputAmountKey)) }
        set { setValue(Double(newValue), forKey: kCIInputAmountKey) }
    }
    var falloff: Float {
        get { Float(number("inputFalloff")) }
        set { setValue(Double(newValue), forKey: "inputFalloff") }
    }
    var neutral: CIVector {
        get { vector(kCIInputNeutralKey) ?? CIVector(x: 6500, y: 0) }
        set { setValue(newValue, forKey: kCIInputNeutralKey) }
    }
    var targetNeutral: CIVector {
        get { vector(kCIInputTargetNeutralKey) ?? CIVector(x: 6500, y: 0) }
        set { setValue(newValue, forKey: kCIInputTargetNeutralKey) }
    }
    var inputImage: CIImage? {
        get { image(kCIInputImageKey) }
        set { setValue(newValue, forKey: kCIInputImageKey) }
    }
    var radius: Float {
        get { Float(number(kCIInputRadiusKey)) }
        set { setValue(Double(newValue), forKey: kCIInputRadiusKey) }
    }
    var intensity: Float {
        get { Float(number(kCIInputIntensityKey)) }
        set { setValue(Double(newValue), forKey: kCIInputIntensityKey) }
    }
    var brightness: Float {
        get { Float(number(kCIInputBrightnessKey)) }
        set { setValue(Double(newValue), forKey: kCIInputBrightnessKey) }
    }
    var contrast: Float {
        get { Float(number(kCIInputContrastKey)) }
        set { setValue(Double(newValue), forKey: kCIInputContrastKey) }
    }
    var saturation: Float {
        get { Float(number(kCIInputSaturationKey)) }
        set { setValue(Double(newValue), forKey: kCIInputSaturationKey) }
    }
    var ev: Float {
        get { Float(number(kCIInputEVKey)) }
        set { setValue(Double(newValue), forKey: kCIInputEVKey) }
    }
    var rVector: CIVector {
        get { vector("inputRVector") ?? CIVector(x: 1, y: 0, z: 0, w: 0) }
        set { setValue(newValue, forKey: "inputRVector") }
    }
    var gVector: CIVector {
        get { vector("inputGVector") ?? CIVector(x: 0, y: 1, z: 0, w: 0) }
        set { setValue(newValue, forKey: "inputGVector") }
    }
    var bVector: CIVector {
        get { vector("inputBVector") ?? CIVector(x: 0, y: 0, z: 1, w: 0) }
        set { setValue(newValue, forKey: "inputBVector") }
    }
    var aVector: CIVector {
        get { vector("inputAVector") ?? CIVector(x: 0, y: 0, z: 0, w: 1) }
        set { setValue(newValue, forKey: "inputAVector") }
    }
    var biasVector: CIVector {
        get { vector(kCIInputBiasVectorKey) ?? CIVector(x: 0, y: 0, z: 0, w: 0) }
        set { setValue(newValue, forKey: kCIInputBiasVectorKey) }
    }
    var backgroundImage: CIImage? {
        get { image(kCIInputBackgroundImageKey) }
        set { setValue(newValue, forKey: kCIInputBackgroundImageKey) }
    }
    var color: CIColor {
        get { value(forKey: kCIInputColorKey) as? CIColor ?? .black }
        set { setValue(newValue, forKey: kCIInputColorKey) }
    }
    var message: Data {
        get { value(forKey: "inputMessage") as? Data ?? Data() }
        set { setValue(newValue, forKey: "inputMessage") }
    }
    var correctionLevel: String {
        get { value(forKey: "inputCorrectionLevel") as? String ?? "M" }
        set { setValue(newValue, forKey: "inputCorrectionLevel") }
    }
    var quietSpace: Float {
        get { Float(number("inputQuietSpace")) }
        set { setValue(Double(newValue), forKey: "inputQuietSpace") }
    }
    var barcodeHeight: Float {
        get { Float(number("inputBarcodeHeight")) }
        set { setValue(Double(newValue), forKey: "inputBarcodeHeight") }
    }
}

extension CIFilter {
    public class func gaussianBlur() -> CIFilter & CIGaussianBlur { _CIBuiltinFilter(name: "CIGaussianBlur")! }
    public class func sepiaTone() -> CIFilter & CISepiaTone { _CIBuiltinFilter(name: "CISepiaTone")! }
    public class func colorControls() -> CIFilter & CIColorControls { _CIBuiltinFilter(name: "CIColorControls")! }
    public class func exposureAdjust() -> CIFilter & CIExposureAdjust { _CIBuiltinFilter(name: "CIExposureAdjust")! }
    public class func colorMatrix() -> CIFilter & CIColorMatrix { _CIBuiltinFilter(name: "CIColorMatrix")! }
    public class func colorInvert() -> CIFilter & CIColorInvert { _CIBuiltinFilter(name: "CIColorInvert")! }
    public class func photoEffectMono() -> CIFilter & CIPhotoEffect { _CIBuiltinFilter(name: "CIPhotoEffectMono")! }
    public class func photoEffectNoir() -> CIFilter & CIPhotoEffect { _CIBuiltinFilter(name: "CIPhotoEffectNoir")! }
    public class func photoEffectTonal() -> CIFilter & CIPhotoEffect { _CIBuiltinFilter(name: "CIPhotoEffectTonal")! }
    public class func sourceOverCompositing() -> CIFilter & CICompositeOperation { _CIBuiltinFilter(name: "CISourceOverCompositing")! }
    public class func sourceAtopCompositing() -> CIFilter & CICompositeOperation { _CIBuiltinFilter(name: "CISourceAtopCompositing")! }
    public class func multiplyCompositing() -> CIFilter & CICompositeOperation { _CIBuiltinFilter(name: "CIMultiplyCompositing")! }
    public class func multiplyBlendMode() -> CIFilter & CICompositeOperation { _CIBuiltinFilter(name: "CIMultiplyBlendMode")! }
    public class func screenBlendMode() -> CIFilter & CICompositeOperation { _CIBuiltinFilter(name: "CIScreenBlendMode")! }
    public class func overlayBlendMode() -> CIFilter & CICompositeOperation { _CIBuiltinFilter(name: "CIOverlayBlendMode")! }
    public class func darkenBlendMode() -> CIFilter & CICompositeOperation { _CIBuiltinFilter(name: "CIDarkenBlendMode")! }
    public class func lightenBlendMode() -> CIFilter & CICompositeOperation { _CIBuiltinFilter(name: "CILightenBlendMode")! }
    public class func colorDodgeBlendMode() -> CIFilter & CICompositeOperation { _CIBuiltinFilter(name: "CIColorDodgeBlendMode")! }
    public class func colorBurnBlendMode() -> CIFilter & CICompositeOperation { _CIBuiltinFilter(name: "CIColorBurnBlendMode")! }
    public class func softLightBlendMode() -> CIFilter & CICompositeOperation { _CIBuiltinFilter(name: "CISoftLightBlendMode")! }
    public class func hardLightBlendMode() -> CIFilter & CICompositeOperation { _CIBuiltinFilter(name: "CIHardLightBlendMode")! }
    public class func differenceBlendMode() -> CIFilter & CICompositeOperation { _CIBuiltinFilter(name: "CIDifferenceBlendMode")! }
    public class func exclusionBlendMode() -> CIFilter & CICompositeOperation { _CIBuiltinFilter(name: "CIExclusionBlendMode")! }
    public class func hueBlendMode() -> CIFilter & CICompositeOperation { _CIBuiltinFilter(name: "CIHueBlendMode")! }
    public class func saturationBlendMode() -> CIFilter & CICompositeOperation { _CIBuiltinFilter(name: "CISaturationBlendMode")! }
    public class func colorBlendMode() -> CIFilter & CICompositeOperation { _CIBuiltinFilter(name: "CIColorBlendMode")! }
    public class func luminosityBlendMode() -> CIFilter & CICompositeOperation { _CIBuiltinFilter(name: "CILuminosityBlendMode")! }
    public class func constantColorGenerator() -> CIFilter & CIConstantColorGenerator { _CIBuiltinFilter(name: "CIConstantColorGenerator")! }
    public class func qrCodeGenerator() -> CIFilter & CIQRCodeGenerator { _CIBuiltinFilter(name: "CIQRCodeGenerator")! }
    public class func code128BarcodeGenerator() -> CIFilter & CICode128BarcodeGenerator { _CIBuiltinFilter(name: "CICode128BarcodeGenerator")! }
    public class func linearGradient() -> CIFilter & CILinearGradient { _CIBuiltinFilter(name: "CILinearGradient")! }
    public class func smoothLinearGradient() -> CIFilter & CISmoothLinearGradient { _CIBuiltinFilter(name: "CISmoothLinearGradient")! }
    public class func radialGradient() -> CIFilter & CIRadialGradient { _CIBuiltinFilter(name: "CIRadialGradient")! }
    public class func checkerboardGenerator() -> CIFilter & CICheckerboardGenerator { _CIBuiltinFilter(name: "CICheckerboardGenerator")! }
    public class func stripesGenerator() -> CIFilter & CIStripesGenerator { _CIBuiltinFilter(name: "CIStripesGenerator")! }
    public class func affineTransform() -> CIFilter & CIAffineTransform { _CIBuiltinFilter(name: "CIAffineTransform")! }
    public class func lanczosScaleTransform() -> CIFilter & CILanczosScaleTransform { _CIBuiltinFilter(name: "CILanczosScaleTransform")! }
    public class func hueAdjust() -> CIFilter & CIHueAdjust { _CIBuiltinFilter(name: "CIHueAdjust")! }
    public class func colorMonochrome() -> CIFilter & CIColorMonochrome { _CIBuiltinFilter(name: "CIColorMonochrome")! }
    public class func falseColor() -> CIFilter & CIFalseColor { _CIBuiltinFilter(name: "CIFalseColor")! }
    public class func maskToAlpha() -> CIFilter & CIMaskToAlpha { _CIBuiltinFilter(name: "CIMaskToAlpha")! }
    public class func vibrance() -> CIFilter & CIVibrance { _CIBuiltinFilter(name: "CIVibrance")! }
    public class func temperatureAndTint() -> CIFilter & CITemperatureAndTint { _CIBuiltinFilter(name: "CITemperatureAndTint")! }
    public class func boxBlur() -> CIFilter & CIBoxBlur { _CIBuiltinFilter(name: "CIBoxBlur")! }
    public class func discBlur() -> CIFilter & CIDiscBlur { _CIBuiltinFilter(name: "CIDiscBlur")! }
    public class func motionBlur() -> CIFilter & CIMotionBlur { _CIBuiltinFilter(name: "CIMotionBlur")! }
    public class func bloom() -> CIFilter & CIBloom { _CIBuiltinFilter(name: "CIBloom")! }
    public class func gloom() -> CIFilter & CIGloom { _CIBuiltinFilter(name: "CIGloom")! }
    public class func vignette() -> CIFilter & CIVignette { _CIBuiltinFilter(name: "CIVignette")! }
    public class func vignetteEffect() -> CIFilter & CIVignetteEffect { _CIBuiltinFilter(name: "CIVignetteEffect")! }
    public class func pixellate() -> CIFilter & CIPixellate { _CIBuiltinFilter(name: "CIPixellate")! }
    public class func crystallize() -> CIFilter & CICrystallize { _CIBuiltinFilter(name: "CICrystallize")! }
    public class func edges() -> CIFilter & CIEdges { _CIBuiltinFilter(name: "CIEdges")! }
    public class func twirlDistortion() -> CIFilter & CITwirlDistortion { _CIBuiltinFilter(name: "CITwirlDistortion")! }
    public class func unsharpMask() -> CIFilter & CIUnsharpMask { _CIBuiltinFilter(name: "CIUnsharpMask")! }
    public class func sharpenLuminance() -> CIFilter & CISharpenLuminance { _CIBuiltinFilter(name: "CISharpenLuminance")! }
    public class func photoEffectChrome() -> CIFilter & CIPhotoEffect { _CIBuiltinFilter(name: "CIPhotoEffectChrome")! }
    public class func photoEffectFade() -> CIFilter & CIPhotoEffect { _CIBuiltinFilter(name: "CIPhotoEffectFade")! }
    public class func photoEffectInstant() -> CIFilter & CIPhotoEffect { _CIBuiltinFilter(name: "CIPhotoEffectInstant")! }
    public class func photoEffectProcess() -> CIFilter & CIPhotoEffect { _CIBuiltinFilter(name: "CIPhotoEffectProcess")! }
    public class func photoEffectTransfer() -> CIFilter & CIPhotoEffect { _CIBuiltinFilter(name: "CIPhotoEffectTransfer")! }
}
#endif
