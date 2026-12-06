// The units a measurement parameter can default to, one enumeration per kind of measurement, as
// `@Parameter(title: "Distance", defaultUnit: .miles)` names them. On the web a parameter keeps
// its default unit and its two flags for the app to read; nothing converts or shows a value in
// another unit, since no Shortcuts editor shows the parameter. Every kind declares its units;
// the kinds whose Foundation unit class the web has (length, mass, speed and the others below)
// also take a default unit when the parameter is made.
import WebFoundation
#if !os(WASI)
import Foundation
#endif
import SwiftUI

extension IntentParameter {
    /// The units of an acceleration parameter.
    public enum Acceleration: String, Hashable, CaseIterable, Sendable {
        case gravity, metersPerSecondSquared
    }

    /// The units of an angle parameter.
    public enum Angle: String, Hashable, CaseIterable, Sendable {
        case arcMinutes, arcSeconds, degrees, gradians, radians, revolutions
    }

    /// The units of an area parameter.
    public enum Area: String, Hashable, CaseIterable, Sendable {
        case acres, ares, hectares, squareCentimeters, squareFeet, squareInches, squareKilometers, squareMegameters, squareMeters, squareMicrometers, squareMiles, squareMillimeters, squareNanometers, squareYards
    }

    /// The units of a concentration mass parameter.
    public enum ConcentrationMass: String, Hashable, CaseIterable, Sendable {
        case gramsPerLiter, milligramsPerDeciliter
    }

    /// The units of a dispersion parameter.
    public enum Dispersion: String, Hashable, CaseIterable, Sendable {
        case partsPerMillion
    }

    /// The units of a duration parameter.
    public enum Duration: String, Hashable, CaseIterable, Sendable {
        case hours, microseconds, milliseconds, minutes, nanoseconds, picoseconds, seconds
    }

    /// The units of an electric charge parameter.
    public enum ElectricCharge: String, Hashable, CaseIterable, Sendable {
        case ampereHours, coulombs, kiloampereHours, megaampereHours, microampereHours, milliampereHours
    }

    /// The units of an electric current parameter.
    public enum ElectricCurrent: String, Hashable, CaseIterable, Sendable {
        case amperes, kiloamperes, megaamperes, microamperes, milliamperes
    }

    /// The units of an electric potential difference parameter.
    public enum ElectricPotentialDifference: String, Hashable, CaseIterable, Sendable {
        case kilovolts, megavolts, microvolts, millivolts, volts
    }

    /// The units of an electric resistance parameter.
    public enum ElectricResistance: String, Hashable, CaseIterable, Sendable {
        case kiloohms, megaohms, microohms, milliohms, ohms
    }

    /// The units of an energy parameter.
    public enum Energy: String, Hashable, CaseIterable, Sendable {
        case calories, joules, kilocalories, kilojoules, kilowattHours
    }

    /// The units of a frequency parameter.
    public enum Frequency: String, Hashable, CaseIterable, Sendable {
        case framesPerSecond, gigahertz, hertz, kilohertz, megahertz, microhertz, millihertz, nanohertz, terahertz
    }

    /// The units of a fuel efficiency parameter.
    public enum FuelEfficiency: String, Hashable, CaseIterable, Sendable {
        case litersPer100Kilometers, milesPerGallon, milesPerImperialGallon
    }

    /// The units of an illuminance parameter.
    public enum Illuminance: String, Hashable, CaseIterable, Sendable {
        case lux
    }

    /// The units of an information storage parameter.
    public enum InformationStorage: String, Hashable, CaseIterable, Sendable {
        case bits, bytes, exabits, exabytes, exbibits, exbibytes, gibibits, gibibytes, gigabits, gigabytes, kibibits, kibibytes, kilobits, kilobytes, mebibits, mebibytes, megabits, megabytes, nibbles, pebibits, pebibytes, petabits, petabytes, tebibits, tebibytes, terabits, terabytes, yobibits, yobibytes, yottabits, yottabytes, zebibits, zebibytes, zettabits, zettabytes
    }

