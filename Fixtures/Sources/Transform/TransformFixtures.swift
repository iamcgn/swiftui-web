// Transform effect fixtures: offset, rotation, scale and an affine transform leave the layout
// alone (frames unchanged) and move the pixels; a behaviour fixture animates them.
import SwiftUI
import FixtureKit

@Observable
public final class TransformModel {
    public var turned = false
    public init() {}
}

public enum TransformFixtures {
    public static let basic = Fixture("transform/basic", size: CGSize(width: 320, height: 260)) {
        VStack(spacing: 24) {
            HStack(spacing: 40) {
                Color.red.frame(width: 40, height: 40).offset(x: 10, y: 6).probe("offset")
                Color.blue.frame(width: 40, height: 40).rotationEffect(.degrees(45)).probe("rotated")
                Color.green.frame(width: 40, height: 40).scaleEffect(1.5).probe("scaled")
            }
            .probe("row1")
            HStack(spacing: 40) {
                Color.orange.frame(width: 40, height: 40).rotationEffect(.degrees(30), anchor: .topLeading).probe("anchored")
                Color.purple.frame(width: 40, height: 40).scaleEffect(x: 2, y: 0.5, anchor: .bottom).probe("stretched")
                Text("Tilt").rotationEffect(.degrees(-20)).probe("text")
            }
            .probe("row2")
            Color.gray.frame(width: 60, height: 20).transformEffect(CGAffineTransform(translationX: 20, y: -4)).probe("affine")
        }
        .probe("stack")
    }

    public static let steps = Fixture(
        "transform/steps", size: CGSize(width: 320, height: 120),
        model: { TransformModel() },
        steps: [FixtureStep("turn") { model in withAnimation(.linear(duration: 0.3)) { model.turned = true } }]
    ) { model in
        HStack(spacing: 40) {
            Color.red.frame(width: 40, height: 40).rotationEffect(.degrees(model.turned ? 90 : 0)).probe("spin")
            Color.blue.frame(width: 40, height: 40).scaleEffect(model.turned ? 1.5 : 1).probe("grow")
            Color.green.frame(width: 40, height: 40).offset(x: model.turned ? 20 : 0).probe("slide")
        }
        .probe("row")
    }

    /// A 3D rotation about the depth axis, a projection and a custom `GeometryEffect`. Rotations
    /// about the x and y axes are in `perspective` (the harness's `cacheDisplay` drops or
    /// misplaces the layers Apple turns in perspective).
    public static let threeD = Fixture("transform/3d", size: CGSize(width: 320, height: 200)) {
        VStack(spacing: 30) {
            HStack(spacing: 40) {
                Color.green.frame(width: 40, height: 40).rotation3DEffect(.degrees(45), axis: (x: 0, y: 0, z: 1)).probe("aboutZ")
            }
            .probe("row1")
            HStack(spacing: 40) {
                Color.orange.frame(width: 40, height: 40).projectionEffect(ProjectionTransform(CGAffineTransform(a: 1, b: 0, c: 0.5, d: 1, tx: 0, ty: 0))).probe("projected")
                Color.purple.frame(width: 40, height: 40).modifier(FixtureSkew(amount: 0.4)).probe("skewed")
            }
            .probe("row2")
        }
        .probe("stack")
    }

    /// Turns about the x and y axes and perspective projections, pictured by `ImageRenderer`
    /// (a window capture leaves these layers out). Each card carries a different colour in each
    /// corner, so a mirrored or misplaced projection shows. No text: see `rendersOffscreen`.
    public static let perspective = Fixture("transform/perspective", size: CGSize(width: 520, height: 420)) {
        VStack(spacing: 50) {
            HStack(spacing: 50) {
                FixtureCard().rotation3DEffect(.degrees(45), axis: (x: 0, y: 1, z: 0)).probe("aboutY")
                FixtureCard().rotation3DEffect(.degrees(45), axis: (x: 1, y: 0, z: 0)).probe("aboutX")
                FixtureCard().rotation3DEffect(.degrees(60), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.5).probe("leading")
                FixtureCard().rotation3DEffect(.degrees(45), axis: (x: 0, y: 0, z: 1)).probe("aboutZ")
            }
            HStack(spacing: 50) {
                FixtureCard().rotation3DEffect(.degrees(60), axis: (x: 1, y: 1, z: 0)).probe("diagonal")
                FixtureCard().rotation3DEffect(.degrees(120), axis: (x: 0, y: 1, z: 0)).probe("back")
                FixtureCard().rotation3DEffect(.degrees(45), axis: (x: 0, y: 1, z: 0), anchorZ: 20).probe("depth")
                FixtureCard(width: 40, height: 60).rotation3DEffect(.degrees(-45), axis: (x: 0, y: 1, z: 0), perspective: 2).probe("strong")
            }
            HStack(spacing: 50) {
                FixtureCard().projectionEffect(FixturePerspective.transform(0.004, 0.002)).probe("projected")
                FixtureCard().modifier(FixturePerspective(x: -0.003, y: 0.005)).probe("effect")
                FixtureCard().rotation3DEffect(.degrees(45), axis: (x: 0, y: 1, z: 0), perspective: 0).probe("flat")
                FixtureCard().opacity(0.5).rotation3DEffect(.degrees(50), axis: (x: 1, y: -1, z: 0)).probe("faded")
            }
        }
        .probe("stack")
    }
    .rendersOffscreen()

