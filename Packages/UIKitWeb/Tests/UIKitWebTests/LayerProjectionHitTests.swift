// Points and touches through perspective (Layers/LayerProjection.swift): converting points and
// rects between views, and hit testing, go through the projection a layer is drawn with, so a
// touch lands on what shows under it; a layer turned away with isDoubleSided off, or wholly
// behind the eye, takes no touch and lets it through to what is under it.
import Testing
import UIKit
@testable import UIKitWebCore

@MainActor private func perspectiveScene() -> (UIViewController, backing: UIView, card: UIView) {
    let scene = UIKitScene.shared
    scene.removeAllWindows()
    scene.configureScreen(size: CGSize(width: 320, height: 400), scale: 2)
    let root = UIViewController()
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
    window.rootViewController = root
    window.makeKeyAndVisible()
    let backing = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
    root.view.addSubview(backing)
    // A 200 × 200 card centred on the screen, with perspective from its superlayer.
    let card = UIView(frame: CGRect(x: 60, y: 100, width: 200, height: 200))
    backing.addSubview(card)
    var perspective = CATransform3DIdentity
    perspective.m34 = -1 / 500
    backing.layer.sublayerTransform = perspective
    scene.layout(in: CGSize(width: 320, height: 400))
    return (root, backing, card)
}

@Suite @MainActor struct PerspectiveHitTestTests {
    /// Turned 60° about y under perspective, the near edge stands taller and wider than the far
    /// one: a touch just past the flat half width (50) at 110 above or below the centre lands
    /// on the card on the near side only, and one 40 to either side of the centre on both.
    @Test func touchesLandOnTheProjectedCard() {
        let (root, backing, card) = perspectiveScene()
        card.layer.transform = CATransform3DMakeRotation(.pi / 3, 0, 1, 0)
        let centre = CGPoint(x: 160, y: 200)
        #expect(root.view.hitTest(centre, with: nil) === card)
        #expect(root.view.hitTest(CGPoint(x: 120, y: 200), with: nil) === card)
        #expect(root.view.hitTest(CGPoint(x: 200, y: 200), with: nil) === card)
        let left = root.view.hitTest(CGPoint(x: 105, y: 310), with: nil)
        let right = root.view.hitTest(CGPoint(x: 215, y: 310), with: nil)
        #expect((left === card) != (right === card), "left \(String(describing: left)), right \(String(describing: right))")
        #expect(left === backing || right === backing)
    }

    /// Points convert both ways through the projection: the card's centre is the screen's, a
    /// point on the near half lands farther out than the flat turn puts it, and a point taken
    /// to the card and back comes back where it started.
    @Test func pointsConvertThroughTheProjection() {
        let (root, _, card) = perspectiveScene()
        card.layer.transform = CATransform3DMakeRotation(.pi / 3, 0, 1, 0)
        let centre = card.convert(CGPoint(x: 100, y: 100), to: root.view)
        #expect(abs(centre.x - 160) < 1e-6 && abs(centre.y - 200) < 1e-6)
        let leftEdge = card.convert(CGPoint(x: 0, y: 100), to: root.view)
        let rightEdge = card.convert(CGPoint(x: 200, y: 100), to: root.view)
        // Flat, each edge would be 50 from the centre; in perspective one is nearer, one farther.
        let distances = [abs(leftEdge.x - 160), abs(rightEdge.x - 160)].sorted()
        #expect(distances[0] < 49 && distances[1] > 51, "\(distances)")
        let screenPoint = CGPoint(x: 170, y: 230)
        let onCard = root.view.convert(screenPoint, to: card)
        let back = card.convert(onCard, to: root.view)
        #expect(abs(back.x - screenPoint.x) < 1e-6 && abs(back.y - screenPoint.y) < 1e-6)
        // A rect comes back as the box around its projected corners.
        let box = card.convert(card.bounds, to: root.view)
        #expect(abs(box.minX - min(leftEdge.x, rightEdge.x)) < 1e-6 && abs(box.maxX - max(leftEdge.x, rightEdge.x)) < 1e-6)
        #expect(box.height > 200)
    }

    /// Turned to show its back with isDoubleSided off, the card draws nothing and a touch goes
    /// through it to the view beneath; double-sided, its back still takes the touch.
    @Test func aCardShowingItsBackTakesNoTouchWhenSingleSided() {
        let (root, backing, card) = perspectiveScene()
        card.layer.transform = CATransform3DMakeRotation(.pi, 0, 1, 0)
        #expect(root.view.hitTest(CGPoint(x: 160, y: 200), with: nil) === card)
        card.layer.isDoubleSided = false
        #expect(root.view.hitTest(CGPoint(x: 160, y: 200), with: nil) === backing)
    }

    /// Moved past the eye (500 in front of the plane), the card draws nothing and takes no touch.
    @Test func aCardBehindTheEyeTakesNoTouch() {
        let (root, backing, card) = perspectiveScene()
        card.layer.transform = CATransform3DMakeTranslation(0, 0, 600)
        #expect(root.view.hitTest(CGPoint(x: 160, y: 200), with: nil) === backing)
        // Moved back towards the plane but nearer than it, it is larger and takes touches past
        // its flat frame: at 250 in front it draws at twice its size.
        card.layer.transform = CATransform3DMakeTranslation(0, 0, 250)
        #expect(root.view.hitTest(CGPoint(x: 160 + 150, y: 200), with: nil) === card)
        #expect(root.view.hitTest(CGPoint(x: 160 + 150, y: 200 + 210), with: nil) !== card)
    }
}

@Suite @MainActor struct FlatConversionUnchangedTests {
    /// With no depth anywhere, conversions are the affine ones they always were.
    @Test func affineTransformsConvertAsBefore() {
        let (root, backing, card) = perspectiveScene()
        backing.layer.sublayerTransform = CATransform3DIdentity
        card.transform = CGAffineTransform(rotationAngle: .pi / 2)
        #expect(!card.layer.projectsToRoot)
        let p = card.convert(CGPoint(x: 0, y: 0), to: root.view)
        #expect(abs(p.x - 260) < 1e-6 && abs(p.y - 100) < 1e-6, "\(p)")
        #expect(root.view.hitTest(CGPoint(x: 160, y: 200), with: nil) === card)
    }
}
