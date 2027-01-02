// CAEmitterLayer and CAEmitterCell (Docs/elements/UIKit/Layers.md, "Emitter layers"): a layer
// that emits particles of its cells while it is on screen. Each frame the scene's clock
// advances the layer (as it turns activity indicators): every cell gives birth at its birth
// rate (times the layer's), each particle moves at its velocity under the cell's acceleration
// and grows, fades, recolours and spins at the cell's speeds until its lifetime runs out; the
// layer then paints the living particles as the cell's `contents` image, centred on each
// particle at the particle's scale, angle and alpha.
//
// A value's range varies it uniformly either side of the cell's value (`velocity` ±
// `velocityRange`); the direction is `emissionLongitude` ± `emissionRange` in the layer's
// plane, so a range of π emits in every direction. The layer's coordinates are UIKit's, y
// down: a positive `yAcceleration` pulls particles down the screen. The random numbers come
// from the layer's `seed`, so a layer with the same cells and seed emits the same particles.
//
// A cell is timed as Core Animation times it (CAMediaTiming): it emits from its `beginTime`
// for its `duration` (repeated by `repeatCount` or for `repeatDuration`, twice as long when it
// autoreverses; a duration of 0 emits for ever), `timeOffset` starting it part way through and
// `speed` running its clock faster or slower. A top-level cell's clock is the layer's, from
// when it started emitting; a cell in a cell's `emitterCells` runs on each particle's age, so
// every particle of the outer cell emits the inner cell's particles from where it is, as a
// firework's rocket bursts into sparks. Particles do not take on their parent's velocity.
//
// The layer's own clock (Layers/LayerTiming.swift) drives the particles: they move at the
// product of the speeds from the root down to the layer, so a speed of 0 on the layer or a
// superlayer freezes them where they are, and a speed of 2 runs them twice as fast; a new
// speed carries them on from where they are. A `timeOffset` or `beginTime` change that moves
// the layer's time forward runs the particles on by the difference at once, so a layer can
// start with its particles already in flight; moving it back leaves them as they are.
//
// Particles move in depth too. A cell's direction is `emissionLongitude` in the layer's plane
// tilted out of it by `emissionLatitude`, and `emissionRange` is the half angle of a cone
// around that direction (π: every direction). They are born at `emitterZPosition`, spread
// through `emitterDepth` by a cuboid and through the ball by a sphere in the volume mode, and
// `zAcceleration` pulls them along z. A flat layer draws them where they are in its plane; with
// `preservesDepth` they are drawn through the layer's `sublayerTransform` about its anchor, so
// under perspective the near ones draw larger and further out. `backToFront` draws the
// furthest first.

#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

public struct CAEmitterLayerEmitterShape: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let point = CAEmitterLayerEmitterShape(rawValue: "point")
    public static let line = CAEmitterLayerEmitterShape(rawValue: "line")
    public static let rectangle = CAEmitterLayerEmitterShape(rawValue: "rectangle")
    public static let cuboid = CAEmitterLayerEmitterShape(rawValue: "cuboid")
    public static let circle = CAEmitterLayerEmitterShape(rawValue: "circle")
    public static let sphere = CAEmitterLayerEmitterShape(rawValue: "sphere")
}

public struct CAEmitterLayerEmitterMode: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let points = CAEmitterLayerEmitterMode(rawValue: "points")
    public static let outline = CAEmitterLayerEmitterMode(rawValue: "outline")
    public static let surface = CAEmitterLayerEmitterMode(rawValue: "surface")
    public static let volume = CAEmitterLayerEmitterMode(rawValue: "volume")
}

public struct CAEmitterLayerRenderMode: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let unordered = CAEmitterLayerRenderMode(rawValue: "unordered")
    public static let oldestFirst = CAEmitterLayerRenderMode(rawValue: "oldestFirst")
    public static let oldestLast = CAEmitterLayerRenderMode(rawValue: "oldestLast")
    public static let backToFront = CAEmitterLayerRenderMode(rawValue: "backToFront")
    public static let additive = CAEmitterLayerRenderMode(rawValue: "additive")
}

