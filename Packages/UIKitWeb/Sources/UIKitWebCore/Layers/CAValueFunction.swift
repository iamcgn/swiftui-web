// Value functions (Docs/elements/UIKit/Animation.md): a `transform` animation whose values are
// numbers, turned into a transform by a named function. The numbers interpolate, then the
// function makes the transform, so `rotateZ` from 0 to 2π turns a layer all the way round
// where mixing the two matrices would not move it, and `translate` with three numbers moves it
// along x, y and z.
#if os(WASI)
import WebFoundation   // NSNumber
#else
import Foundation
#endif

/// The names of Core Animation's value functions.
public struct CAValueFunctionName: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    /// A turn about x, y or z, from one number in radians.
    public static let rotateX = CAValueFunctionName(rawValue: "rotateX")
    public static let rotateY = CAValueFunctionName(rawValue: "rotateY")
    public static let rotateZ = CAValueFunctionName(rawValue: "rotateZ")
    /// A scale along x, y and z, from three numbers (one number scales all three).
    public static let scale = CAValueFunctionName(rawValue: "scale")
    /// A scale along one axis, from one number.
    public static let scaleX = CAValueFunctionName(rawValue: "scaleX")
    public static let scaleY = CAValueFunctionName(rawValue: "scaleY")
    public static let scaleZ = CAValueFunctionName(rawValue: "scaleZ")
    /// A translation along x, y and z, from up to three numbers (missing ones are 0).
    public static let translate = CAValueFunctionName(rawValue: "translate")
    /// A translation along one axis, from one number.
    public static let translateX = CAValueFunctionName(rawValue: "translateX")
    public static let translateY = CAValueFunctionName(rawValue: "translateY")
    public static let translateZ = CAValueFunctionName(rawValue: "translateZ")
}

/// A function that turns an animation's numbers into the transform it sets: give it to a
/// `transform` animation's `valueFunction`.
public final class CAValueFunction: @unchecked Sendable {
    public let name: CAValueFunctionName

    /// The function of that name; nil for a name Core Animation doesn't have.
    public init?(name: CAValueFunctionName) {
        let known: [CAValueFunctionName] = [.rotateX, .rotateY, .rotateZ, .scale, .scaleX, .scaleY, .scaleZ,
                                            .translate, .translateX, .translateY, .translateZ]
        guard known.contains(name) else { return nil }
        self.name = name
    }

    /// The transform for an animation value: a number, or an array of numbers for `scale` and
    /// `translate`. Nil when the value isn't numbers.
    func transform(from value: Any) -> LayerTransform? {
        guard let numbers = Self.numbers(value), let first = numbers.first else { return nil }
        let identity = LayerTransform(base: CATransform3DIdentity)
        func part(_ index: Int) -> LayerTransform { identity.setting(index, to: first) }
        switch name {
        case .rotateX: return part(LayerTransform.rotationX)
        case .rotateY: return part(LayerTransform.rotationY)
        case .rotateZ: return part(LayerTransform.rotationZ)
        case .scaleX: return part(LayerTransform.scaleX)
        case .scaleY: return part(LayerTransform.scaleY)
        case .scaleZ: return part(LayerTransform.scaleZ)
        case .translateX: return part(LayerTransform.translationX)
        case .translateY: return part(LayerTransform.translationY)
        case .translateZ: return part(LayerTransform.translationZ)
        case .scale:
            let scales = numbers.count >= 3 ? Array(numbers.prefix(3)) : [first, first, first]
            return identity.setting(LayerTransform.scaleX, to: scales[0])
                .setting(LayerTransform.scaleY, to: scales[1])
                .setting(LayerTransform.scaleZ, to: scales[2])
        default:
            let offsets = numbers + [0, 0]
            return identity.setting(LayerTransform.translationX, to: offsets[0])
                .setting(LayerTransform.translationY, to: offsets[1])
                .setting(LayerTransform.translationZ, to: offsets[2])
        }
    }

    /// A value's numbers: one number, or an array of them.
    static func numbers(_ value: Any) -> [Double]? {
        if let number = number(value) { return [number] }
        if let array = value as? [Any] {
            let numbers = array.compactMap(number)
            return numbers.count == array.count && !numbers.isEmpty ? numbers : nil
        }
        return nil
    }

    private static func number(_ value: Any) -> Double? {
        switch value {
        case let number as NSNumber: return number.doubleValue
        case let number as Double: return number
        case let number as CGFloat: return Double(number)
        case let number as Float: return Double(number)
        case let number as Int: return Double(number)
        default: return nil
        }
    }
}