    /// The units of a length parameter.
    public enum Length: String, Hashable, CaseIterable, Sendable {
        case astronomicalUnits, centimeters, decameters, decimeters, fathoms, feet, furlongs, hectometers, inches, kilometers, lightyears, megameters, meters, micrometers, miles, millimeters, nanometers, nauticalMiles, parsecs, picometers, scandinavianMiles, yards
    }

    /// The units of a mass parameter.
    public enum Mass: String, Hashable, CaseIterable, Sendable {
        case carats, centigrams, decigrams, grams, kilograms, metricTons, micrograms, milligrams, nanograms, ounces, ouncesTroy, picograms, pounds, shortTons, slugs, stones
    }

    /// How a place parameter shows its place.
    public enum PlacemarkDisplayStyle: String, Hashable, CaseIterable, Sendable {
        case address
    }

    /// The units of a power parameter.
    public enum Power: String, Hashable, CaseIterable, Sendable {
        case femtowatts, gigawatts, horsepower, kilowatts, megawatts, microwatts, milliwatts, nanowatts, picowatts, terawatts, watts
    }

    /// The units of a pressure parameter.
    public enum Pressure: String, Hashable, CaseIterable, Sendable {
        case bars, gigapascals, hectopascals, inchesOfMercury, kilopascals, megapascals, millibars, millimetersOfMercury, newtonsPerMetersSquared, poundsForcePerSquareInch
    }

    /// The units of a speed parameter.
    public enum Speed: String, Hashable, CaseIterable, Sendable {
        case kilometersPerHour, knots, metersPerSecond, milesPerHour
    }

    /// The units of a temperature parameter.
    public enum Temperature: String, Hashable, CaseIterable, Sendable {
        case celsius, fahrenheit, kelvin
    }

    /// The units of a volume parameter.
    public enum Volume: String, Hashable, CaseIterable, Sendable {
        case acreFeet, bushels, centiliters, cubicCentimeters, cubicDecimeters, cubicFeet, cubicInches, cubicKilometers, cubicMeters, cubicMiles, cubicMillimeters, cubicYards, cups, deciliters, fluidOunces, gallons, imperialFluidOunces, imperialGallons, imperialPints, imperialQuarts, imperialTablespoons, imperialTeaspoons, kiloliters, liters, megaliters, metricCups, milliliters, pints, quarts, tablespoons, teaspoons
    }
}

/// A measurement an intent parameter can hold, by its kind of unit.
public protocol _MeasurementIntentValue {
    associatedtype UnitType: Unit
}

extension Measurement: _MeasurementIntentValue {}

extension IntentParameter {
    /// Keeps a measurement parameter's default unit and flags.
    fileprivate func measure<U: RawRepresentable>(_ unit: U, adjustForLocale: Bool, negatives: Bool) where U.RawValue == String {
        defaultUnitName = unit.rawValue
        unitAdjustForLocale = adjustForLocale
        supportsNegativeNumbers = negatives
    }
}

extension IntentParameter where Value.ValueType: _MeasurementIntentValue, Value.ValueType.UnitType == UnitAcceleration {
    public convenience init(title: LocalizedStringResource = "", description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil,
                            defaultUnit: Acceleration, defaultUnitAdjustForLocale: Bool = true, supportsNegativeNumbers: Bool = true,
                            requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        self.init(title: title, description: description, default: defaultValue, requestValueDialog: requestValueDialog, inputConnectionBehavior: inputConnectionBehavior)
        measure(defaultUnit, adjustForLocale: defaultUnitAdjustForLocale, negatives: supportsNegativeNumbers)
    }
}

extension IntentParameter where Value.ValueType: _MeasurementIntentValue, Value.ValueType.UnitType == UnitAngle {
    public convenience init(title: LocalizedStringResource = "", description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil,
                            defaultUnit: Angle, defaultUnitAdjustForLocale: Bool = true, supportsNegativeNumbers: Bool = true,
                            requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        self.init(title: title, description: description, default: defaultValue, requestValueDialog: requestValueDialog, inputConnectionBehavior: inputConnectionBehavior)
        measure(defaultUnit, adjustForLocale: defaultUnitAdjustForLocale, negatives: supportsNegativeNumbers)
    }
}