/// The description of one kind of particle an emitter layer emits.
@preconcurrency @MainActor
open class CAEmitterCell {
    open var name: String?
    open var isEnabled = true
    /// Particles born per second (times the layer's `birthRate`).
    open var birthRate: Float = 0
    /// Seconds a particle lives, ± `lifetimeRange` (times the layer's `lifetime`).
    open var lifetime: Float = 0
    open var lifetimeRange: Float = 0
    /// The direction particles leave in, radians from the x axis in the layer's plane, ±
    /// `emissionRange`. The latitude tilts it out of the plane, towards the viewer for a
    /// positive angle: the layer draws its particles flat, as when it doesn't preserve depth,
    /// so only the part of the velocity in the plane shows, the speed times the latitude's
    /// cosine (a latitude of a right angle sends them straight out, where they stand still).
    open var emissionLatitude: CGFloat = 0
    open var emissionLongitude: CGFloat = 0
    open var emissionRange: CGFloat = 0
    /// Points per second, ± `velocityRange` (times the layer's `velocity`).
    open var velocity: CGFloat = 0
    open var velocityRange: CGFloat = 0
    /// Points per second per second.
    open var xAcceleration: CGFloat = 0
    open var yAcceleration: CGFloat = 0
    open var zAcceleration: CGFloat = 0
    /// The size the contents image is drawn at, ± `scaleRange`, changing by `scaleSpeed` a
    /// second (times the layer's `scale`).
    open var scale: CGFloat = 1
    open var scaleRange: CGFloat = 0
    open var scaleSpeed: CGFloat = 0
    /// Radians a second, ± `spinRange` (times the layer's `spin`).
    open var spin: CGFloat = 0
    open var spinRange: CGFloat = 0
    /// The colour the particle starts at (its alpha the particle's), each component ± its
    /// range, changing by its speed a second.
    open var color: CGColor? = CGColor(red: 1, green: 1, blue: 1, alpha: 1)
    open var redRange: Float = 0
    open var greenRange: Float = 0
    open var blueRange: Float = 0
    open var alphaRange: Float = 0
    open var redSpeed: Float = 0
    open var greenSpeed: Float = 0
    open var blueSpeed: Float = 0
    open var alphaSpeed: Float = 0
    /// The image each particle draws (a CGImage), and its part and pixels per point.
    open var contents: Any?
    open var contentsRect = CGRect(x: 0, y: 0, width: 1, height: 1)
    open var contentsScale: CGFloat = 1
    open var minificationFilter = "linear"
    open var magnificationFilter = "linear"
    open var minificationFilterBias: Float = 0
    /// Cells each particle of this cell emits from where it is, on the particle's age as
    /// their clock.
    open var emitterCells: [CAEmitterCell]?
    open var style: [AnyHashable: Any]?
    open var beginTime: Double = 0
    open var duration: Double = 0
    open var speed: Float = 1
    open var timeOffset: Double = 0
    open var repeatCount: Float = 0
    open var repeatDuration: Double = 0
    open var autoreverses = false
    /// What the cell shows outside its active time: kept, as a cell emits only in that time.
    open var fillMode: CAMediaTimingFillMode = .removed

    public init() {}

    open class func defaultValue(forKey key: String) -> Any? { nil }
    open func shouldArchiveValue(forKey key: String) -> Bool { true }

    /// When the cell emits, in its parent's time (the layer's, or the emitting particle's
    /// age): from its begin time until its active duration has run, at its speed.
    var activeWindow: (start: Double, end: Double)? {
        let active: Double
        if duration <= 0 {
            active = .infinity
        } else if repeatDuration > 0 {
            active = repeatDuration
        } else {
            active = duration * Double(max(1, repeatCount)) * (autoreverses ? 2 : 1)
        }
        let rest = active - max(0, timeOffset)
        guard rest > 0 else { return nil }
        if speed > 0 { return (beginTime, rest.isInfinite ? .infinity : beginTime + rest / Double(speed)) }
        // A stopped clock stays at its offset: inside the active duration, it emits for ever.
        if speed == 0 { return (beginTime, .infinity) }
        return nil
    }

    /// The part of `from..<to`, in its parent's time, when the cell emits.
    func activeSpan(from: Double, to: Double) -> (lo: Double, hi: Double)? {
        guard let window = activeWindow else { return nil }
        let lo = max(from, window.start), hi = min(to, window.end)
        return hi > lo ? (lo, hi) : nil
    }
}

