// Apple's `Vision` module for wasm (Dime's receipt scanner). A page has no on-device models for
// text, barcodes, faces or rectangles, so a request handler performs no analysis: `perform`
// throws Vision's `unsupportedRequest` error and calls each request's completion handler with
// it, and the requests keep no results, as when Apple's Vision can't run a request on a device.
// Apps take the error path they already have (Dime reports that it couldn't read the photo).
// The requests' settings, the observation classes, the barcode symbologies and the rectangle
// conversions between normalised and image coordinates are here as Apple documents them, and
// the conversions compute their answers.
// Performing requests is a stub only in a page: a browser has no Vision models to run, though a
// desktop app could later. Each handler's `perform` warns once (`_WebStub.pageOnly`).
#if os(WASI)
@_exported import CoreGraphics
@_exported import CoreImage
@_exported import ImageIO
import WebFoundation

public let VNErrorDomain = "com.apple.Vision"

/// The codes of Vision's errors in `VNErrorDomain`.
public enum VNErrorCode: Int, Sendable {
    case tuplesNotFound = -1
    case ok = 0
    case requestCancelled = 1
    case invalidFormat = 2
    case operationFailed = 3
    case outOfBoundsError = 4
    case invalidOption = 5
    case ioError = 6
    case missingOption = 7
    case notImplemented = 8
    case internalError = 9
    case outOfMemory = 10
    case unknownError = 11
    case invalidOperation = 12
    case invalidImage = 13
    case invalidArgument = 14
    case invalidModel = 15
    case unsupportedRevision = 16
    case dataUnavailable = 17
    case timeStampNotFound = 18
    case unsupportedRequest = 19
    case timeout = 20
    case unsupportedComputeStage = 21
    case unsupportedComputeDevice = 22
}

public typealias VNConfidence = Float
public typealias VNRequestCompletionHandler = (VNRequest, (any Error)?) -> Void

/// The unit rectangle, the whole image in normalised coordinates.
public let VNNormalizedIdentityRect = CGRect(x: 0, y: 0, width: 1, height: 1)

/// A rectangle in normalised coordinates (0 to 1, origin at the bottom left) in an image's pixels.
public func VNImageRectForNormalizedRect(_ normalizedRect: CGRect, _ imageWidth: Int, _ imageHeight: Int) -> CGRect {
    let width = CGFloat(imageWidth), height = CGFloat(imageHeight)
    return CGRect(x: normalizedRect.origin.x * width, y: normalizedRect.origin.y * height,
                  width: normalizedRect.size.width * width, height: normalizedRect.size.height * height)
}

/// A rectangle in an image's pixels in normalised coordinates.
public func VNNormalizedRectForImageRect(_ imageRect: CGRect, _ imageWidth: Int, _ imageHeight: Int) -> CGRect {
    let width = CGFloat(imageWidth), height = CGFloat(imageHeight)
    guard width > 0, height > 0 else { return .zero }
    return CGRect(x: imageRect.origin.x / width, y: imageRect.origin.y / height,
                  width: imageRect.size.width / width, height: imageRect.size.height / height)
}

/// A point in normalised coordinates in an image's pixels.
public func VNImagePointForNormalizedPoint(_ normalizedPoint: CGPoint, _ imageWidth: Int, _ imageHeight: Int) -> CGPoint {
    CGPoint(x: normalizedPoint.x * CGFloat(imageWidth), y: normalizedPoint.y * CGFloat(imageHeight))
}

/// A point in an image's pixels in normalised coordinates.
public func VNNormalizedPointForImagePoint(_ imagePoint: CGPoint, _ imageWidth: Int, _ imageHeight: Int) -> CGPoint {
    guard imageWidth > 0, imageHeight > 0 else { return .zero }
    return CGPoint(x: imagePoint.x / CGFloat(imageWidth), y: imagePoint.y / CGFloat(imageHeight))
}

/// Whether a rectangle lies within the unit rectangle.
public func VNNormalizedRectIsIdentityRect(_ normalizedRect: CGRect) -> Bool {
    normalizedRect == VNNormalizedIdentityRect
}

// MARK: - Observations

/// What a request found.
open class VNObservation {
    public let uuid = UUID()
    public internal(set) var confidence: VNConfidence

    init(confidence: VNConfidence = 1) {
        self.confidence = confidence
    }
}

/// An observation with a box in normalised image coordinates.
open class VNDetectedObjectObservation: VNObservation {
    public let boundingBox: CGRect

