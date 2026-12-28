// CATransition (Layers/CATransition.swift): the layer passes from a picture of how it showed
// when the transition was added to how its changes leave it. A push slides the old out as the
// new comes in, a move-in slides the new in over the old, a reveal slides the old off the new,
// and a fade adds the two up at their shares. Modelled on Core Animation's documented
// behaviour, not measured.
import Testing
import UIKit
@testable import UIKitWebCore

@MainActor private func transitionHost() -> (UIKitScene, CALayer) {
    let scene = UIKitScene.shared
    scene.removeAllWindows()
    scene.configureScreen(size: CGSize(width: 200, height: 200), scale: 2)
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
    window.makeKeyAndVisible()
    let host = UIView(frame: window.bounds)
    window.addSubview(host)
    let card = CALayer()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    card.frame = CGRect(x: 50, y: 50, width: 100, height: 100)
    card.backgroundColor = CGColor(red: 1, green: 0, blue: 0, alpha: 1)
    host.layer.addSublayer(card)
    CATransaction.commit()
    scene.layout(in: CGSize(width: 200, height: 200))
    _ = scene.render(scale: 2, background: false)
    return (scene, card)
}

@MainActor private func transition(_ type: CATransitionType, _ subtype: CATransitionSubtype? = nil) -> CATransition {
    let transition = CATransition()
    transition.type = type
    transition.subtype = subtype
    transition.duration = 1
    transition.timingFunction = CAMediaTimingFunction(name: .linear)
    return transition
}

/// Turns the card blue without an implicit animation of its own.
@MainActor private func turnBlue(_ card: CALayer) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    card.backgroundColor = CGColor(red: 0, green: 0, blue: 1, alpha: 1)
    CATransaction.commit()
}

/// The centres of the red and blue rectangles filled, in drawing order, through the transforms
/// in force, with the opacity of the groups around each.
private func fills(_ commands: [DisplayCommand]) -> [(red: Bool, centre: CGPoint, opacity: Double)] {
    var current = CGAffineTransform.identity
    var saved: [CGAffineTransform] = []
    var opacities: [Double] = []
    var result: [(red: Bool, centre: CGPoint, opacity: Double)] = []
    for command in commands {
        switch command {
        case .save: saved.append(current)
        case .restore: current = saved.popLast() ?? .identity
        case .concat(let transform): current = transform.concatenating(current)
        case .beginGroup(let opacity): opacities.append(opacity)
        case .beginBlend, .beginShadow, .beginMask, .beginFilter, .beginProjection: opacities.append(1)
        case .endGroup: _ = opacities.popLast()
        case .fillRect(let rect, let color) where color.green == 0 && (color.red == 1) != (color.blue == 1):
            let placed = rect.applying(current)
            result.append((color.red == 1, CGPoint(x: placed.midX, y: placed.midY), opacities.reduce(1, *)))
        default: break
        }
    }
    return result
}

private func near(_ a: CGPoint, _ b: CGPoint) -> Bool { abs(a.x - b.x) < 0.01 && abs(a.y - b.y) < 0.01 }

@Suite @MainActor struct TransitionTests {
    @Test func aPushSlidesTheOldOutAsTheNewComesIn() {
        let (scene, card) = transitionHost()
        card.add(transition(.push, .fromRight), forKey: nil)
        turnBlue(card)
        _ = scene.advanceFrame(elapsed: 0.5)
        let painted = fills(scene.render(scale: 2, background: false).commands)
        #expect(painted.count == 2, "\(painted)")
        #expect(painted.contains { $0.red && near($0.centre, CGPoint(x: 50, y: 100)) }, "\(painted)")
        #expect(painted.contains { !$0.red && near($0.centre, CGPoint(x: 150, y: 100)) }, "\(painted)")
    }

    @Test func aMoveInSlidesTheNewOverTheOld() {
        let (scene, card) = transitionHost()
        card.add(transition(.moveIn, .fromBottom), forKey: nil)
        turnBlue(card)
        _ = scene.advanceFrame(elapsed: 0.5)
        let painted = fills(scene.render(scale: 2, background: false).commands)
        #expect(painted.count == 2, "\(painted)")
        #expect(painted.first.map { $0.red && near($0.centre, CGPoint(x: 100, y: 100)) } == true, "\(painted)")
        #expect(painted.last.map { !$0.red && near($0.centre, CGPoint(x: 100, y: 150)) } == true, "\(painted)")
    }

