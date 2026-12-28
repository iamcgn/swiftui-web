/// A resolved gradient for the display list, in absolute coordinates.
public struct DisplayGradient: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case linear(start: CGPoint, end: CGPoint)
        case radial(center: CGPoint, startRadius: CGFloat, endRadius: CGFloat)
        /// A radial gradient between two circles that need not share a centre (CoreGraphics's
        /// `drawRadialGradient`, Canvas2D's `createRadialGradient`).
        case focalRadial(startCenter: CGPoint, startRadius: CGFloat, endCenter: CGPoint, endRadius: CGFloat)
        case angular(center: CGPoint, startAngle: Double)
        /// A radial gradient stretched to an ellipse: the radii are horizontal, `aspect` scales
        /// them vertically (SwiftUI's `EllipticalGradient`). Painters fill it inside a clip with
        /// the vertical scale applied about the centre.
        case elliptical(center: CGPoint, startRadius: CGFloat, endRadius: CGFloat, aspect: CGFloat)
    }

    public struct Stop: Hashable, Sendable {
        public var location: Double
        public var color: RGBA
        public init(location: Double, color: RGBA) {
            self.location = location
            self.color = color
        }
    }

    public var kind: Kind
    public var stops: [Stop]

    public init(kind: Kind, stops: [Stop]) {
        self.kind = kind
        // Stops are taken in the order of their locations, those at one location in the order
        // given (measured, `gradient/forms`); the painters need them ascending.
        if zip(stops, stops.dropFirst()).contains(where: { $0.location > $1.location }) {
            self.stops = stops.enumerated().sorted { ($0.element.location, $0.offset) < ($1.element.location, $1.offset) }.map(\.element)
        } else {
            self.stops = stops
        }
    }
}