    public init(boundingBox: CGRect) {
        self.boundingBox = boundingBox
        super.init()
    }
}

/// An observation with four corners in normalised image coordinates.
open class VNRectangleObservation: VNDetectedObjectObservation {
    public let topLeft: CGPoint
    public let topRight: CGPoint
    public let bottomLeft: CGPoint
    public let bottomRight: CGPoint

    public override init(boundingBox: CGRect) {
        topLeft = CGPoint(x: boundingBox.minX, y: boundingBox.maxY)
        topRight = CGPoint(x: boundingBox.maxX, y: boundingBox.maxY)
        bottomLeft = CGPoint(x: boundingBox.minX, y: boundingBox.minY)
        bottomRight = CGPoint(x: boundingBox.maxX, y: boundingBox.minY)
        super.init(boundingBox: boundingBox)
    }
}

/// A region with text in it.
open class VNTextObservation: VNRectangleObservation {
    public internal(set) var characterBoxes: [VNRectangleObservation]?
}

/// A run of recognised text, with its box.
public final class VNRecognizedText {
    public let string: String
    public let confidence: VNConfidence

    init(string: String, confidence: VNConfidence) {
        self.string = string
        self.confidence = confidence
    }

    /// The box of a range of the string.
    public func boundingBox(for range: Range<String.Index>) throws -> VNRectangleObservation? {
        nil
    }
}

/// A region of recognised text and its candidate readings, most likely first.
open class VNRecognizedTextObservation: VNRectangleObservation {
    var candidates: [VNRecognizedText] = []

    public func topCandidates(_ maxCandidateCount: Int) -> [VNRecognizedText] {
        Array(candidates.prefix(max(0, min(maxCandidateCount, 10))))
    }
}

/// A face's box.
open class VNFaceObservation: VNDetectedObjectObservation {
    public internal(set) var roll: NSNumber?
    public internal(set) var yaw: NSNumber?
    public internal(set) var pitch: NSNumber?
    public internal(set) var faceCaptureQuality: Float?
}

/// A barcode's symbology names.
public struct VNBarcodeSymbology: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }

    public static let aztec = VNBarcodeSymbology("VNBarcodeSymbologyAztec")
    public static let code39 = VNBarcodeSymbology("VNBarcodeSymbologyCode39")
    public static let code39Checksum = VNBarcodeSymbology("VNBarcodeSymbologyCode39Checksum")
    public static let code39FullASCII = VNBarcodeSymbology("VNBarcodeSymbologyCode39FullASCII")
    public static let code39FullASCIIChecksum = VNBarcodeSymbology("VNBarcodeSymbologyCode39FullASCIIChecksum")
    public static let code93 = VNBarcodeSymbology("VNBarcodeSymbologyCode93")
    public static let code93i = VNBarcodeSymbology("VNBarcodeSymbologyCode93i")
    public static let code128 = VNBarcodeSymbology("VNBarcodeSymbologyCode128")
    public static let dataMatrix = VNBarcodeSymbology("VNBarcodeSymbologyDataMatrix")
    public static let ean8 = VNBarcodeSymbology("VNBarcodeSymbologyEAN8")
    public static let ean13 = VNBarcodeSymbology("VNBarcodeSymbologyEAN13")
    public static let i2of5 = VNBarcodeSymbology("VNBarcodeSymbologyI2of5")
    public static let i2of5Checksum = VNBarcodeSymbology("VNBarcodeSymbologyI2of5Checksum")
    public static let itf14 = VNBarcodeSymbology("VNBarcodeSymbologyITF14")
    public static let pdf417 = VNBarcodeSymbology("VNBarcodeSymbologyPDF417")
    public static let qr = VNBarcodeSymbology("VNBarcodeSymbologyQR")
    public static let upce = VNBarcodeSymbology("VNBarcodeSymbologyUPCE")
    public static let codabar = VNBarcodeSymbology("VNBarcodeSymbologyCodabar")
    public static let gs1DataBar = VNBarcodeSymbology("VNBarcodeSymbologyGS1DataBar")
    public static let gs1DataBarExpanded = VNBarcodeSymbology("VNBarcodeSymbologyGS1DataBarExpanded")
    public static let gs1DataBarLimited = VNBarcodeSymbology("VNBarcodeSymbologyGS1DataBarLimited")
    public static let microPDF417 = VNBarcodeSymbology("VNBarcodeSymbologyMicroPDF417")
    public static let microQR = VNBarcodeSymbology("VNBarcodeSymbologyMicroQR")
    public static let msiPlessey = VNBarcodeSymbology("VNBarcodeSymbologyMSIPlessey")

    static let all: [VNBarcodeSymbology] = [
        .aztec, .code39, .code39Checksum, .code39FullASCII, .code39FullASCIIChecksum, .code93, .code93i, .code128,
        .dataMatrix, .ean8, .ean13, .i2of5, .i2of5Checksum, .itf14, .pdf417, .qr, .upce, .codabar, .gs1DataBar,
        .gs1DataBarExpanded, .gs1DataBarLimited, .microPDF417, .microQR, .msiPlessey,
    ]
}