/// A layer that emits, animates and draws particles of its cells.
@preconcurrency @MainActor
open class CAEmitterLayer: CALayer {
    open var emitterCells: [CAEmitterCell]? { didSet { startEmitting() } }
    /// Multipliers on every cell's values.
    open var birthRate: Float = 1 { didSet { startEmitting() } }
    open var lifetime: Float = 1
    open var velocity: Float = 1
    open var scale: Float = 1
    open var spin: Float = 1
    /// Where particles are born: the shape's centre, size and kind, in the layer's coordinates.
    open var emitterPosition = CGPoint.zero
    open var emitterZPosition: CGFloat = 0
    open var emitterSize = CGSize.zero
    open var emitterDepth: CGFloat = 0
    open var emitterShape: CAEmitterLayerEmitterShape = .point
    open var emitterMode: CAEmitterLayerEmitterMode = .volume
    open var renderMode: CAEmitterLayerRenderMode = .unordered
    open var preservesDepth = false
    /// The random numbers' seed: a new seed starts the sequence over.
    open var seed: UInt32 = 0 { didSet { random = EmitterRandom(seed: seed) } }

    public required init() { super.init() }
    public override init(layer: Any) { super.init(layer: layer) }

    override func copyLayerState(from other: CALayer) {
        super.copyLayerState(from: other)
        guard let other = other as? CAEmitterLayer else { return }
        emitterCells = other.emitterCells
        birthRate = other.birthRate; lifetime = other.lifetime; velocity = other.velocity
        scale = other.scale; spin = other.spin
        emitterPosition = other.emitterPosition; emitterZPosition = other.emitterZPosition
        emitterSize = other.emitterSize; emitterDepth = other.emitterDepth
        emitterShape = other.emitterShape; emitterMode = other.emitterMode
        renderMode = other.renderMode; preservesDepth = other.preservesDepth; seed = other.seed
        random = EmitterRandom(seed: other.seed)
    }

    /// One living particle, in the layer's coordinates.
    struct Particle {
        var cell: CAEmitterCell
        var position: CGPoint
        var velocity: CGVector
        var acceleration: CGVector
        var age: Double = 0
        var lifetime: Double
        var scale: CGFloat
        var scaleSpeed: CGFloat
        var angle: CGFloat = 0
        var spin: CGFloat
        var color: (r: Float, g: Float, b: Float, a: Float)
        var colorSpeed: (r: Float, g: Float, b: Float, a: Float)
        /// The fraction of a particle each of its cell's own cells owes so far.
        var owed: [Double] = []
        /// Its place, speed and acceleration along z (towards the viewer).
        var z: CGFloat = 0
        var velocityZ: CGFloat = 0
        var accelerationZ: CGFloat = 0
    }

    /// The living particles, oldest first.
    private(set) var particles: [Particle] = []
    /// The fraction of a particle each cell owes from the frames so far.
    private var owed: [ObjectIdentifier: Double] = [:]
    private var random = EmitterRandom(seed: 0)
    private var registered = false
    /// Seconds since the layer started emitting: its cells' clock.
    private(set) var emitTime: Double = 0
    /// Cells nested deeper than this emit nothing.
    static let nestingLimit = 8
    /// No more than this many particles live at once, whatever the rates.
    static let particleLimit = 4000

    /// Joins the scene's clock while there are particles to make or move.
    func startEmitting() {
        guard !registered, !isPresentationLayer, isEmitting || !particles.isEmpty, effectiveSpeed != 0 else { return }
        registered = true
        UIKitScene.shared.spinners.append(WeakActivityIndicator(view: self))
        UIKitScene.shared.setNeedsFrame()
    }

    /// A cell still to emit: enabled, with births and a life, its active time not yet over.
    private var isEmitting: Bool {
        birthRate > 0 && (emitterCells ?? []).contains { cell in
            guard cell.isEnabled, cell.birthRate > 0, cell.lifetime + cell.lifetimeRange > 0,
                  let window = cell.activeWindow else { return false }
            return window.end > emitTime
        }
    }

    /// Moves the cells' clock on by `elapsed` seconds with nothing born or kept: every particle
    /// living now would be dead by then.
    func skip(_ elapsed: Double) {
        guard elapsed > 0 else { return }
        emitTime += elapsed
        particles.removeAll()
        owed.removeAll()
    }

