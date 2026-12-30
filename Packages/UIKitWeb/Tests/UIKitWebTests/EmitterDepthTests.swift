// Emitter particles in depth (Layers/CAEmitterLayer.swift): born at emitterZPosition (spread
// through a cuboid's depth or a sphere's ball), pulled along z by zAcceleration, sent within the
// cone of emissionRange, and drawn through the sublayer transform when the layer preserves
// depth, so near ones draw larger.
import Testing
import UIKit
@testable import UIKitWebCore

@MainActor private func emitter(_ configure: (CAEmitterLayer, CAEmitterCell) -> Void) -> CAEmitterLayer {
    UIKitScene.shared.removeAllWindows()
    let layer = CAEmitterLayer()
    layer.bounds = CGRect(x: 0, y: 0, width: 200, height: 200)
    layer.emitterPosition = CGPoint(x: 100, y: 100)
    let cell = CAEmitterCell()
    cell.birthRate = 10
    cell.lifetime = 5
    configure(layer, cell)
    layer.emitterCells = [cell]
    return layer
}

@Suite @MainActor struct EmitterDepthMotionTests {
    /// Born at the emitter's z and pulled along z: each particle is half the acceleration times
    /// its age squared further on, moving at the acceleration times its age.
    @Test func zAccelerationPullsAlongZ() {
        let layer = emitter { layer, cell in
            layer.emitterZPosition = 30
            cell.zAcceleration = 10
        }
        layer.step(1)
        #expect(layer.particles.count == 10)
        for p in layer.particles {
            let age = CGFloat(p.age)
            #expect(abs(p.z - (30 + 5 * age * age)) < 1e-6, "\(p.z) at \(age)")
            #expect(abs(p.velocityZ - 10 * age) < 1e-6)
            #expect(abs(p.position.x - 100) < 1e-9 && abs(p.position.y - 100) < 1e-9)
        }
        // A second frame keeps them on the same curve: the oldest, at 1.95 s, is at
        // 30 + 5 × 1.95² = 49.0125, not 54.0125 (issue 1376).
        layer.step(1)
        for p in layer.particles {
            let age = CGFloat(p.age)
            #expect(abs(p.z - (30 + 5 * age * age)) < 1e-6, "\(p.z) at \(age)")
            #expect(abs(p.velocityZ - 10 * age) < 1e-6)
        }
    }

    @Test func theSameTimeInShorterFramesEndsInTheSamePlace() {
        func run(_ frames: [Double]) -> [(CGPoint, CGFloat)] {
            let layer = emitter { layer, cell in
                layer.seed = 5
                cell.velocity = 20
                cell.xAcceleration = 4
                cell.yAcceleration = -6
                cell.zAcceleration = 10
            }
            // The same births in the first half second, then none, so only the moving differs.
            layer.step(0.5)
            layer.birthRate = 0
            for frame in frames { layer.step(frame) }
            return layer.particles.map { ($0.position, $0.z) }
        }
        let whole = run([1.5])
        let split = run([0.25, 0.25, 1])
        #expect(whole.count == split.count && !whole.isEmpty)
        for (a, b) in zip(whole, split) {
            #expect(abs(a.0.x - b.0.x) < 1e-6 && abs(a.0.y - b.0.y) < 1e-6 && abs(a.1 - b.1) < 1e-6)
        }
    }

    /// A range of π/6 about the plane's x axis sends every particle within 30° of it, some of
    /// them out of the plane.
    @Test func theRangeIsAConeAboutTheDirection() {
        let layer = emitter { layer, cell in
            layer.seed = 3
            cell.birthRate = 100
            cell.velocity = 50
            cell.emissionRange = .pi / 6
        }
        layer.step(1)
        #expect(layer.particles.count == 100)
        let limit = _cos(Double.pi / 6) - 1e-9
        for p in layer.particles {
            let speed = Double((p.velocity.dx * p.velocity.dx + p.velocity.dy * p.velocity.dy + p.velocityZ * p.velocityZ).squareRoot())
            #expect(abs(speed - 50) < 1e-6)
            #expect(Double(p.velocity.dx) / speed >= limit, "\(p.velocity) \(p.velocityZ)")
        }
        #expect(layer.particles.contains { abs($0.velocityZ) > 1 })
        #expect(layer.particles.contains { $0.velocity.dy > 1 } && layer.particles.contains { $0.velocity.dy < -1 })
    }

    /// A cuboid spreads births through its depth in the volume mode; a sphere through its ball.
    @Test func cuboidsAndSpheresSpreadBirthsInDepth() {
        let box = emitter { layer, cell in
            layer.emitterShape = .cuboid
            layer.emitterMode = .volume
            layer.emitterSize = CGSize(width: 40, height: 40)
            layer.emitterDepth = 60
            layer.emitterZPosition = 10
            cell.birthRate = 50
        }
        box.step(1)
        #expect(box.particles.allSatisfy { $0.z >= -20 - 1e-9 && $0.z <= 40 + 1e-9 })
        #expect(box.particles.contains { $0.z > 25 } && box.particles.contains { $0.z < -5 })
        let ball = emitter { layer, cell in
            layer.emitterShape = .sphere
            layer.emitterMode = .volume
            layer.emitterSize = CGSize(width: 80, height: 80)
            cell.birthRate = 50
        }
        ball.step(1)
        for p in ball.particles {
            let dx = Double(p.position.x - 100), dy = Double(p.position.y - 100), dz = Double(p.z)
            #expect((dx * dx + dy * dy + dz * dz).squareRoot() <= 40 + 1e-6)
        }
        #expect(ball.particles.contains { abs($0.z) > 5 })
    }
}

@Suite @MainActor struct EmitterDepthDrawingTests {
    /// Under m34 = -1/500, a particle 250 towards the viewer draws at twice its size and twice
    /// as far from the anchor when the layer preserves depth; a flat layer draws it where it is.
    @Test func preservesDepthDrawsThroughThePerspective() throws {
        let layer = emitter { layer, cell in
            layer.emitterPosition = CGPoint(x: 150, y: 100)
            layer.emitterZPosition = 250
        }
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / 500
        layer.sublayerTransform = perspective
        layer.step(0.2)
        let particle = try #require(layer.particles.first)
        let flat = try #require(layer.shownPlace(of: particle))
        #expect(flat.point == CGPoint(x: 150, y: 100) && flat.factor == 1)
        layer.preservesDepth = true
        let deep = try #require(layer.shownPlace(of: particle))
        #expect(abs(deep.factor - 2) < 1e-9)
        #expect(abs(deep.point.x - 200) < 1e-9 && abs(deep.point.y - 100) < 1e-9, "\(deep.point)")
    }

    /// A particle behind the eye is not drawn.
    @Test func particlesBehindTheEyeAreNotDrawn() throws {
        let layer = emitter { layer, _ in layer.emitterZPosition = 600 }
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / 500
        layer.sublayerTransform = perspective
        layer.preservesDepth = true
        layer.step(0.2)
        let particle = try #require(layer.particles.first)
        #expect(layer.shownPlace(of: particle) == nil)
    }
}
