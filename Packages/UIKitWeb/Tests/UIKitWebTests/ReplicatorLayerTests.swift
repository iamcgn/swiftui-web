// CAReplicatorLayer (Layers/CAReplicatorLayer.swift): the sublayers drawn once per instance,
// each instance taken a step further through instanceTransform about the replicator's centre,
// tinted by the instance colour with its offsets, and running instanceDelay behind the one
// before. Modelled on Core Animation's documented behaviour, not measured.
import Testing
import UIKit
@testable import UIKitWebCore

@MainActor private func hostWindow() -> (UIKitScene, UIView) {
    let scene = UIKitScene.shared
    scene.removeAllWindows()
    scene.configureScreen(size: CGSize(width: 200, height: 200), scale: 2)
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
    window.makeKeyAndVisible()
    let host = UIView(frame: window.bounds)
    window.addSubview(host)
    return (scene, host)
}

@MainActor private func render() -> [DisplayCommand] {
    UIKitScene.shared.layout(in: CGSize(width: 200, height: 200))
    return UIKitScene.shared.render(scale: 2, background: false).commands
}

/// The centres of the red rectangles filled, in drawing order, through the transforms in force.
private func redCentres(_ commands: [DisplayCommand]) -> [CGPoint] {
    var current = CGAffineTransform.identity
    var saved: [CGAffineTransform] = []
    var centres: [CGPoint] = []
    for command in commands {
        switch command {
        case .save: saved.append(current)
        case .restore: current = saved.popLast() ?? .identity
        case .concat(let transform): current = transform.concatenating(current)
        case .fillRect(let rect, let color) where color.red == 1 && color.green == 0 && color.blue == 0:
            let placed = rect.applying(current)
            centres.append(CGPoint(x: placed.midX, y: placed.midY))
        default: break
        }
    }
    return centres
}

private func near(_ a: [CGPoint], _ b: [CGPoint]) -> Bool {
    a.count == b.count && zip(a, b).allSatisfy { abs($0.x - $1.x) < 0.01 && abs($0.y - $1.y) < 0.01 }
}

@MainActor private func replicator(holding dot: CALayer) -> CAReplicatorLayer {
    let replicator = CAReplicatorLayer()
    replicator.frame = CGRect(x: 50, y: 50, width: 100, height: 100)
    replicator.addSublayer(dot)
    return replicator
}

@MainActor private func redDot(_ frame: CGRect) -> CALayer {
    let dot = CALayer()
    dot.frame = frame
    dot.backgroundColor = CGColor(red: 1, green: 0, blue: 0, alpha: 1)
    return dot
}

@Suite @MainActor struct ReplicatorLayerInstanceTests {
    @Test func oneInstanceDrawsTheSublayersAsTheyAre() {
        let (_, host) = hostWindow()
        let replicator = replicator(holding: redDot(CGRect(x: 0, y: 0, width: 20, height: 20)))
        host.layer.addSublayer(replicator)
        #expect(near(redCentres(render()), [CGPoint(x: 60, y: 60)]))
        replicator.instanceCount = 0
        #expect(redCentres(render()).isEmpty)
    }

    @Test func eachInstanceStepsFurtherThroughTheTransform() {
        let (_, host) = hostWindow()
        let replicator = replicator(holding: redDot(CGRect(x: 0, y: 0, width: 20, height: 20)))
        replicator.instanceCount = 3
        replicator.instanceTransform = CATransform3DMakeTranslation(30, 0, 0)
        host.layer.addSublayer(replicator)
        #expect(near(redCentres(render()), [CGPoint(x: 60, y: 60), CGPoint(x: 90, y: 60), CGPoint(x: 120, y: 60)]))
    }

    /// A quarter turn about the replicator's centre takes a dot at the top round clockwise.
    @Test func turnsGoRoundTheReplicatorsCentre() {
        let (_, host) = hostWindow()
        let replicator = replicator(holding: redDot(CGRect(x: 40, y: 0, width: 20, height: 20)))
        replicator.instanceCount = 4
        replicator.instanceTransform = CATransform3DMakeRotation(.pi / 2, 0, 0, 1)
        host.layer.addSublayer(replicator)
        let expected = [CGPoint(x: 100, y: 60), CGPoint(x: 140, y: 100), CGPoint(x: 100, y: 140), CGPoint(x: 60, y: 100)]
        #expect(near(redCentres(render()), expected), "\(redCentres(render()))")
    }
}

@Suite @MainActor struct ReplicatorLayerColourTests {
    /// The alpha offset fades each instance a step further; one that reaches 0 isn't drawn.
    @Test func theAlphaOffsetFadesEachInstance() {
        let (_, host) = hostWindow()
        let replicator = replicator(holding: redDot(CGRect(x: 0, y: 0, width: 20, height: 20)))
        replicator.instanceCount = 5
        replicator.instanceTransform = CATransform3DMakeTranslation(15, 0, 0)
        replicator.instanceAlphaOffset = -0.25
        host.layer.addSublayer(replicator)
        let commands = render()
        #expect(redCentres(commands).count == 4)
        let opacities = commands.compactMap { command -> Double? in
            if case .beginGroup(let opacity) = command, opacity < 1 { return opacity }
            return nil
        }
        #expect(opacities == [0.75, 0.5, 0.25], "\(opacities)")
    }

