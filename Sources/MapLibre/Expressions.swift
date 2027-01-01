// The expression functions MapLibre adds to NSExpression (stepping, interpolating, matching,
// conditions, coalescing, the map's own variables) and each expression as MapLibre style JSON.
// Where NSExpression is Foundation's working one: Apple's, or WebCoreData's on wasm.
#if os(WASI) || canImport(Darwin)
@_exported import UIKit
#if os(WASI)
import WebCoreData
#endif

/// How an interpolating expression curves between stops.
public struct MLNExpressionInterpolationMode: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let linear = MLNExpressionInterpolationMode(rawValue: "linear")
    public static let exponential = MLNExpressionInterpolationMode(rawValue: "exponential")
    public static let cubicBezier = MLNExpressionInterpolationMode(rawValue: "cubic-bezier")
}

extension NSExpression {
    public static var zoomLevelVariable: NSExpression { NSExpression(forVariable: "zoomLevel") }
    public static var heatmapDensityVariable: NSExpression { NSExpression(forVariable: "heatmapDensity") }
    public static var lineProgressVariable: NSExpression { NSExpression(forVariable: "lineProgress") }
    public static var geometryTypeVariable: NSExpression { NSExpression(forVariable: "geometryType") }
    public static var featureIdentifierVariable: NSExpression { NSExpression(forVariable: "featureIdentifier") }
    public static var featureAttributesVariable: NSExpression { NSExpression(forVariable: "featureAttributes") }
    public static var featureAccumulatedVariable: NSExpression { NSExpression(forVariable: "featureAccumulated") }

    /// The output for the highest stop at or below the input, or `minimumExpression` below them all.
    public convenience init(forMLNStepping input: NSExpression, from minimumExpression: NSExpression, stops: NSExpression) {
        self.init(forFunction: "mgl_step:from:stops:", arguments: [input, minimumExpression, stops])
    }

    /// The output blended between the stops around the input.
    public convenience init(forMLNInterpolating input: NSExpression, curveType: MLNExpressionInterpolationMode,
                            parameters: NSExpression?, stops: NSExpression) {
        self.init(forFunction: "mgl_interpolate:withCurveType:parameters:stops:",
                  arguments: [input, NSExpression(forConstantValue: curveType.rawValue), parameters ?? NSExpression(forConstantValue: nil), stops])
    }

    /// The output paired with the input's value, or `defaultExpression` for any other value.
    public convenience init(forMLNMatchingKey input: NSExpression, in matched: [NSExpression: NSExpression], default defaultExpression: NSExpression) {
        let pairs = matched.sorted { "\($0.key)" < "\($1.key)" }.flatMap { [$0.key, $0.value] }
        self.init(forFunction: "MLN_MATCH", arguments: [input] + pairs + [defaultExpression])
    }

    /// One expression or the other, by a condition.
    public convenience init(forMLNConditional condition: NSPredicate, trueExpression: NSExpression, falseExpresssion: NSExpression) {
        self.init(forConditional: condition, trueExpression: trueExpression, falseExpression: falseExpresssion)
    }

    /// The first of the expressions that isn't null.
    public convenience init(forMLNCoalescing expressions: [NSExpression]) {
        self.init(forFunction: "mgl_coalesce:", arguments: [NSExpression(forAggregate: expressions)])
    }

