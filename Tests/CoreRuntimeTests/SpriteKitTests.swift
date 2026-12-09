// SpriteKit (Sources/SpriteKit): a scene in an SKView paints its nodes where its scale mode puts
// them, converts points between the view and the scene, runs actions frame by frame (moves,
// sequences, blocks, keyed repeats), calls its update hooks, hands touches to the node under
// them, and finds nodes by name and position.
import Testing
@testable import SpriteKit
import WebGraphics
#if canImport(CoreGraphics) && canImport(ImageIO) && !os(WASI)
import CoreGraphics
import ImageIO
#endif

@Suite @MainActor struct SpriteKitTests {
    final class CountingScene: SKScene {
        var updates = 0
        var moved = 0
        override func update(_ currentTime: TimeInterval) { updates += 1 }
        override func didMove(to view: SKView) { moved += 1 }
    }

    final class TouchNode: SKShapeNode {
        var touched: [CGPoint] = []
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            if let touch = touches.first { touched.append(touch.location(in: self)) }
        }
    }

    /// An SKView filling a 300 × 300 window, showing a 100 × 100 scene fitted into it.
    private func present(_ scene: SKScene = SKScene(size: CGSize(width: 100, height: 100))) -> (SKView, SKScene, UIWindow) {
        let uiScene = UIKitScene.shared
        uiScene.removeAllWindows()
        uiScene.configureScreen(size: CGSize(width: 300, height: 300), scale: 2)
        let controller = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        window.rootViewController = controller
        let view = SKView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        controller.view.addSubview(view)
        window.makeKeyAndVisible()
        if scene.scaleMode == .fill { scene.scaleMode = .aspectFit }
        view.presentScene(scene)
        uiScene.layout(in: CGSize(width: 300, height: 300))
        return (view, scene, window)
    }

    private func near(_ a: CGPoint, _ b: CGPoint) -> Bool { abs(a.x - b.x) < 0.001 && abs(a.y - b.y) < 0.001 }

    /// The red fills painted after a frame, as rectangles in the window.
    private func redFills(_ view: SKView) -> [CGRect] {
        view.step(0, at: 0)
        UIKitScene.shared.layout(in: CGSize(width: 300, height: 300))
        return UIKitScene.shared.render(scale: 2, background: false).commands.compactMap { command in
            if case .fillPath(let path, let color, _) = command, color.red > 0.9, color.green < 0.1 { return path.boundingRect }
            return nil
        }
    }

    @Test func aShapePaintsWhereTheScaleModePutsIt() {
        let (view, scene, _) = present()
        let dot = SKShapeNode(circleOfRadius: 10)
        dot.fillColor = .red
        dot.strokeColor = .clear
        dot.position = CGPoint(x: 50, y: 75)
        scene.addChild(dot)
        let fills = redFills(view)
        #expect(fills.count == 1)
        guard let rect = fills.first else { return }
        // The 100-point scene fills the 300-point view three times over, y up: (50, 75) is (150, 75).
        #expect(abs(rect.midX - 150) < 0.5)
        #expect(abs(rect.midY - 75) < 0.5)
        #expect(abs(rect.width - 60) < 0.5)

        dot.isHidden = true
        #expect(redFills(view).isEmpty)
    }

    @Test func pointsConvertBetweenTheViewAndTheScene() {
        let (view, scene, _) = present()
        #expect(near(scene.convertPoint(fromView: CGPoint(x: 150, y: 150)), CGPoint(x: 50, y: 50)))
        #expect(near(scene.convertPoint(fromView: CGPoint(x: 0, y: 0)), CGPoint(x: 0, y: 100)))
        #expect(near(scene.convertPoint(toView: CGPoint(x: 100, y: 0)), CGPoint(x: 300, y: 300)))
        #expect(near(view.convert(CGPoint(x: 30, y: 270), to: scene), CGPoint(x: 10, y: 10)))

        scene.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        #expect(near(scene.convertPoint(fromView: CGPoint(x: 150, y: 150)), .zero))
        #expect(scene.frame == CGRect(x: -50, y: -50, width: 100, height: 100))
    }

    @Test func aResizingSceneTakesTheViewsSize() {
        let scene = SKScene(size: CGSize(width: 10, height: 10))
        scene.scaleMode = .resizeFill
        let (_, shown, _) = present(scene)
        #expect(shown.size == CGSize(width: 300, height: 300))
        #expect(near(shown.convertPoint(fromView: CGPoint(x: 20, y: 280)), CGPoint(x: 20, y: 20)))
    }

    @Test func actionsRunFrameByFrame() {
        let (view, scene, _) = present()
        let node = SKShapeNode(rectOf: CGSize(width: 4, height: 4))
        scene.addChild(node)
        var ran = false
        var finished = false
        node.run(.sequence([.move(by: CGVector(dx: 30, dy: 0), duration: 1), .run { ran = true }])) { finished = true }
        #expect(node.hasActions())
        for step in 1...5 { view.step(0.1, at: Double(step) * 0.1) }
        #expect(abs(node.position.x - 15) < 0.01)
        #expect(!ran)
        for step in 6...11 { view.step(0.1, at: Double(step) * 0.1) }
        #expect(abs(node.position.x - 30) < 0.01)
        #expect(ran)
        #expect(finished)
        #expect(!node.hasActions())

        node.run(.repeatForever(.rotate(byAngle: 1, duration: 1)), withKey: "spin")
        view.step(0.5, at: 2)
        #expect(abs(node.zRotation - 0.5) < 0.01)
        #expect(node.action(forKey: "spin") != nil)
        node.removeAction(forKey: "spin")
        view.step(0.5, at: 2.5)
        #expect(abs(node.zRotation - 0.5) < 0.01)

        node.run(.group([.fadeOut(withDuration: 0.2), .scale(to: 2, duration: 0.2)]))
        view.step(0.2, at: 3)
        #expect(node.alpha < 0.01)
        #expect(abs(node.xScale - 2) < 0.01)
    }

    @Test func theSceneUpdatesEachFrameUnlessPaused() {
        let scene = CountingScene(size: CGSize(width: 100, height: 100))
        let (view, _, _) = present(scene)
        #expect(scene.moved == 1)
        #expect(scene.view === view)
        view.step(1.0 / 60, at: 1)
        view.step(1.0 / 60, at: 2)
        #expect(scene.updates == 2)
        view.isPaused = true
        view.step(1.0 / 60, at: 3)
        #expect(scene.updates == 2)
        view.isPaused = false
        scene.isPaused = true
        view.step(1.0 / 60, at: 4)
        #expect(scene.updates == 2)
    }

    @Test func aTouchGoesToTheNodeUnderIt() {
        let (_, scene, _) = present()
        let node = TouchNode(rectOf: CGSize(width: 20, height: 20))
        node.position = CGPoint(x: 50, y: 50)
        node.isUserInteractionEnabled = true
        scene.addChild(node)
        let uiScene = UIKitScene.shared
        uiScene.pointerDown(at: CGPoint(x: 153, y: 147), type: .touch, time: 0)
        uiScene.pointerUp(at: CGPoint(x: 153, y: 147), time: 0.05)
        #expect(node.touched.count == 1)
        if let point = node.touched.first {
            #expect(abs(point.x - 1) < 0.01)
            #expect(abs(point.y - 1) < 0.01)
        }
        uiScene.pointerDown(at: CGPoint(x: 20, y: 20), type: .touch, time: 1)
        uiScene.pointerUp(at: CGPoint(x: 20, y: 20), time: 1.05)
        #expect(node.touched.count == 1)
    }

    @Test func nodesAreFoundByNameAndPosition() {
        let scene = SKScene(size: CGSize(width: 100, height: 100))
        let group = SKNode()
        group.name = "group"
        let back = SKSpriteNode(color: .blue, size: CGSize(width: 40, height: 40))
        back.name = "tile"
        back.position = CGPoint(x: 20, y: 20)
        let front = SKSpriteNode(color: .red, size: CGSize(width: 10, height: 10))
        front.name = "tile"
        front.position = CGPoint(x: 20, y: 20)
        front.zPosition = 1
        scene.addChild(group)
        group.addChild(back)
        group.addChild(front)

        #expect(scene.childNode(withName: "group") === group)
        #expect(scene.childNode(withName: "tile") == nil)
        #expect(scene.childNode(withName: "//tile") === back)
        var found = 0
        scene.enumerateChildNodes(withName: "//tile") { _, _ in found += 1 }
        #expect(found == 2)
        #expect(scene.atPoint(CGPoint(x: 20, y: 20)) === front)
        #expect(scene.nodes(at: CGPoint(x: 35, y: 35)).first === back)
        #expect(front.parent === group)
        #expect(front.scene === scene)
        #expect(near(front.convert(CGPoint(x: 1, y: 1), to: scene), CGPoint(x: 21, y: 21)))
        front.removeFromParent()
        #expect(group.children.count == 1)
    }
    #if canImport(CoreGraphics) && canImport(ImageIO) && !os(WASI)
    // On Apple platforms CGImage is CoreGraphics's: a texture of one keeps its pixels.
    @Test func aTextureOfACGImageKeepsItsPixels() throws {
        let context = try #require(CGContext(data: nil, width: 4, height: 3, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 4, height: 3))
        let cgImage = try #require(context.makeImage())
        let texture = SKTexture(cgImage: cgImage)
        #expect(texture.size == CGSize(width: 4, height: 3))
        let sprite = SKSpriteNode(texture: texture)
        #expect(sprite.size == CGSize(width: 4, height: 3))

        let png = try #require(texture.image?.pngData())
        let source = try #require(CGImageSourceCreateWithData(png as CFData, nil))
        let decoded = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        let reader = try #require(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        reader.draw(decoded, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        let bytes = try #require(reader.data)
        let pixel = (0..<4).map { bytes.load(fromByteOffset: $0, as: UInt8.self) }
        #expect(pixel[0] > 250 && pixel[1] < 5 && pixel[2] < 5 && pixel[3] > 250)
    }
    #endif
}
