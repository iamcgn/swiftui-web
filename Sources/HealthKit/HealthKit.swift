// HealthKit on the web (GoCycling's health sync): a page has no health store, so health data is
// not available, as on an iPad without the Health app. Apps check `isHealthDataAvailable()`
// first; a request for permission or a save made anyway fails, after the call returns, with
// `HKError.errorHealthDataUnavailable`, and queries find nothing. The types, identifiers,
// units and quantities are Apple's, so an app builds its samples as it does on a phone, and a
// quantity converts between units of one kind (meters and miles, kilocalories and kilojoules).
// The health store is a stub only in a browser and the desktop app, since neither has the Health
// app's store: each call that asks it warns once in the console (`_WebStub`) and answers as above.
#if os(WASI)
@_exported import WebFoundation
import WebCoreData   // NSPredicate and NSSortDescriptor, which Apple's Foundation declares
#else
import Foundation
import WebFoundation   // _WebStub
#endif

// MARK: - Errors

/// HealthKit's errors.
public struct HKError: CustomNSError, Hashable, @unchecked Sendable {
    public enum Code: Int, Sendable {
        case errorHealthDataUnavailable = 1
        case errorHealthDataRestricted = 2
        case errorInvalidArgument = 3
        case errorAuthorizationDenied = 4
        case errorAuthorizationNotDetermined = 5
        case errorDatabaseInaccessible = 6
        case errorUserCanceled = 7
        case errorAnotherWorkoutSessionStarted = 8
        case errorUserExitedWorkoutSession = 9
        case errorRequiredAuthorizationDenied = 10
        case errorNoData = 11
        case errorWorkoutActivityNotAllowed = 12
        case errorDataSizeExceeded = 13
        case errorBackgroundWorkoutSessionNotAllowed = 14
        case errorNotPermissibleForGuestUserMode = 15
    }

    public static var errorDomain: String { "com.apple.healthkit" }
    public static let errorHealthDataUnavailable = Code.errorHealthDataUnavailable
    public static let errorAuthorizationDenied = Code.errorAuthorizationDenied
    public static let errorAuthorizationNotDetermined = Code.errorAuthorizationNotDetermined
    public static let errorNoData = Code.errorNoData

    public let code: Code
    public var errorCode: Int { code.rawValue }
    public var errorUserInfo: [String: Any] { [NSLocalizedDescriptionKey: "Health data is unavailable on this device"] }

    public init(_ code: Code) { self.code = code }

    public static func == (lhs: HKError, rhs: HKError) -> Bool { lhs.code == rhs.code }
    public func hash(into hasher: inout Hasher) { hasher.combine(code) }
}

// MARK: - Identifiers

