// A gradient layer's colours, locations and start and end points animate
// (Layers/CALayer.swift, Layers/CAAnimation.swift): lists of the same length move element by
// element, others show the start until the end; a shimmer that animates the locations is
// painted with the presented stops. Modelled on Core Animation's documented behaviour, not
// measured.
import Testing
import UIKit
@testable import UIKitWebCore

@MainActor private func host(_ layer: CALayer) -> UIKitScene {
    let scene = UIKitScene.shared
    scene.removeAllWindows()
    scene.configureScreen(size: CGSize(width: 200, height: 200), scale: 2)
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
    window.makeKeyAndVisible()
    let view = UIView(frame: window.bounds)
    window.addSubview(view)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    layer.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
    view.layer.addSublayer(layer)
    CATransaction.commit()
    scene.layout(in: CGSize(width: 200, height: 200))
    _ = scene.render(scale: 2, background: false)
    return scene
}

@MainActor private func linear(_ keyPath: String) -> CABasicAnimation {
    let animation = CABasicAnimation(keyPath: keyPath)
    animation.duration = 1
    animation.timingFunction = CAMediaTimingFunction(name: .linear)
    return animation
}

/// The stops of the gradients painted.
private func paintedStops(_ commands: [DisplayCommand]) -> [[DisplayGradient.Stop]] {
    commands.compactMap { command in
        if case .fillGradient(_, let gradient, _) = command { return gradient.stops }
        return nil
    }
}

@MainActor private func gradient() -> CAGradientLayer {
    let layer = CAGradientLayer()
    layer.colors = [CGColor(red: 1, green: 0, blue: 0, alpha: 1), CGColor(red: 0, green: 0, blue: 1, alpha: 1)]
    return layer
}

@Suite @MainActor struct GradientAnimationTests {
    @Test func listsOfTheSameLengthMoveElementByElement() {
        let half = AnimatableValue.numbers([0, 1]).interpolated(to: .numbers([0.5, 0.5]), 0.5).numbers
        #expect(half == [0.25, 0.75])
        // Different lengths show the start until the end.
        #expect(AnimatableValue.numbers([0, 1]).interpolated(to: .numbers([0, 0.5, 1]), 0.5).numbers == [0, 1])
        let red = RGBA(red: 1, green: 0, blue: 0, alpha: 1), blue = RGBA(red: 0, green: 0, blue: 1, alpha: 1)
        let mixed = AnimatableValue.colors([red]).interpolated(to: .colors([blue]), 0.5).colors
        #expect(mixed.first?.red == 0.5 && mixed.first?.blue == 0.5)
    }

    @Test func aShimmerAnimatesTheLocations() {
        let layer = gradient()
        layer.colors = [CGColor(red: 1, green: 1, blue: 1, alpha: 1), CGColor(red: 0, green: 0, blue: 0, alpha: 1), CGColor(red: 1, green: 1, blue: 1, alpha: 1)]
        layer.locations = [0, 0.1, 0.2]
        let scene = host(layer)
        let shimmer = linear("locations")
        shimmer.fromValue = [0, 0.1, 0.2]
        shimmer.toValue = [NSNumber(value: 0.8), NSNumber(value: 0.9), NSNumber(value: 1.0)]
        layer.add(shimmer, forKey: "shimmer")
        _ = scene.advanceFrame(elapsed: 0.5)
        let stops = paintedStops(scene.render(scale: 2, background: false).commands).last ?? []
        let locations = stops.map(\.location)
        #expect(locations.count == 3)
        #expect(zip(locations, [0.4, 0.5, 0.6]).allSatisfy { abs($0 - $1) < 1e-6 }, "\(locations)")
    }

    @Test func coloursAndPointsAnimateExplicitly() {
        let layer = gradient()
        let scene = host(layer)
        let colours = linear("colors")
        colours.fromValue = [CGColor(red: 1, green: 0, blue: 0, alpha: 1), CGColor(red: 0, green: 0, blue: 1, alpha: 1)]
        colours.toValue = [CGColor(red: 0, green: 1, blue: 0, alpha: 1), CGColor(red: 0, green: 1, blue: 0, alpha: 1)]
        let start = linear("startPoint")
        start.fromValue = CGPoint(x: 0, y: 0)
        start.toValue = CGPoint(x: 1, y: 0)
        layer.add(colours, forKey: "colours")
        layer.add(start, forKey: "start")
        _ = scene.advanceFrame(elapsed: 0.5)
        let first = paintedStops(scene.render(scale: 2, background: false).commands).last?.first?.color
        #expect(abs((first?.red ?? 0) - 0.5) < 1e-6 && abs((first?.green ?? 0) - 0.5) < 1e-6)
        let shown = layer.presented(.startPoint, model: .point(layer.startPoint)).point
        #expect(abs(shown.x - 0.5) < 1e-6)
    }

    @Test func aStandaloneGradientAnimatesImplicitly() {
        let layer = gradient()
        let scene = host(layer)
        layer.locations = [0.5, 1]
        _ = scene.advanceFrame(elapsed: 0.1)
        let shown = layer.presented(.locations, model: .numbers([0.5, 1])).numbers
        // From the evenly spread [0, 1] the first stop has started moving towards 0.5.
        #expect(shown.count == 2 && shown[0] > 0 && shown[0] < 0.5, "\(shown)")
        #expect(LayerKeyPath("colors") != nil && LayerKeyPath("locations") != nil && LayerKeyPath("endPoint") != nil)
    }
}