    /// Advances the particles by `elapsed` seconds: the old ones move and age, emitting their
    /// own cells' particles as they go, the dead go, and each cell's births for the part of the
    /// interval it is active join them, aged by when in it they were born.
    func step(_ elapsed: Double) {
        guard elapsed > 0 else { return }
        let from = emitTime, to = emitTime + elapsed
        emitTime = to
        let dt = CGFloat(elapsed)
        var newborn: [Particle] = []
        for i in particles.indices {
            var p = particles[i]
            let previousAge = p.age
            p.age += elapsed
            // Moved under constant acceleration, as a newborn is and as position(of:ago:) and
            // depth(of:ago:) assume, so the path doesn't depend on how the time is split into
            // frames (issue 1376).
            p.position.x += p.velocity.dx * dt + p.acceleration.dx * dt * dt / 2
            p.position.y += p.velocity.dy * dt + p.acceleration.dy * dt * dt / 2
            p.z += p.velocityZ * dt + p.accelerationZ * dt * dt / 2
            p.velocity.dx += p.acceleration.dx * dt
            p.velocity.dy += p.acceleration.dy * dt
            p.velocityZ += p.accelerationZ * dt
            p.scale += p.scaleSpeed * dt
            p.angle += p.spin * dt
            p.color.r += p.colorSpeed.r * Float(elapsed)
            p.color.g += p.colorSpeed.g * Float(elapsed)
            p.color.b += p.colorSpeed.b * Float(elapsed)
            p.color.a += p.colorSpeed.a * Float(elapsed)
            emitChildren(of: &p, from: previousAge, to: min(p.age, p.lifetime), into: &newborn, depth: 1)
            particles[i] = p
        }
        particles.removeAll { $0.age >= $0.lifetime }
        for cell in emitterCells ?? [] where cell.isEnabled {
            let rate = Double(cell.birthRate) * Double(birthRate)
            guard rate > 0 else { owed[ObjectIdentifier(cell)] = 0; continue }
            guard let span = cell.activeSpan(from: from, to: to) else { continue }
            let due = (owed[ObjectIdentifier(cell)] ?? 0) + rate * (span.hi - span.lo)
            let births = Int(due)
            owed[ObjectIdentifier(cell)] = due - Double(births)
            for n in 0..<births where particles.count + newborn.count < Self.particleLimit {
                // Spread over the active part: the first born ages longest.
                let bornAt = span.lo + (span.hi - span.lo) * (Double(n) + 0.5) / Double(births)
                let age = to - bornAt
                let start = birthPoint()
                guard var particle = born(cell, at: start.point, z: start.z, age: age) else { continue }
                // Oldest first: the particle ahead of what it has emitted already.
                let slot = newborn.count
                emitChildren(of: &particle, from: 0, to: min(age, particle.lifetime), into: &newborn, depth: 1)
                if particle.age < particle.lifetime { newborn.insert(particle, at: slot) }
            }
        }
        particles.append(contentsOf: newborn)
    }

    /// The particles `parent`'s cell's own cells emitted while it aged from `from` to `to`, born
    /// where it was then and aged to its present (the parent is `parent.age` old now).
    private func emitChildren(of parent: inout Particle, from: Double, to: Double, into newborn: inout [Particle], depth: Int) {
        guard depth <= Self.nestingLimit, to > from, let cells = parent.cell.emitterCells, !cells.isEmpty else { return }
        if parent.owed.count != cells.count { parent.owed = Array(repeating: 0, count: cells.count) }
        for (index, cell) in cells.enumerated() where cell.isEnabled {
            let rate = Double(cell.birthRate) * Double(birthRate)
            guard rate > 0, let span = cell.activeSpan(from: from, to: to) else { continue }
            let due = parent.owed[index] + rate * (span.hi - span.lo)
            let births = Int(due)
            parent.owed[index] = due - Double(births)
            for n in 0..<births where particles.count + newborn.count < Self.particleLimit {
                let bornAt = span.lo + (span.hi - span.lo) * (Double(n) + 0.5) / Double(births)
                let age = parent.age - bornAt
                guard var child = born(cell, at: Self.position(of: parent, ago: age), z: Self.depth(of: parent, ago: age), age: age) else { continue }
                let slot = newborn.count
                emitChildren(of: &child, from: 0, to: min(age, child.lifetime), into: &newborn, depth: depth + 1)
                if child.age < child.lifetime { newborn.insert(child, at: slot) }
            }
        }
    }

