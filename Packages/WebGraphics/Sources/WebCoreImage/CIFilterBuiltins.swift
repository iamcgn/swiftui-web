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

/// The class behind every typed built-in filter.
final class _CIBuiltinFilter: CIFilter, CIGaussianBlur, CISepiaTone, CIColorControls, CIExposureAdjust, CIColorMatrix, CIColorInvert, CIPhotoEffect, CICompositeOperation, CIConstantColorGenerator, CIQRCodeGenerator {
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
}
#endif