    /// Geometry effects in the forms the basics leave out: flips, a zero scale, the order of
    /// chained effects, unit-point anchors, a shear, and effects beside clips, shadows,
    /// backgrounds and strokes.
    public static let forms = Fixture("transform/forms", size: CGSize(width: 520, height: 250)) {
        let halves = HStack(spacing: 0) { Color.red; Color.blue.frame(height: 20) }.frame(width: 50, height: 40)
        return VStack(spacing: 30) {
            HStack(spacing: 30) {
                halves.scaleEffect(x: -1, y: 1).probe("flipX")
                halves.scaleEffect(x: 1, y: -1, anchor: .top).probe("flipY")
                halves.scaleEffect(0).background(Color.yellow).probe("zero")
                halves.scaleEffect(CGSize(width: 0.5, height: 1.5), anchor: .bottomTrailing).probe("size")
                halves.rotationEffect(.radians(.pi / 6), anchor: UnitPoint(x: 0.25, y: 0.75)).probe("unitAnchor")
                halves.rotationEffect(.degrees(180)).probe("half")
            }
            HStack(spacing: 30) {
                halves.rotationEffect(.degrees(30)).offset(x: 12, y: 0).probe("turnThenMove")
                halves.offset(x: 12, y: 0).rotationEffect(.degrees(30)).probe("moveThenTurn")
                halves.scaleEffect(2, anchor: .topLeading).rotationEffect(.degrees(15), anchor: .topLeading).scaleEffect(0.5, anchor: .topLeading).probe("chain")
                halves.transformEffect(CGAffineTransform(a: 1, b: 0, c: 0.5, d: 1, tx: 0, ty: 0)).probe("shear")
                halves.transformEffect(CGAffineTransform(rotationAngle: .pi / 8)).probe("originTurn")
                halves.offset(CGSize(width: -6, height: 8)).probe("offsetSize")
            }
            HStack(spacing: 30) {
                halves.scaleEffect(1.6).clipped().probe("scaleClipped")
                halves.clipped().scaleEffect(1.3).background(Color.yellow).probe("scaledOverGround")
                halves.background(Color.yellow.padding(-4)).scaleEffect(x: 0.6, y: 1.2).probe("groundScaled")
                halves.shadow(color: .black, radius: 2, x: 6, y: 0).rotationEffect(.degrees(90)).probe("shadowTurned")
                Circle().stroke(Color.purple, lineWidth: 4).frame(width: 30, height: 30).scaleEffect(x: 1.6, y: 0.8).frame(width: 50, height: 40).probe("strokeScaled")
                LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing).frame(width: 50, height: 40)
                    .rotationEffect(.degrees(45)).clipped().probe("gradientTurned")
            }
        }
        .probe("stack")
    }.rasterized()

    public static let all: [Fixture] = [basic, steps, threeD, perspective, forms]
}

/// A card with a different colour in each corner.
struct FixtureCard: View {
    var width: CGFloat = 70
    var height: CGFloat = 70
    var body: some View {
        ZStack {
            Color.blue
            VStack(spacing: 0) {
                HStack(spacing: 0) { Color.red.frame(width: 10, height: 10); Spacer(minLength: 0); Color.green.frame(width: 10, height: 10) }
                Spacer(minLength: 0)
                HStack(spacing: 0) { Color.yellow.frame(width: 10, height: 10); Spacer(minLength: 0); Color.black.frame(width: 10, height: 10) }
            }
        }
        .frame(width: width, height: height)
    }
}

/// A geometry effect with perspective terms.
struct FixturePerspective: GeometryEffect {
    var x: CGFloat
    var y: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(x, y) }
        set { x = newValue.first; y = newValue.second }
    }
    func effectValue(size: CGSize) -> ProjectionTransform { Self.transform(x, y) }
    static func transform(_ x: CGFloat, _ y: CGFloat) -> ProjectionTransform {
        var transform = ProjectionTransform()
        transform.m13 = x
        transform.m23 = y
        return transform
    }
}

/// A custom geometry effect: a horizontal skew by `amount` of the height.
public struct FixtureSkew: GeometryEffect {
    public var amount: CGFloat
    public init(amount: CGFloat) { self.amount = amount }
    public var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }
    public func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(a: 1, b: 0, c: amount, d: 1, tx: -amount * size.height / 2, ty: 0))
    }
}