extension IntentParameter where Value.ValueType: _MeasurementIntentValue, Value.ValueType.UnitType == UnitArea {
    public convenience init(title: LocalizedStringResource = "", description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil,
                            defaultUnit: Area, defaultUnitAdjustForLocale: Bool = true, supportsNegativeNumbers: Bool = true,
                            requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        self.init(title: title, description: description, default: defaultValue, requestValueDialog: requestValueDialog, inputConnectionBehavior: inputConnectionBehavior)
        measure(defaultUnit, adjustForLocale: defaultUnitAdjustForLocale, negatives: supportsNegativeNumbers)
    }
}

extension IntentParameter where Value.ValueType: _MeasurementIntentValue, Value.ValueType.UnitType == UnitDuration {
    public convenience init(title: LocalizedStringResource = "", description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil,
                            defaultUnit: Duration, defaultUnitAdjustForLocale: Bool = true, supportsNegativeNumbers: Bool = true,
                            requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        self.init(title: title, description: description, default: defaultValue, requestValueDialog: requestValueDialog, inputConnectionBehavior: inputConnectionBehavior)
        measure(defaultUnit, adjustForLocale: defaultUnitAdjustForLocale, negatives: supportsNegativeNumbers)
    }
}

extension IntentParameter where Value.ValueType: _MeasurementIntentValue, Value.ValueType.UnitType == UnitEnergy {
    public convenience init(title: LocalizedStringResource = "", description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil,
                            defaultUnit: Energy, defaultUnitAdjustForLocale: Bool = true, supportsNegativeNumbers: Bool = true,
                            requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        self.init(title: title, description: description, default: defaultValue, requestValueDialog: requestValueDialog, inputConnectionBehavior: inputConnectionBehavior)
        measure(defaultUnit, adjustForLocale: defaultUnitAdjustForLocale, negatives: supportsNegativeNumbers)
    }
}

extension IntentParameter where Value.ValueType: _MeasurementIntentValue, Value.ValueType.UnitType == UnitFrequency {
    public convenience init(title: LocalizedStringResource = "", description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil,
                            defaultUnit: Frequency, defaultUnitAdjustForLocale: Bool = true, supportsNegativeNumbers: Bool = true,
                            requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        self.init(title: title, description: description, default: defaultValue, requestValueDialog: requestValueDialog, inputConnectionBehavior: inputConnectionBehavior)
        measure(defaultUnit, adjustForLocale: defaultUnitAdjustForLocale, negatives: supportsNegativeNumbers)
    }
}

extension IntentParameter where Value.ValueType: _MeasurementIntentValue, Value.ValueType.UnitType == UnitInformationStorage {
    public convenience init(title: LocalizedStringResource = "", description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil,
                            defaultUnit: InformationStorage, defaultUnitAdjustForLocale: Bool = true, supportsNegativeNumbers: Bool = true,
                            requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        self.init(title: title, description: description, default: defaultValue, requestValueDialog: requestValueDialog, inputConnectionBehavior: inputConnectionBehavior)
        measure(defaultUnit, adjustForLocale: defaultUnitAdjustForLocale, negatives: supportsNegativeNumbers)
    }
}

extension IntentParameter where Value.ValueType: _MeasurementIntentValue, Value.ValueType.UnitType == UnitLength {
    public convenience init(title: LocalizedStringResource = "", description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil,
                            defaultUnit: Length, defaultUnitAdjustForLocale: Bool = true, supportsNegativeNumbers: Bool = true,
                            requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        self.init(title: title, description: description, default: defaultValue, requestValueDialog: requestValueDialog, inputConnectionBehavior: inputConnectionBehavior)
        measure(defaultUnit, adjustForLocale: defaultUnitAdjustForLocale, negatives: supportsNegativeNumbers)
    }
}