    /// How far along z a particle was `seconds` ago.
    static func depth(of particle: Particle, ago seconds: Double) -> CGFloat {
        let t = CGFloat(seconds)
        return particle.z - particle.velocityZ * t + particle.accelerationZ * t * t / 2
    }

    /// Where a particle was `seconds` ago, under its constant acceleration.
    static func position(of particle: Particle, ago seconds: Double) -> CGPoint {
        let t = CGFloat(seconds)
        return CGPoint(
            x: particle.position.x - particle.velocity.dx * t + particle.acceleration.dx * t * t / 2,
            y: particle.position.y - particle.velocity.dy * t + particle.acceleration.dy * t * t / 2)
    }

    private func born(_ cell: CAEmitterCell, at position: CGPoint, z: CGFloat, age: Double) -> Particle? {
        let life = Double(max(0, (cell.lifetime + cell.lifetimeRange * random.signed()) * lifetime))
        // One that has already died by now still counts while it has cells of its own: what it
        // emitted in its short life may be alive (the caller drops it after its children).
        guard life > age || (life > 0 && cell.emitterCells?.contains(where: { $0.isEnabled }) == true) else { return nil }
        let direction = emissionDirection(cell)
        let speed = (cell.velocity + cell.velocityRange * CGFloat(random.signed())) * CGFloat(velocity)
        let rgba = cell.color.flatMap { RGBA(cgColor: $0) } ?? RGBA(r: 255, g: 255, b: 255)
        func component(_ value: Double, _ range: Float) -> Float { min(1, max(0, Float(value) + range * random.signed())) }
        var particle = Particle(
            cell: cell,
            position: position,
            velocity: CGVector(dx: speed * direction.x, dy: speed * direction.y),
            acceleration: CGVector(dx: cell.xAcceleration, dy: cell.yAcceleration),
            lifetime: life,
            scale: (cell.scale + cell.scaleRange * CGFloat(random.signed())) * CGFloat(scale),
            scaleSpeed: cell.scaleSpeed * CGFloat(scale),
            spin: (cell.spin + cell.spinRange * CGFloat(random.signed())) * CGFloat(spin),
            color: (component(rgba.red, cell.redRange), component(rgba.green, cell.greenRange), component(rgba.blue, cell.blueRange), component(rgba.alpha, cell.alphaRange)),
            colorSpeed: (cell.redSpeed, cell.greenSpeed, cell.blueSpeed, cell.alphaSpeed))
        particle.z = z
        particle.velocityZ = speed * direction.z
        particle.accelerationZ = cell.zAcceleration
        // Born `age` seconds ago: moved on by then.
        let t = CGFloat(age)
        particle.age = age
        particle.z += particle.velocityZ * t + particle.accelerationZ * t * t / 2
        particle.velocityZ += particle.accelerationZ * t
        particle.position.x += particle.velocity.dx * t + particle.acceleration.dx * t * t / 2
        particle.position.y += particle.velocity.dy * t + particle.acceleration.dy * t * t / 2
        particle.velocity.dx += particle.acceleration.dx * t
        particle.velocity.dy += particle.acceleration.dy * t
        particle.scale += particle.scaleSpeed * t
        particle.angle = particle.spin * t
        particle.color.a += particle.colorSpeed.a * Float(age)
        return particle
    }

