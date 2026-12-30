// Foundation's older length, mass and energy formatters on wasm, over MeasurementFormatter's
// unit names and number format (HealthKit-style apps show a run's distance, a weight or a
// meal's energy with them). The locale picks the unit for a value in meters, kilograms or joules:
// feet and miles, pounds in the United States, metres, kilograms and joules elsewhere; the
// thresholds between units are this module's choice (feet below a tenth of a mile, centimetres
// below a metre).
#if os(WASI)
import WebFoundation

/// The text of `value` in `unit` at `style`, through a measurement formatter.
private func _quantityText<D: Dimension>(_ value: Double, _ unit: D, style: MeasurementFormatter.UnitStyle,
                                         numberFormatter: NumberFormatter?, locale: Locale) -> String {
    let formatter = MeasurementFormatter()
    formatter.unitOptions = .providedUnit
    formatter.unitStyle = style
    formatter.locale = locale
    if let numberFormatter { formatter.numberFormatter = numberFormatter }
    return formatter.string(from: Measurement(value: value, unit: unit))
}

/// The unit's part of a formatted value ("km", "kilometer").
private func _unitPart(of text: String, value: Double, numberFormatter: NumberFormatter?) -> String {
    let formatter = numberFormatter ?? {
        let fallback = NumberFormatter()
        fallback.numberStyle = .decimal
        fallback.maximumFractionDigits = 3
        return fallback
    }()
    let number = formatter.string(from: NSNumber(value: value)) ?? ""
    guard !number.isEmpty, text.hasPrefix(number) else { return text }
    return String(text.dropFirst(number.count)).trimmingCharacters(in: .whitespaces)
}

private func _usesUSUnits(_ locale: Locale) -> Bool { ["US", "LR", "MM"].contains(locale.regionCode ?? "") }

/// Writes lengths ("5 km", "5 kilometers", "5km").
open class LengthFormatter: Formatter, @unchecked Sendable {
    public enum Unit: Int, Sendable {
        case millimeter = 8, centimeter = 9, meter = 11, kilometer = 14, inch = 1281, foot = 1282, yard = 1283, mile = 1284

        var dimension: UnitLength {
            switch self {
            case .millimeter: .millimeters
            case .centimeter: .centimeters
            case .meter: .meters
            case .kilometer: .kilometers
            case .inch: .inches
            case .foot: .feet
            case .yard: .yards
            case .mile: .miles
            }
        }
    }

    open var unitStyle: MeasurementFormatter.UnitStyle = .medium
    /// Whether a value in meters is a person's height ("5 ft, 9 in", "175 cm").
    open var isForPersonHeightUse = false
    open var numberFormatter: NumberFormatter!
    open var locale: Locale! = .autoupdatingCurrent

    public override init() { super.init() }

    open func string(fromValue value: Double, unit: Unit) -> String {
        _quantityText(value, unit.dimension, style: unitStyle, numberFormatter: numberFormatter, locale: locale ?? .current)
    }

    open func unitString(fromValue value: Double, unit: Unit) -> String {
        _unitPart(of: string(fromValue: value, unit: unit), value: value, numberFormatter: numberFormatter)
    }

    /// A length in meters, in the locale's unit for its size.
    open func string(fromMeters numberInMeters: Double) -> String {
        if isForPersonHeightUse, _usesUSUnits(locale ?? .current) {
            let totalInches = (abs(numberInMeters) / 0.0254).rounded()
            let feet = (totalInches / 12).rounded(.down), inches = totalInches - feet * 12
            let feetText = string(fromValue: feet, unit: .foot), inchText = string(fromValue: inches, unit: .inch)
            return unitStyle == .short ? "\(feetText) \(inchText)" : "\(feetText), \(inchText)"
        }
        let unit = _unit(forMeters: numberInMeters)
        return string(fromValue: Measurement(value: numberInMeters, unit: UnitLength.meters).converted(to: unit.dimension).value, unit: unit)
    }

    open func unitString(fromMeters numberInMeters: Double, usedUnit unitp: UnsafeMutablePointer<Unit>?) -> String {
        let unit = _unit(forMeters: numberInMeters)
        unitp?.pointee = unit
        let value = Measurement(value: numberInMeters, unit: UnitLength.meters).converted(to: unit.dimension).value
        return unitString(fromValue: value, unit: unit)
    }

    open override func string(for obj: Any?) -> String? {
        guard let number = obj as? NSNumber else { return nil }
        return string(fromMeters: number.doubleValue)
    }

    private func _unit(forMeters meters: Double) -> Unit {
        let size = abs(meters)
        if _usesUSUnits(locale ?? .current) {
            if isForPersonHeightUse { return .inch }
            return size < 160.9344 ? .foot : .mile
        }
        if isForPersonHeightUse || size < 1 { return .centimeter }
        return size < 1000 ? .meter : .kilometer
    }
}

/// Writes masses ("5 kg", "5 kilograms", "5kg").
open class MassFormatter: Formatter, @unchecked Sendable {
    public enum Unit: Int, Sendable {
        case gram = 11, kilogram = 14, ounce = 1537, pound = 1538, stone = 1539

