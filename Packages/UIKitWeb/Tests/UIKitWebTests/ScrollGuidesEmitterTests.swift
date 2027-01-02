// A scroll view's content and frame layout guides (Controls/UIScrollView.swift,
// Layout/LayoutEngine.swift), a text view's typing attributes and range scrolling
// (Controls/UITextView.swift), and the emitter layer's particles, cell timing, nested cells and the layer's clock
// (Layers/CAEmitterLayer.swift).
import Testing
import UIKit
import WebGraphics
@testable import UIKitWebCore

@Suite @MainActor struct ScrollGuidesEmitterTests {
    private func window() -> UIWindow {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.textEngine = SyntheticTextEngine()
        scene.configureScreen(size: CGSize(width: 320, height: 480), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.makeKeyAndVisible()
        return window
    }

    /// The reading tracker's and swipe interaction's setup: content pinned to the content guide's
    /// edges and as wide as the frame guide.
    @Test func theContentGuidesSolvedSizeIsTheContentSize() {
        let window = window()
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.addSubview(scroll)
        let content = UIView()
        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            content.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
            content.heightAnchor.constraint(equalToConstant: 1200),
        ])
        window.layoutIfNeeded()
        #expect(content.frame == CGRect(x: 0, y: 0, width: 320, height: 1200))
        #expect(scroll.contentSize == CGSize(width: 320, height: 1200))
        #expect(scroll.contentLayoutGuide.layoutFrame == CGRect(x: 0, y: 0, width: 320, height: 1200))
        #expect(scroll.contentLayoutGuide === scroll.contentLayoutGuide && scroll.contentLayoutGuide.owningView === scroll)
        // The content now scrolls to its end.
        scroll.setContentOffset(CGPoint(x: 0, y: 5000), animated: false)
        #expect(scroll.contentOffset.y == 720)
    }

    @Test func theFrameGuideIsTheVisiblePart() {
        let window = window()
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 200, height: 300))
        scroll.contentSize = CGSize(width: 200, height: 900)
        window.addSubview(scroll)
        scroll.contentOffset = CGPoint(x: 0, y: 100)
        let badge = UIView()
        badge.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(badge)
        NSLayoutConstraint.activate([
            badge.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -10),
            badge.bottomAnchor.constraint(equalTo: scroll.frameLayoutGuide.bottomAnchor, constant: -10),
            badge.widthAnchor.constraint(equalToConstant: 20),
            badge.heightAnchor.constraint(equalToConstant: 20),
        ])
        window.layoutIfNeeded()
        // In the content's coordinates: the visible rectangle starts 100 points down.
        #expect(badge.frame == CGRect(x: 170, y: 370, width: 20, height: 20))
        // A scroll view whose content guide no constraint names keeps the size it was given.
        #expect(scroll.contentSize == CGSize(width: 200, height: 900))
    }

    /// Reading the content guide with nothing constraining it leaves the size the app set: the
    /// guide's frame is that rectangle, and the offset stays (#375).
    @Test func anUnconstrainedContentGuideKeepsTheGivenSize() {
        let window = window()
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 200, height: 300))
        scroll.contentSize = CGSize(width: 200, height: 900)
        window.addSubview(scroll)
        scroll.contentOffset = CGPoint(x: 0, y: 100)
        let badge = UIView()
        badge.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(badge)
        NSLayoutConstraint.activate([
            badge.trailingAnchor.constraint(equalTo: scroll.frameLayoutGuide.trailingAnchor, constant: -10),
            badge.bottomAnchor.constraint(equalTo: scroll.frameLayoutGuide.bottomAnchor, constant: -10),
            badge.widthAnchor.constraint(equalToConstant: 20),
            badge.heightAnchor.constraint(equalToConstant: 20),
        ])
        _ = scroll.contentLayoutGuide
        window.layoutIfNeeded()
        #expect(scroll.contentSize == CGSize(width: 200, height: 900))
        #expect(scroll.contentLayoutGuide.layoutFrame == CGRect(x: 0, y: 0, width: 200, height: 900))
        #expect(scroll.contentOffset == CGPoint(x: 0, y: 100))
        #expect(badge.frame == CGRect(x: 170, y: 370, width: 20, height: 20))
    }

    /// The drag-delete prototype's keyboard: the attributes set are what is typed next, until
    /// the selection moves.
    @Test func typedTextTakesTheTypingAttributes() {
        _ = window()
        let view = UITextView(frame: CGRect(x: 0, y: 0, width: 300, height: 200))
        let plain = UIFont.systemFont(ofSize: 17)
        let bold = UIFont.boldSystemFont(ofSize: 17)
        view.attributedText = NSAttributedString(string: "ab", attributes: [.font: plain])
        view.selectedRange = NSRange(location: 2, length: 0)
        #expect((view.typingAttributes[.font] as? UIFont) === plain)
        let red = UIColor.red
        view.typingAttributes = [.font: bold, .foregroundColor: red]
        view.insertText("cd")
        let text = view.attributedText!
        #expect(text.string == "abcd")
        #expect((text.attributes(at: 0, effectiveRange: nil)[.font] as? UIFont) === plain)
        #expect((text.attributes(at: 2, effectiveRange: nil)[.font] as? UIFont) === bold)
        #expect((text.attributes(at: 3, effectiveRange: nil)[.foregroundColor] as? UIColor) === red)
        // After the typed text the caret takes its attributes; a moved selection takes the
        // attributes of the text it lands in.
        #expect((view.typingAttributes[.font] as? UIFont) === bold)
        view.selectedRange = NSRange(location: 1, length: 0)
        #expect((view.typingAttributes[.font] as? UIFont) === plain)
    }

    @Test func scrollRangeToVisibleBringsTheEndIntoView() {
        let window = window()
        let view = UITextView(frame: CGRect(x: 0, y: 0, width: 200, height: 60))
        window.addSubview(view)
        view.text = (1...40).map { "line \($0)" }.joined(separator: "\n")
        window.layoutIfNeeded()
        view.contentSize = CGSize(width: 200, height: view.contentHeight(for: 200))
        #expect(view.contentOffset.y == 0)
        let length = (view.text ?? "").utf16.count
        view.scrollRangeToVisible(NSRange(location: length, length: 0))
        let caret = view.caretRect(for: UITextPosition(offset: length))
        #expect(view.contentOffset.y > 0)
        #expect(caret.maxY <= view.contentOffset.y + view.bounds.height + 0.5 && caret.minY >= view.contentOffset.y - 0.5)
    }

    /// The reading tracker's confetti: a cell's birth rate, lifetime, velocity and gravity.
    @Test func cellsEmitMoveAndRetireParticles() {
        _ = window()
        let layer = CAEmitterLayer()
        layer.bounds = CGRect(x: 0, y: 0, width: 200, height: 200)
        layer.emitterPosition = CGPoint(x: 100, y: 0)
        layer.emitterShape = .line
        layer.emitterSize = CGSize(width: 200, height: 1)
        let cell = CAEmitterCell()
        cell.birthRate = 10
        cell.lifetime = 2
        cell.velocity = 50
        cell.emissionLongitude = .pi / 2   // down the screen
        cell.yAcceleration = 100
        layer.emitterCells = [cell]
        #expect(layer.isAnimating)
        layer.step(1)
        #expect(layer.particles.count == 10)
        for particle in layer.particles {
            #expect(particle.position.x >= 0 && particle.position.x <= 200)
            #expect(particle.position.y > 0 && particle.velocity.dy > 50)
        }
        // The first born is the farthest down; nothing outlives its two seconds.
        #expect(layer.particles[0].position.y > layer.particles[9].position.y)
        layer.step(1)
        #expect(layer.particles.count == 20)
        layer.birthRate = 0
        layer.step(2.5)
        #expect(layer.particles.isEmpty)
        #expect(!layer.isAnimating)
    }

    @Test func theSeedRepeatsTheParticles() {
        func run(seed: UInt32) -> [CGPoint] {
            let layer = CAEmitterLayer()
            layer.seed = seed
            layer.emitterShape = .circle
            layer.emitterMode = .outline
            layer.emitterSize = CGSize(width: 100, height: 100)
            layer.emitterPosition = CGPoint(x: 50, y: 50)
            let cell = CAEmitterCell()
            cell.birthRate = 20
            cell.lifetime = 5
            cell.emissionRange = .pi
            layer.emitterCells = [cell]
            layer.step(0.5)
            return layer.particles.map(\.position)
        }
        let first = run(seed: 7)
        #expect(first.count == 10)
        #expect(first == run(seed: 7))
        #expect(first != run(seed: 8))
        // On the outline: fifty points from the centre.
        for point in first {
            let distance = ((point.x - 50) * (point.x - 50) + (point.y - 50) * (point.y - 50)).squareRoot()
            #expect(abs(distance - 50) < 0.01)
        }
    }

    /// A particle's colour multiplies its image: white leaves it, any other colour tints it
    /// through the image's own alpha.
    @Test func particleColoursTintTheirImages() {
        #expect(CAEmitterLayer.tint((r: 1, g: 1, b: 1, a: 0.5)) == nil)
        #expect(CAEmitterLayer.tint((r: 1.2, g: 1, b: 1, a: 1)) == nil)
        #expect(CAEmitterLayer.tint((r: 1, g: 0.5, b: -1, a: 1)) == RGBA(red: 1, green: 0.5, blue: 0, alpha: 1))
        #if !canImport(CoreGraphics) || os(WASI)
        func blends(_ colour: CGColor) -> Int {
            let window = window()
            let image = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { context in
                UIColor.white.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
            }
            let layer = CAEmitterLayer()
            layer.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
            layer.emitterPosition = CGPoint(x: 50, y: 50)
            let cell = CAEmitterCell()
            cell.birthRate = 4
            cell.lifetime = 10
            cell.contents = image.cgImage
            cell.color = colour
            layer.emitterCells = [cell]
            window.layer.addSublayer(layer)
            layer.step(1)
            UIKitScene.shared.layout(in: CGSize(width: 320, height: 480))
            return UIKitScene.shared.render(scale: 2, background: false).commands.filter {
                if case .beginBlend(.multiply, _) = $0 { return true } else { return false }
            }.count
        }
        #expect(blends(CGColor(red: 1, green: 1, blue: 1, alpha: 1)) == 0)
        #expect(blends(CGColor(red: 1, green: 0, blue: 0, alpha: 1)) == 4)
        #endif
    }

    /// The additive mode adds each particle's colours to what is under it: one plus-lighter
    /// group around every particle, and none in the other modes.
    @Test func additiveParticlesAddTheirColours() {
        #if !canImport(CoreGraphics) || os(WASI)
        func lighter(_ mode: CAEmitterLayerRenderMode) -> Int {
            let window = window()
            let image = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { context in
                UIColor.orange.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
            }
            let layer = CAEmitterLayer()
            layer.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
            layer.emitterPosition = CGPoint(x: 50, y: 50)
            layer.renderMode = mode
            let cell = CAEmitterCell()
            cell.birthRate = 4
            cell.lifetime = 10
            cell.contents = image.cgImage
            layer.emitterCells = [cell]
            window.layer.addSublayer(layer)
            layer.step(1)
            UIKitScene.shared.layout(in: CGSize(width: 320, height: 480))
            return UIKitScene.shared.render(scale: 2, background: false).commands.filter {
                if case .beginBlend(.plusLighter, _) = $0 { return true } else { return false }
            }.count
        }
        #expect(lighter(.additive) == 4)
        #expect(lighter(.unordered) == 0)
        #expect(lighter(.backToFront) == 0)
        #endif
    }

    /// A cell emits only in its active time: from its begin time for its duration, on the
    /// layer's clock; once that is over and its particles are gone the layer stops.
    @Test func cellsEmitOnlyInTheirActiveTime() {
        let layer = CAEmitterLayer()
        layer.emitterPosition = CGPoint(x: 50, y: 50)
        let cell = CAEmitterCell()
        cell.birthRate = 10
        cell.lifetime = 3
        cell.beginTime = 1
        cell.duration = 2
        layer.emitterCells = [cell]
        layer.step(1)
        #expect(layer.particles.isEmpty)
        #expect(layer.isAnimating)
        layer.step(1)
        #expect(layer.particles.count == 10)
        layer.step(2)   // active until 3 of these 4 seconds
        #expect(layer.particles.count == 20)
        layer.step(3)
        #expect(layer.particles.isEmpty)
        #expect(!layer.isAnimating)
    }

    /// The active window follows CAMediaTiming: repeats, autoreverse, repeatDuration, the
    /// offset into it and the speed of its clock.
    @Test func aCellsActiveWindowFollowsItsTiming() {
        let cell = CAEmitterCell()
        #expect(cell.activeWindow?.start == 0 && cell.activeWindow?.end == .infinity)
        cell.duration = 1
        cell.repeatCount = 3
        #expect(cell.activeWindow?.end == 3)
        cell.speed = 2
        #expect(cell.activeWindow?.end == 1.5)
        cell.timeOffset = 1
        #expect(cell.activeWindow?.end == 1)
        cell.autoreverses = true
        #expect(cell.activeWindow?.end == 2.5)
        cell.repeatDuration = 4
        #expect(cell.activeWindow?.end == 1.5)
        cell.beginTime = 0.5
        #expect(cell.activeWindow?.start == 0.5 && cell.activeWindow?.end == 2)
        cell.speed = -1
        #expect(cell.activeWindow == nil)
        cell.speed = 0
        #expect(cell.activeWindow?.end == .infinity)
        cell.timeOffset = 5
        #expect(cell.activeWindow == nil)
    }

    /// A cell's own cells run on each particle's age: a rocket bursts into sparks a second
    /// after it is born, from where it has climbed to.
    @Test func aParentBornAndDeadInOneStepStillEmits() {
        let layer = CAEmitterLayer()
        let parent = CAEmitterCell()
        parent.birthRate = 1
        parent.lifetime = 0.125
        let child = CAEmitterCell()
        child.birthRate = 16
        child.lifetime = 2
        let grandchild = CAEmitterCell()
        grandchild.birthRate = 16
        grandchild.lifetime = 0.0625
        child.emitterCells = [grandchild]
        parent.emitterCells = [child]
        layer.emitterCells = [parent]
        // Born half way through the second and gone by its end: its two children live on,
        // and so does nothing it couldn't have made.
        layer.step(1)
        #expect(layer.particles.filter { $0.cell === parent }.isEmpty)
        #expect(layer.particles.filter { $0.cell === child }.count == 2)
        #expect(layer.particles.allSatisfy { $0.age < $0.lifetime })
    }

    @Test func particlesEmitTheirOwnCells() {
        let layer = CAEmitterLayer()
        layer.emitterPosition = CGPoint(x: 100, y: 200)
        let rocket = CAEmitterCell()
        rocket.birthRate = 2
        rocket.lifetime = 2
        rocket.velocity = 100
        rocket.emissionLongitude = -.pi / 2   // up the screen
        let spark = CAEmitterCell()
        spark.birthRate = 50
        spark.lifetime = 1
        spark.velocity = 20
        spark.emissionRange = .pi
        spark.beginTime = 1
        spark.duration = 0.1
        rocket.emitterCells = [spark]
        layer.emitterCells = [rocket]
        func count(_ cell: CAEmitterCell) -> Int { layer.particles.filter { $0.cell === cell }.count }
        layer.step(0.5)
        #expect(count(rocket) == 1 && count(spark) == 0)
        layer.step(1)
        // The first rocket, now 1.25 seconds old, burst between 1 and 1.1: five sparks, born
        // 100 to 110 points above the emitter and drifting at 20 points a second since.
        #expect(count(rocket) == 3)
        #expect(count(spark) == 5)
        for particle in layer.particles where particle.cell === spark {
            #expect(abs(particle.position.x - 100) <= 5.01)
            #expect(particle.position.y >= 84.99 && particle.position.y <= 105.01)
        }
        layer.step(1)
        // The first rocket and its sparks are gone; the next two rockets burst.
        #expect(count(rocket) == 4)
        #expect(count(spark) == 10)
    }

    /// Ten particles a second, each living two seconds, falling from the top edge.
    private func fountain() -> CAEmitterLayer {
        let layer = CAEmitterLayer()
        layer.bounds = CGRect(x: 0, y: 0, width: 200, height: 200)
        layer.emitterPosition = CGPoint(x: 100, y: 0)
        let cell = CAEmitterCell()
        cell.birthRate = 10
        cell.lifetime = 2
        cell.velocity = 50
        cell.emissionLongitude = .pi / 2
        layer.emitterCells = [cell]
        return layer
    }

    @Test func particlesRunOnTheLayersClock() {
        _ = window()
        let host = CALayer()
        let layer = fountain()
        host.addSublayer(layer)
        // Twice as fast: half a second of frames is a second of particles.
        layer.speed = 2
        layer.advance(elapsed: 0.5)
        #expect(abs(layer.emitTime - 1) < 1e-9)
        #expect(layer.particles.count == 10)
        // A stopped superlayer freezes them and lets the frames go.
        let before = layer.particles.map(\.position)
        host.speed = 0
        #expect(!layer.isAnimating)
        layer.advance(elapsed: 1)
        #expect(layer.particles.map(\.position) == before)
        // Running again, they carry on from where they were.
        host.speed = 1
        #expect(layer.isAnimating)
        layer.advance(elapsed: 0.25)
        #expect(abs(layer.emitTime - 1.5) < 1e-9)
        #expect(layer.particles.count == 15)
    }

    @Test func aLaterTimeOffsetRunsTheParticlesOn() {
        _ = window()
        let layer = fountain()
        // A second ahead: a second's particles already in flight. (The jump is measured on the
        // real clock, so it can be a hair off the offset's change.)
        layer.timeOffset = 1.05
        #expect(abs(layer.emitTime - 1.05) < 1e-6)
        #expect(layer.particles.count == 10)
        // Far ahead, only the last two seconds' particles are alive.
        layer.timeOffset = 101.05
        #expect(abs(layer.emitTime - 101.05) < 1e-6)
        #expect(layer.particles.count == 20)
        #expect(layer.particles.allSatisfy { $0.age < 2 })
        // Back again leaves them as they are.
        layer.timeOffset = 0
        #expect(abs(layer.emitTime - 101.05) < 1e-6)
        #expect(layer.particles.count == 20)
    }

    @Test func aClockJumpKeepsParticlesTheCellsNoLongerMake() {
        _ = window()
        let layer = fountain()
        layer.advance(elapsed: 0.5)
        #expect(layer.particles.count == 5)
        // With the cells gone, the five already living (each with more than a second left)
        // still run on by a short jump rather than vanishing.
        let ages = layer.particles.map(\.age)
        layer.birthRate = 0
        layer.emitterCells = []
        layer.timeOffset += 0.1
        #expect(layer.particles.count == 5)
        #expect(zip(layer.particles.map(\.age), ages).allSatisfy { abs($0 - $1 - 0.1) < 0.01 })
        // A shorter lifetime for the layer can't cut short the lives they were born with: the
        // five run on through a jump longer than any new particle could live.
        let shortened = fountain()
        shortened.advance(elapsed: 0.5)
        shortened.lifetime = 0.1
        shortened.timeOffset += 0.5
        #expect(shortened.particles.filter { $0.lifetime > 1 }.count == 5)
        #expect(shortened.particles.filter { $0.lifetime > 1 }.allSatisfy { $0.age >= 0.5 })
    }
}