    /// A unit direction for a new particle: the cell's longitude in the plane, tilted out of
    /// it by its latitude, then turned within the cone of its range (uniform over the cone).
    private func emissionDirection(_ cell: CAEmitterCell) -> (x: CGFloat, y: CGFloat, z: CGFloat) {
        let lon = Double(cell.emissionLongitude), lat = Double(cell.emissionLatitude)
        let axis = (x: _cos(lat) * _cos(lon), y: _cos(lat) * _sin(lon), z: _sin(lat))
        let range = min(Double.pi, abs(Double(cell.emissionRange)))
        guard range > 0 else {
            _ = random.signed()   // the draw the cone would take, so the sequence stays the same
            return (CGFloat(axis.x), CGFloat(axis.y), CGFloat(axis.z))
        }
        // The angle from the axis: its cosine uniform from cos(range) to 1, so every direction
        // in the cone is as likely; then the turn about the axis.
        let cosTheta = 1 - Double(random.unit()) * (1 - _cos(range))
        let sinTheta = max(0, 1 - cosTheta * cosTheta).squareRoot()
        let phi = Double(random.unit()) * 2 * Double.pi
        // Two directions square to the axis: along the longitude's turn in the plane, and up
        // out of it.
        let side = (x: -_sin(lon), y: _cos(lon), z: 0.0)
        let up = (x: -_sin(lat) * _cos(lon), y: -_sin(lat) * _sin(lon), z: _cos(lat))
        let a = sinTheta * _cos(phi), b = sinTheta * _sin(phi)
        return (CGFloat(axis.x * cosTheta + side.x * a + up.x * b),
                CGFloat(axis.y * cosTheta + side.y * a + up.y * b),
                CGFloat(axis.z * cosTheta + side.z * a + up.z * b))
    }

    /// A point of the emitter shape and its depth: the centre for a point, else one on the
    /// line, in the rectangle or circle (or on its edge for the outline mode); a cuboid spreads
    /// it through `emitterDepth` in the volume mode, and a sphere through its ball (on its
    /// surface for the outline and surface modes).
    private func birthPoint() -> (point: CGPoint, z: CGFloat) {
        let z = emitterZPosition
        if emitterShape == .cuboid, emitterMode == .volume {
            let point = planePoint()
            return (point, z + emitterDepth / 2 * CGFloat(random.signed()))
        }
        if emitterShape == .sphere, emitterMode != .points {
            let radius = Double(emitterSize.width) / 2
            let cosA = Double(random.signed()), azimuth = Double(random.unit()) * 2 * Double.pi
            let sinA = max(0, 1 - cosA * cosA).squareRoot()
            let r = emitterMode == .volume ? radius * _pow(Double(random.unit()), 1.0 / 3) : radius
            let c = emitterPosition
            return (CGPoint(x: c.x + CGFloat(r * sinA * _cos(azimuth)), y: c.y + CGFloat(r * sinA * _sin(azimuth))), z + CGFloat(r * cosA))
        }
        return (planePoint(), z)
    }

    /// A point of the emitter shape in the layer's plane.
    private func planePoint() -> CGPoint {
        let c = emitterPosition, w = emitterSize.width, h = emitterSize.height
        switch emitterShape {
        case .line:
            return CGPoint(x: c.x + w / 2 * CGFloat(random.signed()), y: c.y)
        case .rectangle, .cuboid:
            if emitterMode == .outline {
                let perimeter = 2 * (w + h)
                guard perimeter > 0 else { return c }
                var d = CGFloat(random.unit()) * perimeter
                if d < w { return CGPoint(x: c.x - w / 2 + d, y: c.y - h / 2) }
                d -= w
                if d < h { return CGPoint(x: c.x + w / 2, y: c.y - h / 2 + d) }
                d -= h
                if d < w { return CGPoint(x: c.x + w / 2 - d, y: c.y + h / 2) }
                return CGPoint(x: c.x - w / 2, y: c.y + h / 2 - (d - w))
            }
            return CGPoint(x: c.x + w / 2 * CGFloat(random.signed()), y: c.y + h / 2 * CGFloat(random.signed()))
        case .circle, .sphere:
            let radius = w / 2
            let angle = CGFloat(random.unit()) * 2 * .pi
            let r = emitterMode == .outline ? radius : radius * CGFloat(random.unit()).squareRoot()
            return CGPoint(x: c.x + r * CGFloat(_cos(Double(angle))), y: c.y + r * CGFloat(_sin(Double(angle))))
        default:
            return c
        }
    }