/// The kinds of quantity HealthKit records.
public struct HKQuantityTypeIdentifier: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }

    public static let stepCount = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierStepCount")
    public static let distanceWalkingRunning = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierDistanceWalkingRunning")
    public static let distanceCycling = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierDistanceCycling")
    public static let distanceSwimming = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierDistanceSwimming")
    public static let distanceWheelchair = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierDistanceWheelchair")
    public static let distanceDownhillSnowSports = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierDistanceDownhillSnowSports")
    public static let flightsClimbed = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierFlightsClimbed")
    public static let activeEnergyBurned = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierActiveEnergyBurned")
    public static let basalEnergyBurned = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierBasalEnergyBurned")
    public static let appleExerciseTime = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierAppleExerciseTime")
    public static let appleStandTime = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierAppleStandTime")
    public static let heartRate = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierHeartRate")
    public static let restingHeartRate = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierRestingHeartRate")
    public static let walkingHeartRateAverage = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierWalkingHeartRateAverage")
    public static let heartRateVariabilitySDNN = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierHeartRateVariabilitySDNN")
    public static let oxygenSaturation = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierOxygenSaturation")
    public static let respiratoryRate = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierRespiratoryRate")
    public static let vo2Max = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierVO2Max")
    public static let bodyMass = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierBodyMass")
    public static let bodyMassIndex = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierBodyMassIndex")
    public static let bodyFatPercentage = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierBodyFatPercentage")
    public static let leanBodyMass = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierLeanBodyMass")
    public static let height = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierHeight")
    public static let bodyTemperature = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierBodyTemperature")
    public static let bloodPressureSystolic = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierBloodPressureSystolic")
    public static let bloodPressureDiastolic = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierBloodPressureDiastolic")
    public static let bloodGlucose = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierBloodGlucose")
    public static let dietaryEnergyConsumed = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierDietaryEnergyConsumed")
    public static let dietaryWater = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierDietaryWater")
    public static let dietaryCaffeine = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierDietaryCaffeine")
    public static let dietaryProtein = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierDietaryProtein")
    public static let dietaryCarbohydrates = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierDietaryCarbohydrates")
    public static let dietaryFatTotal = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierDietaryFatTotal")
    public static let dietarySugar = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierDietarySugar")
    public static let mindfulSession = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierMindfulSession")
    public static let walkingSpeed = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierWalkingSpeed")
    public static let cyclingSpeed = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierCyclingSpeed")
    public static let cyclingPower = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierCyclingPower")
    public static let cyclingCadence = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierCyclingCadence")
    public static let runningSpeed = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierRunningSpeed")
    public static let environmentalAudioExposure = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierEnvironmentalAudioExposure")
    public static let headphoneAudioExposure = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierHeadphoneAudioExposure")
    public static let timeInDaylight = HKQuantityTypeIdentifier("HKQuantityTypeIdentifierTimeInDaylight")
}

/// The kinds of category sample HealthKit records.
public struct HKCategoryTypeIdentifier: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }

    public static let sleepAnalysis = HKCategoryTypeIdentifier("HKCategoryTypeIdentifierSleepAnalysis")
    public static let mindfulSession = HKCategoryTypeIdentifier("HKCategoryTypeIdentifierMindfulSession")
    public static let appleStandHour = HKCategoryTypeIdentifier("HKCategoryTypeIdentifierAppleStandHour")
    public static let highHeartRateEvent = HKCategoryTypeIdentifier("HKCategoryTypeIdentifierHighHeartRateEvent")
    public static let lowHeartRateEvent = HKCategoryTypeIdentifier("HKCategoryTypeIdentifierLowHeartRateEvent")
    public static let toothbrushingEvent = HKCategoryTypeIdentifier("HKCategoryTypeIdentifierToothbrushingEvent")
    public static let handwashingEvent = HKCategoryTypeIdentifier("HKCategoryTypeIdentifierHandwashingEvent")
}

/// The characteristics of a person HealthKit keeps.
public struct HKCharacteristicTypeIdentifier: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }

    public static let biologicalSex = HKCharacteristicTypeIdentifier("HKCharacteristicTypeIdentifierBiologicalSex")
    public static let bloodType = HKCharacteristicTypeIdentifier("HKCharacteristicTypeIdentifierBloodType")
    public static let dateOfBirth = HKCharacteristicTypeIdentifier("HKCharacteristicTypeIdentifierDateOfBirth")
    public static let fitzpatrickSkinType = HKCharacteristicTypeIdentifier("HKCharacteristicTypeIdentifierFitzpatrickSkinType")
    public static let wheelchairUse = HKCharacteristicTypeIdentifier("HKCharacteristicTypeIdentifierWheelchairUse")
    public static let activityMoveMode = HKCharacteristicTypeIdentifier("HKCharacteristicTypeIdentifierActivityMoveMode")
}

// MARK: - Types

/// A kind of data HealthKit keeps. Two types are equal when their identifiers are.
open class HKObjectType: NSObject, @unchecked Sendable {
    /// The type's identifier, as Apple names it.
    public let identifier: String

    init(identifier: String) {
        self.identifier = identifier
        super.init()
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? HKObjectType else { return false }
        return type(of: other) == type(of: self) && other.identifier == identifier
    }
    open override var hash: Int { identifier.hashValue }
    open override var description: String { identifier }