/// A barcode's box, symbology and payload.
open class VNBarcodeObservation: VNRectangleObservation {
    public internal(set) var symbology: VNBarcodeSymbology = .qr
    public internal(set) var payloadStringValue: String?
    public internal(set) var payloadData: Data?
    public internal(set) var isGS1DataCarrier = false
    public internal(set) var isColorInverted = false
}

// MARK: - Requests

/// What every request has: its results, read through `results` (see `VNTypedRequestResults`).
public protocol VNRequestResults: AnyObject {
    var _observations: [VNObservation]? { get }
}

extension VNRequestResults {
    /// What the request found, or nil before it is performed or when it failed.
    public var results: [VNObservation]? { _observations }
}

/// A request whose results are one kind of observation: `results` is typed for it, as Apple's are.
public protocol VNTypedRequestResults: VNRequestResults {
    associatedtype ResultObservation: VNObservation
}

extension VNTypedRequestResults {
    /// What the request found, or nil before it is performed or when it failed.
    public var results: [ResultObservation]? {
        _observations.map { observations in observations.compactMap { $0 as? ResultObservation } }
    }
}

/// An analysis to perform on an image. An `NSObject`, as Apple's is, so requests are equatable by
/// identity (EhPanda's `processingRequests.firstIndex(of: request)`).
open class VNRequest: _WebObjectBase, VNRequestResults {
    public var _observations: [VNObservation]?
    public let completionHandler: VNRequestCompletionHandler?
    public var revision = 1
    public var usesCPUOnly = false
    public var preferBackgroundProcessing = false

    open class var supportedRevisions: IndexSet { IndexSet(integer: 1) }
    open class var defaultRevision: Int { 1 }
    open class var currentRevision: Int { 1 }

    public override init() {
        completionHandler = nil
        super.init()
    }

    public init(completionHandler: VNRequestCompletionHandler?) {
        self.completionHandler = completionHandler
        super.init()
    }

    /// Stops the request; one that has not run keeps no results.
    open func cancel() {}

    func finish(with error: any Error) {
        _observations = nil
        completionHandler?(self, error)
    }
}

#if !canImport(ObjectiveC)
// Without the Objective-C runtime the base is a plain class: equal when the same request.
extension VNRequest: Equatable {
    public static func == (lhs: VNRequest, rhs: VNRequest) -> Bool { lhs === rhs }
}
#endif

/// A request on an image, limited to a region of it.
open class VNImageBasedRequest: VNRequest {
    /// The region to analyse, in normalised coordinates: the whole image by default.
    public var regionOfInterest = VNNormalizedIdentityRect
}

public enum VNRequestTextRecognitionLevel: Int, Sendable {
    case accurate = 0
    case fast = 1
}

/// Finds and reads text.
open class VNRecognizeTextRequest: VNImageBasedRequest, VNTypedRequestResults {
    public typealias ResultObservation = VNRecognizedTextObservation

    public var recognitionLevel: VNRequestTextRecognitionLevel = .accurate
    public var usesLanguageCorrection = true
    public var automaticallyDetectsLanguage = false
    public var recognitionLanguages: [String] = ["en-US"]
    public var customWords: [String] = []
    public var minimumTextHeight: Float = 0

    /// The languages the recognizer reads; a page has no recognizer, so none.
    public func supportedRecognitionLanguages() throws -> [String] { [] }

    public class func supportedRecognitionLanguages(for recognitionLevel: VNRequestTextRecognitionLevel,
                                                    revision requestRevision: Int) throws -> [String] { [] }
}

/// Finds regions of text, without reading them.
open class VNDetectTextRectanglesRequest: VNImageBasedRequest, VNTypedRequestResults {
    public typealias ResultObservation = VNTextObservation
    public var reportCharacterBoxes = false
}