        var dimension: UnitMass {
            switch self {
            case .gram: .grams
            case .kilogram: .kilograms
            case .ounce: .ounces
            case .pound: .pounds
            case .stone: .stones
            }
        }
    }

    open var unitStyle: MeasurementFormatter.UnitStyle = .medium
    /// Whether a value in kilograms is a person's weight.
    open var isForPersonMassUse = false
    open var numberFormatter: NumberFormatter!
    open var locale: Locale! = .autoupdatingCurrent

    public override init() { super.init() }

    open func string(fromValue value: Double, unit: Unit) -> String {
        _quantityText(value, unit.dimension, style: unitStyle, numberFormatter: numberFormatter, locale: locale ?? .current)
    }

    open func unitString(fromValue value: Double, unit: Unit) -> String {
        _unitPart(of: string(fromValue: value, unit: unit), value: value, numberFormatter: numberFormatter)
    }

    /// A mass in kilograms, in the locale's unit for its size.
    open func string(fromKilograms numberInKilograms: Double) -> String {
        let unit = _unit(forKilograms: numberInKilograms)
        return string(fromValue: Measurement(value: numberInKilograms, unit: UnitMass.kilograms).converted(to: unit.dimension).value, unit: unit)
    }

    open func unitString(fromKilograms numberInKilograms: Double, usedUnit unitp: UnsafeMutablePointer<Unit>?) -> String {
        let unit = _unit(forKilograms: numberInKilograms)
        unitp?.pointee = unit
        let value = Measurement(value: numberInKilograms, unit: UnitMass.kilograms).converted(to: unit.dimension).value
        return unitString(fromValue: value, unit: unit)
    }

    open override func string(for obj: Any?) -> String? {
        guard let number = obj as? NSNumber else { return nil }
        return string(fromKilograms: number.doubleValue)
    }

    private func _unit(forKilograms kilograms: Double) -> Unit {
        if _usesUSUnits(locale ?? .current) { return abs(kilograms) < 0.45359237 && !isForPersonMassUse ? .ounce : .pound }
        return abs(kilograms) < 1 && !isForPersonMassUse ? .gram : .kilogram
    }
}

/// Writes energies ("5 kJ", "5 kilojoules"); food energy in Calories ("250 Cal").
open class EnergyFormatter: Formatter, @unchecked Sendable {
    public enum Unit: Int, Sendable {
        case joule = 11, kilojoule = 14, calorie = 1793, kilocalorie = 1794

        var dimension: UnitEnergy {
            switch self {
            case .joule: .joules
            case .kilojoule: .kilojoules
            case .calorie: .calories
            case .kilocalorie: .kilocalories
            }
        }
    }

    open var unitStyle: MeasurementFormatter.UnitStyle = .medium
    /// Whether a value is food energy, written in Calories (kilocalories).
    open var isForFoodEnergyUse = false
    open var numberFormatter: NumberFormatter!
    open var locale: Locale! = .autoupdatingCurrent

    public override init() { super.init() }

    open func string(fromValue value: Double, unit: Unit) -> String {
        if isForFoodEnergyUse, unit == .kilocalorie {
            let number = _number(value)
            switch unitStyle {
            case .short: return number + "Cal"
            case .medium: return number + " Cal"
            case .long: return number + (value == 1 ? " Calorie" : " Calories")
            }
        }
        return _quantityText(value, unit.dimension, style: unitStyle, numberFormatter: numberFormatter, locale: locale ?? .current)
    }

    open func unitString(fromValue value: Double, unit: Unit) -> String {
        _unitPart(of: string(fromValue: value, unit: unit), value: value, numberFormatter: numberFormatter)
    }

    /// An energy in joules: food energy in Calories, other energy in kilojoules from a thousand.
    open func string(fromJoules numberInJoules: Double) -> String {
        let unit = _unit(forJoules: numberInJoules)
        return string(fromValue: Measurement(value: numberInJoules, unit: UnitEnergy.joules).converted(to: unit.dimension).value, unit: unit)
    }

    open func unitString(fromJoules numberInJoules: Double, usedUnit unitp: UnsafeMutablePointer<Unit>?) -> String {
        let unit = _unit(forJoules: numberInJoules)
        unitp?.pointee = unit
        let value = Measurement(value: numberInJoules, unit: UnitEnergy.joules).converted(to: unit.dimension).value
        return unitString(fromValue: value, unit: unit)
    }

    open override func string(for obj: Any?) -> String? {
        guard let number = obj as? NSNumber else { return nil }
        return string(fromJoules: number.doubleValue)
    }

    private func _unit(forJoules joules: Double) -> Unit {
        if isForFoodEnergyUse { return .kilocalorie }
        return abs(joules) < 1000 ? .joule : .kilojoule
    }

    private func _number(_ value: Double) -> String {
        let formatter = numberFormatter ?? {
            let fallback = NumberFormatter()
            fallback.numberStyle = .decimal
            fallback.maximumFractionDigits = 3
            return fallback
        }()
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }
}
#endif