    /// The quantity type for `identifier`.
    open class func quantityType(forIdentifier identifier: HKQuantityTypeIdentifier) -> HKQuantityType? {
        HKQuantityType(identifier)
    }
    /// The category type for `identifier`.
    open class func categoryType(forIdentifier identifier: HKCategoryTypeIdentifier) -> HKCategoryType? {
        HKCategoryType(identifier)
    }
    /// The characteristic type for `identifier`.
    open class func characteristicType(forIdentifier identifier: HKCharacteristicTypeIdentifier) -> HKCharacteristicType? {
        HKCharacteristicType(identifier: identifier.rawValue)
    }
    /// The type of workouts.
    open class func workoutType() -> HKWorkoutType { HKWorkoutType(identifier: "HKWorkoutTypeIdentifier") }
    /// The type of activity summaries.
    open class func activitySummaryType() -> HKActivitySummaryType { HKActivitySummaryType(identifier: "HKActivitySummaryTypeIdentifier") }
}

/// A kind of data a sample holds.
open class HKSampleType: HKObjectType, @unchecked Sendable {}

/// A kind of quantity: distance cycled, steps, heart rate.
open class HKQuantityType: HKSampleType, @unchecked Sendable {
    public convenience init(_ identifier: HKQuantityTypeIdentifier) { self.init(identifier: identifier.rawValue) }

    /// Whether amounts of this type are summed (distances, energy) rather than averaged.
    open var aggregationStyle: HKQuantityAggregationStyle {
        let averaged: Set<String> = Set([HKQuantityTypeIdentifier.heartRate, .restingHeartRate, .walkingHeartRateAverage,
                                     .heartRateVariabilitySDNN, .oxygenSaturation, .respiratoryRate, .vo2Max, .bodyMass,
                                     .bodyMassIndex, .bodyFatPercentage, .leanBodyMass, .height, .bodyTemperature,
                                     .bloodPressureSystolic, .bloodPressureDiastolic, .bloodGlucose, .walkingSpeed,
                                     .cyclingSpeed, .cyclingPower, .cyclingCadence, .runningSpeed].map(\.rawValue))
        return averaged.contains(identifier) ? .discreteArithmetic : .cumulative
    }

    /// Whether `unit` measures this type.
    open func `is`(compatibleWith unit: HKUnit) -> Bool { true }
}

/// A kind of category sample: sleep, mindful minutes.
open class HKCategoryType: HKSampleType, @unchecked Sendable {
    public convenience init(_ identifier: HKCategoryTypeIdentifier) { self.init(identifier: identifier.rawValue) }
}

/// A characteristic of a person: date of birth, blood type.
open class HKCharacteristicType: HKObjectType, @unchecked Sendable {}

/// The type of workouts.
open class HKWorkoutType: HKSampleType, @unchecked Sendable {}

/// The type of activity summaries.
open class HKActivitySummaryType: HKObjectType, @unchecked Sendable {}

/// How amounts of a quantity type combine.
public enum HKQuantityAggregationStyle: Int, Sendable {
    case cumulative = 0
    case discreteArithmetic = 1
    case discreteTemporallyWeighted = 2
    case discreteEquivalentContinuousLevel = 3
}

// MARK: - Units and quantities

/// A unit of measure: a kind (length, mass, energy, time, count) and how many base units one is.
open class HKUnit: NSObject, @unchecked Sendable {
    enum Dimension: Hashable { case length, mass, energy, time, count, temperature, other(String) }

    /// The unit as HealthKit writes it ("m", "mi", "kcal").
    public let unitString: String
    let dimension: Dimension
    /// How many of the dimension's base unit (meter, gram, joule, second) one of this is.
    let factor: Double

    init(unitString: String, dimension: Dimension, factor: Double) {
        self.unitString = unitString
        self.dimension = dimension
        self.factor = factor
        super.init()
    }

    /// The unit `string` names ("m", "km", "mi", "kg", "lb", "kcal", "min", "count").
    public convenience init(from string: String) {
        let known = HKUnit.known[string]
        self.init(unitString: string, dimension: known?.0 ?? .other(string), factor: known?.1 ?? 1)
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? HKUnit else { return false }
        return other.dimension == dimension && other.factor == factor
    }
    open override var hash: Int { unitString.hashValue }
    open override var description: String { unitString }