// emissionLatitude tilts a cell's direction out of the layer's plane; the layer draws flat, so
// only the velocity's part in the plane shows (CAEmitterLayer.born).
@Suite @MainActor struct EmissionLatitudeTests {
    private func layer(latitude: CGFloat) -> CAEmitterLayer {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        let layer = CAEmitterLayer()
        layer.bounds = CGRect(x: 0, y: 0, width: 200, height: 200)
        layer.emitterPosition = CGPoint(x: 100, y: 0)
        let cell = CAEmitterCell()
        cell.birthRate = 4
        cell.lifetime = 5
        cell.velocity = 60
        cell.emissionLongitude = .pi / 2
        cell.emissionLatitude = latitude
        layer.emitterCells = [cell]
        return layer
    }

    @Test func aLatitudeShrinksTheSpeedInThePlane() {
        let flat = layer(latitude: 0)
        flat.step(1)
        #expect(flat.particles.allSatisfy { abs($0.velocity.dy - 60) < 1e-9 && abs($0.velocity.dx) < 1e-9 })
        let tilted = layer(latitude: .pi / 3)
        tilted.step(1)
        #expect(!tilted.particles.isEmpty)
        #expect(tilted.particles.allSatisfy { abs($0.velocity.dy - 30) < 1e-6 }, "\(tilted.particles.map(\.velocity))")
        // The same births, half as far down.
        for (a, b) in zip(flat.particles, tilted.particles) {
            #expect(abs(b.position.y - a.position.y / 2) < 1e-6)
        }
    }