    /// The expression as MapLibre style JSON.
    public var mgl_jsonExpressionObject: Any {
        switch expressionType {
        case .constantValue:
            return Self.json(constant: constantValue)
        case .keyPath:
            return ["get", keyPath]
        case .variable:
            switch variable {
            case "zoomLevel": return ["zoom"]
            case "heatmapDensity": return ["heatmap-density"]
            case "lineProgress": return ["line-progress"]
            case "geometryType": return ["geometry-type"]
            case "featureIdentifier": return ["id"]
            case "featureAttributes": return ["properties"]
            case "featureAccumulated": return ["accumulated"]
            default: return ["var", variable]
            }
        case .aggregate:
            return ["literal", ((collection as? [NSExpression]) ?? []).map(\.mgl_jsonExpressionObject)]
        case .conditional:
            return ["case", self.predicate.predicateFormat, self.true.mgl_jsonExpressionObject, self.false.mgl_jsonExpressionObject]
        case .function:
            let args = arguments ?? []
            switch function {
            case "mgl_step:from:stops:" where args.count == 3:
                return ["step", args[0].mgl_jsonExpressionObject, args[1].mgl_jsonExpressionObject] + Self.stops(args[2])
            case "mgl_interpolate:withCurveType:parameters:stops:" where args.count == 4:
                let curve = args[1].constantValue as? String ?? "linear"
                var interpolation: [Any] = [curve]
                if curve == "exponential" { interpolation.append(Self.json(constant: args[2].constantValue) as Any) }
                if curve == "cubic-bezier", let points = args[2].constantValue as? [Any] { interpolation += points.map { Self.json(constant: $0) } }
                return ["interpolate", interpolation, args[0].mgl_jsonExpressionObject] + Self.stops(args[3])
            case "MLN_MATCH" where args.count >= 2:
                return ["match"] + args.map { $0.expressionType == .constantValue ? Self.json(constant: $0.constantValue, literal: false) : $0.mgl_jsonExpressionObject }
            case "mgl_coalesce:":
                let items = (args.first?.collection as? [NSExpression]) ?? args
                return ["coalesce"] + items.map(\.mgl_jsonExpressionObject)
            default:
                return [function] + args.map(\.mgl_jsonExpressionObject)
            }
        default:
            return NSNull()
        }
    }

    /// A stops expression's `[input: output]` dictionary as the flat pairs MapLibre's JSON lists.
    static func stops(_ expression: NSExpression) -> [Any] {
        let value = expression.constantValue
        var pairs: [(Double, Any)] = []
        if let dictionary = value as? [AnyHashable: Any] {
            for (key, output) in dictionary {
                guard let input = (key.base as? Double) ?? (key.base as? Int).map(Double.init) ?? (key.base as? NSNumber)?.doubleValue else { continue }
                pairs.append((input, output))
            }
        }
        return pairs.sorted { $0.0 < $1.0 }.flatMap { [$0.0, ($0.1 as? NSExpression)?.mgl_jsonExpressionObject ?? json(constant: $0.1)] }
    }

    /// A constant as MapLibre JSON: colors as `rgba(…)`, arrays as literals.
    static func json(constant value: Any?, literal: Bool = true) -> Any {
        switch value {
        case nil: return NSNull()
        case let color as UIColor:
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            _ = color.getRed(&r, green: &g, blue: &b, alpha: &a)
            return "rgba(\(Int((r * 255).rounded())), \(Int((g * 255).rounded())), \(Int((b * 255).rounded())), \(Double(a)))"
        case let expression as NSExpression: return expression.mgl_jsonExpressionObject
        case let value as CGVector: return literal ? ["literal", [Double(value.dx), Double(value.dy)]] : [Double(value.dx), Double(value.dy)]
        // An offset boxed as on iOS (`NSValue(cgVector:)` for icon-offset, text-offset and the
        // translates; a point for some apps): the pair MapLibre's style JSON takes.
        #if os(WASI)
        case let boxed as NSValue:
            switch boxed._webGeometry {
            case let vector as CGVector: return json(constant: vector, literal: literal)
            case let point as CGPoint: return json(constant: CGVector(dx: point.x, dy: point.y), literal: literal)
            default: return boxed
            }
        #endif
        case let array as [Any]: return literal ? ["literal", array.map { json(constant: $0, literal: false) }] : array.map { json(constant: $0, literal: false) }
        case let number as CGFloat: return Double(number)
        case let value?: return value
        }
    }
}
#endif