    private static let known: [String: (Dimension, Double)] = [
        "m": (.length, 1), "cm": (.length, 0.01), "mm": (.length, 0.001), "km": (.length, 1000),
        "in": (.length, 0.0254), "ft": (.length, 0.3048), "yd": (.length, 0.9144), "mi": (.length, 1609.344),
        "g": (.mass, 1), "kg": (.mass, 1000), "mg": (.mass, 0.001), "lb": (.mass, 453.59237), "oz": (.mass, 28.349523125),
        "st": (.mass, 6350.29318),
        "J": (.energy, 1), "kJ": (.energy, 1000), "cal": (.energy, 4.184), "kcal": (.energy, 4184), "Cal": (.energy, 4184),
        "s": (.time, 1), "ms": (.time, 0.001), "min": (.time, 60), "hr": (.time, 3600), "d": (.time, 86400),
        "count": (.count, 1), "%": (.count, 0.01),
        "degC": (.temperature, 1),
    ]

    open class func meter() -> HKUnit { HKUnit(from: "m") }
    open class func meterUnit(with prefix: HKMetricPrefix) -> HKUnit { prefixed("m", .length, prefix) }
    open class func inch() -> HKUnit { HKUnit(from: "in") }
    open class func foot() -> HKUnit { HKUnit(from: "ft") }
    open class func yard() -> HKUnit { HKUnit(from: "yd") }
    open class func mile() -> HKUnit { HKUnit(from: "mi") }
    open class func gram() -> HKUnit { HKUnit(from: "g") }
    open class func gramUnit(with prefix: HKMetricPrefix) -> HKUnit { prefixed("g", .mass, prefix) }
    open class func pound() -> HKUnit { HKUnit(from: "lb") }
    open class func ounce() -> HKUnit { HKUnit(from: "oz") }
    open class func stone() -> HKUnit { HKUnit(from: "st") }
    open class func joule() -> HKUnit { HKUnit(from: "J") }
    open class func jouleUnit(with prefix: HKMetricPrefix) -> HKUnit { prefixed("J", .energy, prefix) }
    open class func kilocalorie() -> HKUnit { HKUnit(from: "kcal") }
    open class func smallCalorie() -> HKUnit { HKUnit(from: "cal") }
    open class func largeCalorie() -> HKUnit { HKUnit(from: "Cal") }
    open class func second() -> HKUnit { HKUnit(from: "s") }
    open class func secondUnit(with prefix: HKMetricPrefix) -> HKUnit { prefixed("s", .time, prefix) }
    open class func minute() -> HKUnit { HKUnit(from: "min") }
    open class func hour() -> HKUnit { HKUnit(from: "hr") }
    open class func day() -> HKUnit { HKUnit(from: "d") }
    open class func count() -> HKUnit { HKUnit(from: "count") }
    open class func percent() -> HKUnit { HKUnit(from: "%") }
    open class func degreeCelsius() -> HKUnit { HKUnit(from: "degC") }

    private class func prefixed(_ base: String, _ dimension: Dimension, _ prefix: HKMetricPrefix) -> HKUnit {
        HKUnit(unitString: prefix.symbol + base, dimension: dimension, factor: prefix.factor)
    }

    /// This unit divided by `unit` (meters per second, counts per minute).
    open func unitDivided(by unit: HKUnit) -> HKUnit {
        HKUnit(unitString: "\(unitString)/\(unit.unitString)", dimension: .other("\(dimension)/\(unit.dimension)"), factor: factor / unit.factor)
    }
    /// This unit times `unit`.
    open func unitMultiplied(by unit: HKUnit) -> HKUnit {
        HKUnit(unitString: "\(unitString)*\(unit.unitString)", dimension: .other("\(dimension)*\(unit.dimension)"), factor: factor * unit.factor)
    }
    /// One over this unit (per minute from minutes).
    open func reciprocal() -> HKUnit {
        HKUnit(unitString: "1/\(unitString)", dimension: .other("1/\(dimension)"), factor: 1 / factor)
    }
}