    @Test func aRightAngleSendsThemStraightOutOfThePlane() {
        let out = layer(latitude: .pi / 2)
        out.step(2)
        #expect(out.particles.count == 8)
        #expect(out.particles.allSatisfy { abs($0.position.y) < 1e-6 && abs($0.position.x - 100) < 1e-6 })
    }
}

/// backToFront draws every particle, of every cell, furthest first by its depth as drawn:
/// through the sublayer transform when the layer preserves depth, so a layer turned half way
/// round about y draws its nearest particles (by their own z) first.
@Suite @MainActor struct EmitterDrawnDepthTests {
    @Test func depthFollowsTheSublayerTransform() {
        let layer = CAEmitterLayer()
        layer.bounds = CGRect(x: 0, y: 0, width: 100, height: 100)
        layer.emitterPosition = CGPoint(x: 50, y: 50)
        layer.renderMode = .backToFront
        let toward = CAEmitterCell()
        toward.birthRate = 5
        toward.lifetime = 10
        toward.velocity = 20
        toward.emissionLatitude = .pi / 2
        let away = CAEmitterCell()
        away.birthRate = 5
        away.lifetime = 10
        away.velocity = 20
        away.emissionLatitude = -.pi / 2
        layer.emitterCells = [toward, away]
        layer.step(2)
        #expect(layer.particles.count >= 2)
        #expect(layer.particles.contains { $0.z > 1 } && layer.particles.contains { $0.z < -1 })
        // Flat: the particle's own z.
        #expect(layer.particles.allSatisfy { layer.shownDepth(of: $0) == $0.z })
        // Preserving depth, turned half way round: nearer is further.
        layer.preservesDepth = true
        var turned = CATransform3DMakeRotation(.pi, 0, 1, 0)
        turned.m34 = -1 / 500
        layer.sublayerTransform = turned
        #expect(layer.particles.allSatisfy { abs(layer.shownDepth(of: $0) + $0.z) < 0.01 })
    }