    /// The instance colour and its offsets multiply what each instance draws.
    @Test func theColourMultipliesEachInstance() {
        let (_, host) = hostWindow()
        let replicator = replicator(holding: redDot(CGRect(x: 0, y: 0, width: 20, height: 20)))
        replicator.instanceCount = 3
        replicator.instanceTransform = CATransform3DMakeTranslation(30, 0, 0)
        replicator.instanceColor = CGColor(red: 1, green: 1, blue: 0.5, alpha: 1)
        replicator.instanceGreenOffset = -0.5
        host.layer.addSublayer(replicator)
        let multipliers = render().compactMap { command -> RGBA? in
            if case .beginFilter(.colorMatrix(let matrix), _) = command { return matrix.apply(RGBA(red: 1, green: 1, blue: 1)) }
            return nil
        }
        let expected = [RGBA(red: 1, green: 1, blue: 0.5), RGBA(red: 1, green: 0.5, blue: 0.5), RGBA(red: 1, green: 0, blue: 0.5)]
        #expect(multipliers.count == 3)
        for (got, want) in zip(multipliers, expected) {
            #expect(abs(got.red - want.red) < 1e-9 && abs(got.green - want.green) < 1e-9 && abs(got.blue - want.blue) < 1e-9, "\(got)")
        }
    }
}

@Suite @MainActor struct ReplicatorLayerDelayTests {
    /// Each instance shows the dot's slide a quarter second behind the one before; an instance
    /// whose time is still before the slide's start shows the model.
    @Test func eachInstanceRunsBehindTheOneBefore() {
        let (scene, host) = hostWindow()
        let dot = redDot(CGRect(x: 0, y: 0, width: 20, height: 20))
        let replicator = replicator(holding: dot)
        replicator.instanceCount = 3
        replicator.instanceTransform = CATransform3DMakeTranslation(0, 30, 0)
        replicator.instanceDelay = 0.25
        host.layer.addSublayer(replicator)
        let slide = CABasicAnimation(keyPath: "position.x")
        slide.fromValue = 30
        slide.toValue = 130
        slide.duration = 1
        slide.timingFunction = CAMediaTimingFunction(name: .linear)
        dot.add(slide, forKey: "slide")
        _ = scene.advanceFrame(elapsed: 0.25)
        #expect(near(redCentres(render()), [CGPoint(x: 105, y: 60), CGPoint(x: 80, y: 90), CGPoint(x: 60, y: 120)]), "\(redCentres(render()))")
        _ = scene.advanceFrame(elapsed: 0.25)
        #expect(near(redCentres(render()), [CGPoint(x: 130, y: 60), CGPoint(x: 105, y: 90), CGPoint(x: 80, y: 120)]), "\(redCentres(render()))")
        // Outside the replicator's drawing the dot is presented as it stands.
        #expect(abs(dot.presented(.position, model: .point(dot.position)).point.x - 80) < 0.01)
    }
}

@Suite @MainActor struct ReplicatorLayerDepthTests {
    /// The opacities of the instance groups, in drawing order (instance 0 draws without one).
    private func groupOpacities(preservingDepth: Bool) -> [Double] {
        let (_, host) = hostWindow()
        let replicator = replicator(holding: redDot(CGRect(x: 40, y: 40, width: 20, height: 20)))
        replicator.instanceCount = 4
        replicator.instanceAlphaOffset = -0.1
        // Each copy a step further from the eye.
        replicator.instanceTransform = CATransform3DMakeTranslation(0, 0, -10)
        replicator.preservesDepth = preservingDepth
        host.layer.addSublayer(replicator)
        return render().compactMap { command -> Double? in
            if case .beginGroup(let opacity) = command { return (opacity * 10).rounded() / 10 }
            return nil
        }
    }

    /// Flat, the copies draw in order, the last on top; preserving depth, farthest first, so the
    /// first copy, nearest the eye, ends on top.
    @Test func depthDecidesTheOrder() {
        #expect(groupOpacities(preservingDepth: false) == [0.9, 0.8, 0.7])
        #expect(groupOpacities(preservingDepth: true) == [0.7, 0.8, 0.9])
    }

    /// Copies at the same depth keep their order.
    @Test func tiesKeepTheirOrder() {
        let (_, host) = hostWindow()
        let replicator = replicator(holding: redDot(CGRect(x: 0, y: 0, width: 20, height: 20)))
        replicator.instanceCount = 3
        replicator.instanceTransform = CATransform3DMakeTranslation(20, 0, 0)
        replicator.preservesDepth = true
        host.layer.addSublayer(replicator)
        #expect(near(redCentres(render()), [CGPoint(x: 60, y: 60), CGPoint(x: 80, y: 60), CGPoint(x: 100, y: 60)]))
    }
}