    /// Paints the living particles over the layer, each cell's contents image centred on the
    /// particle at its scale, turned by its angle, at its alpha; oldest last for that order. In
    /// the additive mode each particle's colours are added to what is under it (plus lighter),
    /// earlier particles and the layers behind alike, so overlapping particles brighten towards
    /// white, as fire and sparks are drawn.
    func paintParticles(into list: inout DisplayList, context: PaintContext) {
        startEmitting()
        var ordered = renderMode == .oldestLast ? Array(particles.reversed()) : particles
        if renderMode == .backToFront {
            // Every particle, whichever cell made it, furthest first by its depth as drawn
            // (through the sublayer transform when the layer preserves depth); ties keep their
            // order.
            var keyed: [(depth: CGFloat, index: Int, particle: Particle)] = []
            for (index, particle) in ordered.enumerated() { keyed.append((shownDepth(of: particle), index, particle)) }
            keyed.sort { first, second in
                if first.depth != second.depth { return first.depth < second.depth }
                return first.index < second.index
            }
            ordered = keyed.map { $0.particle }
        }
        let additive = renderMode == .additive
        for particle in ordered {
            guard particle.color.a > 0, particle.scale > 0 else { continue }
            let cell = particle.cell
            #if !canImport(CoreGraphics) || os(WASI)
            guard let whole = cell.contents as? CGImage, let image = Self.cellImage(whole, cell: cell), let shown = shownPlace(of: particle) else { continue }
            let pixels = cell.contentsScale > 0 ? cell.contentsScale : 1
            let size = CGSize(width: CGFloat(image.width) / pixels * particle.scale * shown.factor,
                              height: CGFloat(image.height) / pixels * particle.scale * shown.factor)
            let center = context.absoluteRect(CGRect(origin: shown.point, size: .zero)).origin
            let alpha = Double(min(1, particle.color.a))
            let transform = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: particle.angle)
            let local = CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
            if additive { list.append(.beginBlend(.plusLighter, bounds: local.applying(transform))) }
            if alpha < 1 { list.append(.beginGroup(opacity: alpha)) }
            list.append(.save)
            list.append(.concat(transform))
            let drawing = image._commands(in: local)
            let tint = Self.tint(particle.color)
            if let tint {
                // Core Animation multiplies the image's colours by the particle's: the image, a
                // multiply fill of the colour over it, shown through the image's own alpha.
                let bounds = local.applying(transform)
                list.append(.beginMask(bounds: bounds))
                for command in drawing { list.append(command) }
                list.append(.beginMasked)
                for command in drawing { list.append(command) }
                list.append(.beginBlend(.multiply, bounds: bounds))
                list.append(.fillRect(local, tint))
                list.append(.endGroup)
                list.append(.endGroup)
            } else {
                for command in drawing { list.append(command) }
            }
            list.append(.restore)
            if alpha < 1 { list.append(.endGroup) }
            if additive { list.append(.endGroup) }
            #else
            _ = cell
            _ = additive
            #endif
        }
    }
}

extension CAEmitterLayer {
    /// Where a particle is drawn in the layer's plane and how much larger than its own size:
    /// where it is for a flat layer; with `preservesDepth`, through the sublayer transform
    /// about the anchor (nil when that puts it behind the eye).
    func shownPlace(of particle: Particle) -> (point: CGPoint, factor: CGFloat)? {
        guard preservesDepth, !CATransform3DIsIdentity(sublayerTransform) else { return (particle.position, 1) }
        let m = sublayerTransform
        let anchor = CGPoint(x: bounds.minX + bounds.width * anchorPoint.x, y: bounds.minY + bounds.height * anchorPoint.y)
        let x = particle.position.x - anchor.x, y = particle.position.y - anchor.y, z = particle.z
        let px = x * m.m11 + y * m.m21 + z * m.m31 + m.m41
        let py = x * m.m12 + y * m.m22 + z * m.m32 + m.m42
        let w = x * m.m14 + y * m.m24 + z * m.m34 + m.m44
        guard w > 1e-6 else { return nil }
        return (CGPoint(x: px / w + anchor.x, y: py / w + anchor.y), 1 / w)
    }

    #if !canImport(CoreGraphics) || os(WASI)
    /// The part of a cell's image its particles draw: its `contentsRect` (a frame of a sprite
    /// sheet), drawn hard when the cell's filters ask for nearest sampling (both of them, as a
    /// particle's size changes as it lives); nil when the part is empty.
    static func cellImage(_ image: CGImage, cell: CAEmitterCell) -> CGImage? {
        var shown = image
        let unit = CGRect(x: 0, y: 0, width: 1, height: 1)
        if cell.contentsRect != unit {
            let w = CGFloat(image.width), h = CGFloat(image.height)
            let part = cell.contentsRect.standardized.intersection(unit)
            guard !part.isNull, part.width > 0, part.height > 0,
                  let cropped = image.cropping(to: CGRect(x: part.minX * w, y: part.minY * h, width: part.width * w, height: part.height * h)) else { return nil }
            shown = cropped
        }
        if cell.magnificationFilter == CALayerContentsFilter.nearest.rawValue, cell.minificationFilter == CALayerContentsFilter.nearest.rawValue, shown.shouldInterpolate {
            shown = CGImage(_content: shown._content, crop: shown._crop, shouldInterpolate: false, intent: shown.renderingIntent)
        }
        return shown
    }
    #endif