extension IntentParameter where Value.ValueType: _MeasurementIntentValue, Value.ValueType.UnitType == UnitMass {
    public convenience init(title: LocalizedStringResource = "", description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil,
                            defaultUnit: Mass, defaultUnitAdjustForLocale: Bool = true, supportsNegativeNumbers: Bool = true,
                            requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        self.init(title: title, description: description, default: defaultValue, requestValueDialog: requestValueDialog, inputConnectionBehavior: inputConnectionBehavior)
        measure(defaultUnit, adjustForLocale: defaultUnitAdjustForLocale, negatives: supportsNegativeNumbers)
    }
}

extension IntentParameter where Value.ValueType: _MeasurementIntentValue, Value.ValueType.UnitType == UnitPower {
    public convenience init(title: LocalizedStringResource = "", description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil,
                            defaultUnit: Power, defaultUnitAdjustForLocale: Bool = true, supportsNegativeNumbers: Bool = true,
                            requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        self.init(title: title, description: description, default: defaultValue, requestValueDialog: requestValueDialog, inputConnectionBehavior: inputConnectionBehavior)
        measure(defaultUnit, adjustForLocale: defaultUnitAdjustForLocale, negatives: supportsNegativeNumbers)
    }
}

extension IntentParameter where Value.ValueType: _MeasurementIntentValue, Value.ValueType.UnitType == UnitPressure {
    public convenience init(title: LocalizedStringResource = "", description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil,
                            defaultUnit: Pressure, defaultUnitAdjustForLocale: Bool = true, supportsNegativeNumbers: Bool = true,
                            requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        self.init(title: title, description: description, default: defaultValue, requestValueDialog: requestValueDialog, inputConnectionBehavior: inputConnectionBehavior)
        measure(defaultUnit, adjustForLocale: defaultUnitAdjustForLocale, negatives: supportsNegativeNumbers)
    }
}

extension IntentParameter where Value.ValueType: _MeasurementIntentValue, Value.ValueType.UnitType == UnitSpeed {
    public convenience init(title: LocalizedStringResource = "", description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil,
                            defaultUnit: Speed, defaultUnitAdjustForLocale: Bool = true, supportsNegativeNumbers: Bool = true,
                            requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        self.init(title: title, description: description, default: defaultValue, requestValueDialog: requestValueDialog, inputConnectionBehavior: inputConnectionBehavior)
        measure(defaultUnit, adjustForLocale: defaultUnitAdjustForLocale, negatives: supportsNegativeNumbers)
    }
}

extension IntentParameter where Value.ValueType: _MeasurementIntentValue, Value.ValueType.UnitType == UnitTemperature {
    public convenience init(title: LocalizedStringResource = "", description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil,
                            defaultUnit: Temperature, defaultUnitAdjustForLocale: Bool = true, supportsNegativeNumbers: Bool = true,
                            requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        self.init(title: title, description: description, default: defaultValue, requestValueDialog: requestValueDialog, inputConnectionBehavior: inputConnectionBehavior)
        measure(defaultUnit, adjustForLocale: defaultUnitAdjustForLocale, negatives: supportsNegativeNumbers)
    }
}

extension IntentParameter where Value.ValueType: _MeasurementIntentValue, Value.ValueType.UnitType == UnitVolume {
    public convenience init(title: LocalizedStringResource = "", description: LocalizedStringResource? = nil, default defaultValue: Value.UnwrappedType? = nil,
                            defaultUnit: Volume, defaultUnitAdjustForLocale: Bool = true, supportsNegativeNumbers: Bool = true,
                            requestValueDialog: IntentDialog? = nil, inputConnectionBehavior: InputConnectionBehavior = .default) {
        self.init(title: title, description: description, default: defaultValue, requestValueDialog: requestValueDialog, inputConnectionBehavior: inputConnectionBehavior)
        measure(defaultUnit, adjustForLocale: defaultUnitAdjustForLocale, negatives: supportsNegativeNumbers)
    }
}