/// A metric prefix for a unit (kilo, centi, milli).
public enum HKMetricPrefix: Int, Sendable {
    case none = 0, femto = 13, pico = 1, nano = 2, micro = 3, milli = 4, centi = 5, deci = 6, deca = 7, hecto = 8, kilo = 9, mega = 10, giga = 11, tera = 12

    var factor: Double {
        switch self {
        case .none: 1
        case .femto: 1e-15
        case .pico: 1e-12
        case .nano: 1e-9
        case .micro: 1e-6
        case .milli: 1e-3
        case .centi: 1e-2
        case .deci: 1e-1
        case .deca: 1e1
        case .hecto: 1e2
        case .kilo: 1e3
        case .mega: 1e6
        case .giga: 1e9
        case .tera: 1e12
        }
    }

    var symbol: String {
        switch self {
        case .none: ""
        case .femto: "f"
        case .pico: "p"
        case .nano: "n"
        case .micro: "mc"
        case .milli: "m"
        case .centi: "c"
        case .deci: "d"
        case .deca: "da"
        case .hecto: "h"
        case .kilo: "k"
        case .mega: "M"
        case .giga: "G"
        case .tera: "T"
        }
    }
}

/// An amount in a unit, which reads out in any unit of the same kind.
open class HKQuantity: NSObject, @unchecked Sendable {
    let unit: HKUnit
    let value: Double

    public init(unit: HKUnit, doubleValue value: Double) {
        self.unit = unit
        self.value = value
        super.init()
    }

    /// Whether the quantity can be read in `unit`.
    open func `is`(compatibleWith unit: HKUnit) -> Bool { unit.dimension == self.unit.dimension }

    /// The amount in `unit`. Reading it in a unit of another kind is a programming error, as on a phone.
    open func doubleValue(for unit: HKUnit) -> Double {
        precondition(`is`(compatibleWith: unit), "\(self.unit.unitString) can't be read in \(unit.unitString)")
        if case .temperature = unit.dimension { return value }
        return value * self.unit.factor / unit.factor
    }

    /// Compares two amounts of the same kind.
    open func compare(_ quantity: HKQuantity) -> ComparisonResult {
        let other = quantity.doubleValue(for: unit)
        return value < other ? .orderedAscending : value > other ? .orderedDescending : .orderedSame
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? HKQuantity, `is`(compatibleWith: other.unit) else { return false }
        return compare(other) == .orderedSame
    }
    open override var hash: Int { unit.dimension.hashValue }
    open override var description: String { "\(value) \(unit.unitString)" }
}

// MARK: - Samples

/// Something HealthKit keeps: a sample, a workout.
open class HKObject: NSObject, @unchecked Sendable {
    public let uuid = UUID()
    public let metadata: [String: Any]?

    init(metadata: [String: Any]?) {
        self.metadata = metadata
        super.init()
    }
}

/// A piece of data over a stretch of time.
open class HKSample: HKObject, @unchecked Sendable {
    public let sampleType: HKSampleType
    public let startDate: Date
    public let endDate: Date

    init(sampleType: HKSampleType, startDate: Date, endDate: Date, metadata: [String: Any]?) {
        self.sampleType = sampleType
        self.startDate = startDate
        self.endDate = endDate
        super.init(metadata: metadata)
    }
}

/// An amount of a quantity type over a stretch of time: a ride's distance.
open class HKQuantitySample: HKSample, @unchecked Sendable {
    public let quantityType: HKQuantityType
    public let quantity: HKQuantity
    /// How many samples this one stands for.
    public let count = 1

    public init(type quantityType: HKQuantityType, quantity: HKQuantity, start startDate: Date, end endDate: Date,
                metadata: [String: Any]? = nil) {
        self.quantityType = quantityType
        self.quantity = quantity
        super.init(sampleType: quantityType, startDate: startDate, endDate: endDate, metadata: metadata)
    }
}

/// A category value over a stretch of time: a night's sleep.
open class HKCategorySample: HKSample, @unchecked Sendable {
    public let categoryType: HKCategoryType
    public let value: Int