    #if !canImport(CoreGraphics) || os(WASI)
    /// A cell's contentsRect picks the frame of a sprite sheet its particles draw, and its
    /// nearest filters draw it hard.
    @Test func aCellDrawsItsContentsRect() throws {
        let pixels = try #require(CGDataProvider(data: Data([255, 0, 0, 255, 0, 0, 255, 255, 0, 255, 0, 255, 9, 9, 9, 255])))
        let sheet = try #require(CGImage(width: 4, height: 1, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 16,
                                         space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(alphaInfo: .premultipliedLast),
                                         provider: pixels, decode: nil, shouldInterpolate: true, intent: .defaultIntent))
        let cell = CAEmitterCell()
        cell.contents = sheet
        #expect(CAEmitterLayer.cellImage(sheet, cell: cell)?.width == 4)
        cell.contentsRect = CGRect(x: 0.5, y: 0, width: 0.25, height: 1)
        #expect(CAEmitterLayer.cellImage(sheet, cell: cell)?.width == 1)
        #expect(CAEmitterLayer.cellImage(sheet, cell: cell)?.shouldInterpolate == true)
        cell.minificationFilter = "nearest"
        cell.magnificationFilter = "nearest"
        #expect(CAEmitterLayer.cellImage(sheet, cell: cell)?.shouldInterpolate == false)
        cell.contentsRect = CGRect(x: 2, y: 0, width: 1, height: 1)
        #expect(CAEmitterLayer.cellImage(sheet, cell: cell) == nil)
    }
    #endif
}