    /// How near a particle is drawn, larger nearer: its z on a flat layer, or its depth through
    /// the sublayer transform about the anchor when the layer preserves depth.
    func shownDepth(of particle: Particle) -> CGFloat {
        guard preservesDepth, !CATransform3DIsIdentity(sublayerTransform) else { return particle.z }
        let m = sublayerTransform
        let anchor = CGPoint(x: bounds.minX + bounds.width * anchorPoint.x, y: bounds.minY + bounds.height * anchorPoint.y)
        let x = particle.position.x - anchor.x, y = particle.position.y - anchor.y, z = particle.z
        return x * m.m13 + y * m.m23 + z * m.m33 + m.m43
    }

    /// The colour a particle multiplies its image by, or nil for white (the image as it is).
    static func tint(_ color: (r: Float, g: Float, b: Float, a: Float)) -> RGBA? {
        func clamped(_ value: Float) -> Double { Double(min(1, max(0, value))) }
        let r = clamped(color.r), g = clamped(color.g), b = clamped(color.b)
        guard r < 1 || g < 1 || b < 1 else { return nil }
        return RGBA(red: r, green: g, blue: b, alpha: 1)
    }
}

extension CAEmitterLayer: ClockAnimating {
    /// Particles to make or move on a running clock: the scene keeps the frames coming. A
    /// stopped clock lets the frames go until it runs again (`clockDidChange`).
    var isAnimating: Bool {
        let animating = (isEmitting || !particles.isEmpty) && effectiveSpeed != 0
        if !animating { registered = false }
        return animating
    }

    /// The scene's clock moved on: the particles move on by as much of the layer's time.
    func advance(elapsed: Double) {
        step(elapsed * effectiveSpeed)
        setNeedsDisplay()
    }

    /// The layer's clock jumped by `delta` of its own time: forward, the particles run on by
    /// it at once (past the longest life, only its last stretch can leave anything alive).
    func clockJumped(by delta: Double) {
        guard delta > 0, delta.isFinite else { return }
        let longest = longestLife
        if delta > longest {
            skip(delta - longest)
            step(longest)
        } else {
            step(delta)
        }
        startEmitting()
        setNeedsDisplay()
    }

    /// The longest anything now or later on the layer can live: a particle the current cells
    /// could give birth to, or one already living (its life fixed at birth, so a change to the
    /// cells or the lifetime since can't shorten it), with its own cells' particles after it.
    private var longestLife: Double {
        let living = particles.map { p in max(0, p.lifetime - p.age) + life(of: p.cell.emitterCells, depth: 2) }.max() ?? 0
        return max(life(of: emitterCells, depth: 1), living)
    }

    /// The longest a particle of `cells` can live, its cells' cells' lives included.
    private func life(of cells: [CAEmitterCell]?, depth: Int) -> Double {
        guard depth <= Self.nestingLimit else { return 0 }
        return (cells ?? []).map { cell in
            Double(max(0, (cell.lifetime + abs(cell.lifetimeRange)) * lifetime)) + life(of: cell.emitterCells, depth: depth + 1)
        }.max() ?? 0
    }
}

/// The emitter's random numbers: a xorshift sequence from the layer's seed.
struct EmitterRandom {
    private var state: UInt64
    init(seed: UInt32) { state = UInt64(seed) &* 0x9E37_79B9_7F4A_7C15 | 1 }
    /// A number in 0..<1.
    mutating func unit() -> Float {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return Float(state >> 40) / Float(1 << 24)
    }
    /// A number in -1..<1.
    mutating func signed() -> Float { unit() * 2 - 1 }
}

extension CAEmitterCell: CAMediaTiming {}