    public init(type categoryType: HKCategoryType, value: Int, start startDate: Date, end endDate: Date,
                metadata: [String: Any]? = nil) {
        self.categoryType = categoryType
        self.value = value
        super.init(sampleType: categoryType, startDate: startDate, endDate: endDate, metadata: metadata)
    }
}

// MARK: - Store

/// Whether the app may write a type.
public enum HKAuthorizationStatus: Int, Sendable {
    case notDetermined = 0
    case sharingDenied = 1
    case sharingAuthorized = 2
}

/// Whether the app should ask for permission.
public enum HKAuthorizationRequestStatus: Int, Sendable {
    case unknown = 0
    case shouldRequest = 1
    case unnecessary = 2
}

/// The health store. A page has none: no health data is available, permission can't be asked
/// and nothing is saved.
open class HKHealthStore: NSObject, @unchecked Sendable {
    public override init() { super.init() }

    /// Whether this device keeps health data: never, on a page.
    open class func isHealthDataAvailable() -> Bool {
        // Stub only (SwiftUI Web): health data lives in the Health app's store on an iPhone or Apple Watch, which a page and the desktop app can't reach.
        _WebStub.used("HKHealthStore.isHealthDataAvailable()", "it is false")
        return false
    }

    /// Whether health records can be read: never, on a page.
    open func supportsHealthRecords() -> Bool {
        // Stub only (SwiftUI Web): health data lives in the Health app's store on an iPhone or Apple Watch, which a page and the desktop app can't reach.
        _WebStub.used("HKHealthStore.supportsHealthRecords()", "it is false")
        return false
    }

    /// Whether the app may write `type`: it hasn't been asked, and can't be.
    open func authorizationStatus(for type: HKObjectType) -> HKAuthorizationStatus {
        // Stub only (SwiftUI Web): health data lives in the Health app's store on an iPhone or Apple Watch, which a page and the desktop app can't reach.
        _WebStub.used("HKHealthStore.authorizationStatus(for:)", "it is .notDetermined")
        return .notDetermined
    }

    /// Asks for permission to write and read the types; the handler hears that it failed, as
    /// health data is unavailable, after this returns.
    open func requestAuthorization(toShare typesToShare: Set<HKSampleType>?, read typesToRead: Set<HKObjectType>?,
                                   completion: @escaping (Bool, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): health data lives in the Health app's store on an iPhone or Apple Watch, which a page and the desktop app can't reach.
        _WebStub.used("HKHealthStore.requestAuthorization(toShare:read:completion:)", "it fails with HKError.errorHealthDataUnavailable")
        later(completion)
    }

    /// Asks for permission to write and read the types: it throws, as health data is unavailable.
    open func requestAuthorization(toShare typesToShare: Set<HKSampleType>, read typesToRead: Set<HKObjectType>) async throws {
        // Stub only (SwiftUI Web): health data lives in the Health app's store on an iPhone or Apple Watch, which a page and the desktop app can't reach.
        _WebStub.used("HKHealthStore.requestAuthorization(toShare:read:completion:)", "it fails with HKError.errorHealthDataUnavailable")
        throw HKError(.errorHealthDataUnavailable)
    }

    /// Whether the app should ask for permission for the types: it can't tell.
    open func getRequestStatusForAuthorization(toShare typesToShare: Set<HKSampleType>, read typesToRead: Set<HKObjectType>,
                                               completion: @escaping (HKAuthorizationRequestStatus, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): health data lives in the Health app's store on an iPhone or Apple Watch, which a page and the desktop app can't reach.
        _WebStub.used("HKHealthStore.getRequestStatusForAuthorization(toShare:read:completion:)", "the answer is .unknown with HKError.errorHealthDataUnavailable")
        let carried = _Carried(completion)
        Task { @MainActor in carried.value(.unknown, HKError(.errorHealthDataUnavailable)) }
    }

    /// Saves a sample; the handler hears that it failed, after this returns.
    open func save(_ object: HKObject, withCompletion completion: @escaping (Bool, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): health data lives in the Health app's store on an iPhone or Apple Watch, which a page and the desktop app can't reach.
        _WebStub.used("HKHealthStore.save(_:withCompletion:)", "nothing is saved: it fails with HKError.errorHealthDataUnavailable")
        later(completion)
    }