/// Finds barcodes.
open class VNDetectBarcodesRequest: VNImageBasedRequest, VNTypedRequestResults {
    public typealias ResultObservation = VNBarcodeObservation
    public var symbologies: [VNBarcodeSymbology] = VNBarcodeSymbology.all
    public var coalesceCompositeSymbologies = false

    public func supportedSymbologies() throws -> [VNBarcodeSymbology] { VNBarcodeSymbology.all }
    public class var supportedSymbologies: [VNBarcodeSymbology] { VNBarcodeSymbology.all }
}

/// Finds faces.
open class VNDetectFaceRectanglesRequest: VNImageBasedRequest, VNTypedRequestResults {
    public typealias ResultObservation = VNFaceObservation
}

/// Finds rectangles.
open class VNDetectRectanglesRequest: VNImageBasedRequest, VNTypedRequestResults {
    public typealias ResultObservation = VNRectangleObservation
    public var minimumAspectRatio: VNAspectRatio = 0.5
    public var maximumAspectRatio: VNAspectRatio = 0.5
    public var quadratureTolerance: VNDegrees = 30
    public var minimumSize: Float = 0.2
    public var minimumConfidence: VNConfidence = 0
    public var maximumObservations = 1
}

public typealias VNAspectRatio = Float
public typealias VNDegrees = Float

// MARK: - Handlers

/// An option for a request handler.
public struct VNImageOption: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let properties = VNImageOption(rawValue: "VNImageOptionProperties")
    public static let cameraIntrinsics = VNImageOption(rawValue: "VNImageOptionCameraIntrinsics")
    public static let ciContext = VNImageOption(rawValue: "VNImageOptionCIContext")
}

func unsupportedRequestError() -> NSError {
    NSError(domain: VNErrorDomain, code: VNErrorCode.unsupportedRequest.rawValue,
            userInfo: [NSLocalizedDescriptionKey: "Vision requests can't run in a web browser."])
}

/// Performs requests on one image.
public final class VNImageRequestHandler {
    public init(cgImage image: CGImage, options: [VNImageOption: Any] = [:]) {}
    public init(cgImage image: CGImage, orientation: CGImagePropertyOrientation, options: [VNImageOption: Any] = [:]) {}
    public init(ciImage image: CIImage, options: [VNImageOption: Any] = [:]) {}
    public init(ciImage image: CIImage, orientation: CGImagePropertyOrientation, options: [VNImageOption: Any] = [:]) {}
    public init(url imageURL: URL, options: [VNImageOption: Any] = [:]) {}
    public init(url imageURL: URL, orientation: CGImagePropertyOrientation, options: [VNImageOption: Any] = [:]) {}
    public init(data imageData: Data, options: [VNImageOption: Any] = [:]) {}
    public init(data imageData: Data, orientation: CGImagePropertyOrientation, options: [VNImageOption: Any] = [:]) {}

    /// Runs the requests. A page has no analysis to run them with, so each request's completion
    /// handler gets Vision's `unsupportedRequest` error, which this throws too.
    public func perform(_ requests: [VNRequest]) throws {
        let error = unsupportedRequestError()
        // Stub only (SwiftUI Web): a page has no Vision models to read text, barcodes, faces or rectangles.
        _WebStub.pageOnly("VNImageRequestHandler.perform(_:)", "each request finishes with .unsupportedRequest and no results, and it throws that error")
        for request in requests { request.finish(with: error) }
        if !requests.isEmpty { throw error }
    }
}

/// Performs requests on a sequence of images.
public final class VNSequenceRequestHandler {
    public init() {}

    public func perform(_ requests: [VNRequest], on image: CGImage) throws {
        try perform(requests)
    }

    public func perform(_ requests: [VNRequest], on image: CGImage, orientation: CGImagePropertyOrientation) throws {
        try perform(requests)
    }

    public func perform(_ requests: [VNRequest], on image: CIImage) throws {
        try perform(requests)
    }

    public func perform(_ requests: [VNRequest], on image: CIImage, orientation: CGImagePropertyOrientation) throws {
        try perform(requests)
    }

    private func perform(_ requests: [VNRequest]) throws {
        let error = unsupportedRequestError()
        // Stub only (SwiftUI Web): a page has no Vision models to read text, barcodes, faces or rectangles.
        _WebStub.pageOnly("VNSequenceRequestHandler.perform(_:on:)", "each request finishes with .unsupportedRequest and no results, and it throws that error")
        for request in requests { request.finish(with: error) }
        if !requests.isEmpty { throw error }
    }
}
#endif