    @Test func aRevealSlidesTheOldOffTheNew() {
        let (scene, card) = transitionHost()
        // No subtype: from the left, so the old picture leaves to the right.
        card.add(transition(.reveal), forKey: nil)
        turnBlue(card)
        _ = scene.advanceFrame(elapsed: 0.25)
        let painted = fills(scene.render(scale: 2, background: false).commands)
        #expect(painted.count == 2, "\(painted)")
        #expect(painted.first.map { !$0.red && near($0.centre, CGPoint(x: 100, y: 100)) } == true, "\(painted)")
        #expect(painted.last.map { $0.red && near($0.centre, CGPoint(x: 125, y: 100)) } == true, "\(painted)")
    }

    @Test func aFadeAddsTheTwoUpAtTheirShares() {
        let (scene, card) = transitionHost()
        card.add(transition(.fade), forKey: nil)
        turnBlue(card)
        _ = scene.advanceFrame(elapsed: 0.25)
        let commands = scene.render(scale: 2, background: false).commands
        let painted = fills(commands)
        #expect(painted.count == 2, "\(painted)")
        #expect(painted.contains { $0.red && abs($0.opacity - 0.75) < 0.001 }, "\(painted)")
        #expect(painted.contains { !$0.red && abs($0.opacity - 0.25) < 0.001 }, "\(painted)")
        #expect(commands.contains { if case .beginBlend(.plusLighter, _) = $0 { return true }; return false })
    }

    @Test func itIsKeptUnderTheTransitionKeyAndEnds() {
        let (scene, card) = transitionHost()
        card.add(transition(.push, .fromLeft), forKey: nil)
        turnBlue(card)
        #expect(card.animationKeys() == [kCATransition])
        _ = scene.advanceFrame(elapsed: 1.1)
        _ = scene.advanceFrame(elapsed: 0.1)
        #expect(card.animationKeys() == nil)
        let painted = fills(scene.render(scale: 2, background: false).commands)
        #expect(painted.count == 1 && painted.first.map { !$0.red && near($0.centre, CGPoint(x: 100, y: 100)) } == true, "\(painted)")
    }

    @Test func progressPicksThePartThatPlays() {
        let (scene, card) = transitionHost()
        let half = transition(.push, .fromRight)
        half.startProgress = 0.5
        card.add(half, forKey: "half")
        turnBlue(card)
        _ = scene.advanceFrame(elapsed: 0.5)
        // Halfway through the run is three quarters of the way through the push.
        let painted = fills(scene.render(scale: 2, background: false).commands)
        #expect(painted.contains { $0.red && near($0.centre, CGPoint(x: 25, y: 100)) }, "\(painted)")
        #expect(painted.contains { !$0.red && near($0.centre, CGPoint(x: 125, y: 100)) }, "\(painted)")
    }
}

@Suite @MainActor struct TimingControlPointTests {
    private func point(_ function: CAMediaTimingFunction, _ index: Int) -> CGPoint {
        var values: [Float] = [0, 0]
        function.getControlPoint(at: index, values: &values)
        return CGPoint(x: CGFloat(values[0]), y: CGFloat(values[1]))
    }

    private func near(_ a: CGPoint, _ x: CGFloat, _ y: CGFloat) -> Bool { abs(a.x - x) < 1e-6 && abs(a.y - y) < 1e-6 }

    @Test func theEndsAndTheBezierPoints() {
        let custom = CAMediaTimingFunction(controlPoints: 0.1, 0.2, 0.3, 0.4)
        #expect(near(point(custom, 0), 0, 0))
        #expect(near(point(custom, 1), 0.1, 0.2))
        #expect(near(point(custom, 2), 0.3, 0.4))
        #expect(near(point(custom, 3), 1, 1))
    }

    @Test func theNamedCurves() {
        #expect(near(point(CAMediaTimingFunction(name: .easeIn), 1), 0.42, 0))
        #expect(near(point(CAMediaTimingFunction(name: .easeOut), 2), 0.58, 1))
        #expect(near(point(CAMediaTimingFunction(name: .linear), 2), 1, 1))
        #expect(near(point(CAMediaTimingFunction(name: .default), 1), 0.25, 0.1))
    }
}