    /// Saves samples; the handler hears that it failed, after this returns.
    open func save(_ objects: [HKObject], withCompletion completion: @escaping (Bool, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): health data lives in the Health app's store on an iPhone or Apple Watch, which a page and the desktop app can't reach.
        _WebStub.used("HKHealthStore.save(_:withCompletion:)", "nothing is saved: it fails with HKError.errorHealthDataUnavailable")
        later(completion)
    }

    /// Saves a sample: it throws, as health data is unavailable.
    open func save(_ object: HKObject) async throws {
        // Stub only (SwiftUI Web): health data lives in the Health app's store on an iPhone or Apple Watch, which a page and the desktop app can't reach.
        _WebStub.used("HKHealthStore.save(_:withCompletion:)", "nothing is saved: it fails with HKError.errorHealthDataUnavailable")
        throw HKError(.errorHealthDataUnavailable)
    }

    /// Deletes a sample; the handler hears that it failed, after this returns.
    open func delete(_ object: HKObject, withCompletion completion: @escaping (Bool, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): health data lives in the Health app's store on an iPhone or Apple Watch, which a page and the desktop app can't reach.
        _WebStub.used("HKHealthStore.delete(_:withCompletion:)", "nothing is deleted: it fails with HKError.errorHealthDataUnavailable")
        later(completion)
    }

    /// Runs a query: it finds nothing, and its handler hears that health data is unavailable.
    open func execute(_ query: HKQuery) {
        // Stub only (SwiftUI Web): health data lives in the Health app's store on an iPhone or Apple Watch, which a page and the desktop app can't reach.
        _WebStub.used("HKHealthStore.execute(_:)", "the query finds nothing and its handler gets HKError.errorHealthDataUnavailable")
        query._fail()
    }

    /// Stops a query; nothing runs.
    open func stop(_ query: HKQuery) {}

    private func later(_ completion: @escaping (Bool, (any Error)?) -> Void) {
        let carried = _Carried(completion)
        Task { @MainActor in carried.value(false, HKError(.errorHealthDataUnavailable)) }
    }
}

// MARK: - Queries

/// A question for the health store.
open class HKQuery: NSObject, @unchecked Sendable {
    public let objectType: HKObjectType?
    public let predicate: NSPredicate?

    init(objectType: HKObjectType?, predicate: NSPredicate?) {
        self.objectType = objectType
        self.predicate = predicate
        super.init()
    }

    /// Calls the query's handler with no results and the unavailable error.
    func _fail() {}

    /// A predicate for samples between two dates.
    open class func predicateForSamples(withStart startDate: Date?, end endDate: Date?, options: HKQueryOptions = []) -> NSPredicate {
        NSPredicate(value: true)
    }
}

/// How a date predicate matches samples.
public struct HKQueryOptions: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let strictStartDate = HKQueryOptions(rawValue: 1 << 0)
    public static let strictEndDate = HKQueryOptions(rawValue: 1 << 1)
}

/// The number of samples a query returns with no limit.
public let HKObjectQueryNoLimit = 0

/// A query for samples of a type.
open class HKSampleQuery: HKQuery, @unchecked Sendable {
    public typealias ResultsHandler = (HKSampleQuery, [HKSample]?, (any Error)?) -> Void
    public let limit: Int
    public let sortDescriptors: [NSSortDescriptor]?
    let resultsHandler: ResultsHandler

    public init(sampleType: HKSampleType, predicate: NSPredicate?, limit: Int, sortDescriptors: [NSSortDescriptor]?,
                resultsHandler: @escaping ResultsHandler) {
        self.limit = limit
        self.sortDescriptors = sortDescriptors
        self.resultsHandler = resultsHandler
        super.init(objectType: sampleType, predicate: predicate)
    }

    override func _fail() {
        let carried = _Carried((self, resultsHandler))
        Task { @MainActor in carried.value.1(carried.value.0, nil, HKError(.errorHealthDataUnavailable)) }
    }
}

/// Carries a value the caller hands over into a main-actor task.
final class _Carried<Value>: @unchecked Sendable {
    let value: Value
    init(_ value: Value) { self.value = value }
}
