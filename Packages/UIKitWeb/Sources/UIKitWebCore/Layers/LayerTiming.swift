// A layer's clock (CAMediaTiming on CALayer): local time is the superlayer's local time minus
// `beginTime`, times `speed`, plus `timeOffset`, with CACurrentMediaTime() at the root. The
// animations on a layer run at the product of the speeds from the root down to it, so a speed
// of 0 pauses them (and `UIWindow.layer.speed` speeds a whole window up or down). Changing the
// clock jumps the layer's local time by the difference, and its animations (and its
// sublayers', scaled by their speeds) jump with it; the usual pause and resume leave the local
// time continuous, so the animations hold and carry on where they stood:
//
//     let paused = layer.convertTime(CACurrentMediaTime(), from: nil)
//     layer.speed = 0; layer.timeOffset = paused
//     ...
//     layer.speed = 1; layer.timeOffset = 0; layer.beginTime = 0
//     layer.beginTime = layer.convertTime(CACurrentMediaTime(), from: nil) - paused
//
// A negative speed runs the local time backwards, and the animations with it: a running one
// plays back towards its start, and one that finished and holds its last frame
// (isRemovedOnCompletion false, fillMode forwards) plays back from its end. Back before its
// start an animation shows the model again, or its first frame when it fills backwards, and
// stays on the layer for its time to come forward again. Turned round without a jump:
//
//     let now = layer.convertTime(CACurrentMediaTime(), from: nil)
//     let parent = layer.superlayer?.convertTime(CACurrentMediaTime(), from: nil) ?? CACurrentMediaTime()
//     layer.speed = -1; layer.timeOffset = now; layer.beginTime = parent

extension CALayer {
    /// The layer's local time at `time` on the root clock (CACurrentMediaTime()'s).
    func localTime(atMediaTime time: Double) -> Double {
        let parent = superlayer?.localTime(atMediaTime: time) ?? time
        return (parent - beginTime) * Double(speed) + timeOffset
    }

    /// The root clock's time at the layer's local `time` (a paused layer maps to its begin).
    func mediaTime(atLocalTime time: Double) -> Double {
        let parent = speed != 0 ? (time - timeOffset) / Double(speed) + beginTime : beginTime
        return superlayer?.mediaTime(atLocalTime: parent) ?? parent
    }

    /// A time in `layer`'s local time (the root clock's, for nil) as this layer's local time.
    public func convertTime(_ time: Double, from layer: CALayer?) -> Double {
        localTime(atMediaTime: layer?.mediaTime(atLocalTime: time) ?? time)
    }

    /// A time in this layer's local time as `layer`'s (the root clock's, for nil).
    public func convertTime(_ time: Double, to layer: CALayer?) -> Double {
        let media = mediaTime(atLocalTime: time)
        return layer?.localTime(atMediaTime: media) ?? media
    }

    /// How fast the layer's animations run against the root clock: the speeds from the root down.
    var effectiveSpeed: Double { Double(speed) * (superlayer?.effectiveSpeed ?? 1) }

    /// The clock changed from the old speed, offset and begin: the local time jumps by the
    /// difference at this moment, and so do the animations here and below.
    func clockDidChange(speed oldSpeed: Float, timeOffset oldOffset: Double, beginTime oldBegin: Double) {
        let now = layerMediaTime()
        let superlayer = self.superlayer
        func oldLocal(_ media: Double) -> Double { ((superlayer?.localTime(atMediaTime: media) ?? media) - oldBegin) * Double(oldSpeed) + oldOffset }
        let old = oldLocal(now)
        let new = ((superlayer?.localTime(atMediaTime: now) ?? now) - beginTime) * Double(speed) + timeOffset
        // Finished groups holding their last frame first catch up on the time that went by on
        // the old clock, then jump with the rest, and run again if that puts them back in the
        // run (a negative speed plays a held animation back).
        var held: [UIViewAnimationGroup] = []
        catchUpHeldAnimations(scale: 1, now: now, oldLocal: oldLocal, held: &held)
        for group in held { group.heldSince = now }
        shiftAnimations(by: new - old)
        for group in held where !group.isFinished {
            group.heldSince = nil
            UIKitScene.shared.add(group)
        }
        // Emitters run on by a jump of the offset or the begin time; a new speed carries their
        // particles on from where they are.
        if oldSpeed == speed { jumpEmitters(by: new - old) }
        resumeEmitters()
        UIKitScene.shared.setNeedsFrame()
        setNeedsDisplay()
    }

    private func jumpEmitters(by delta: Double) {
        guard delta != 0 else { return }
        (self as? CAEmitterLayer)?.clockJumped(by: delta)
        for sublayer in sublayers ?? [] { sublayer.jumpEmitters(by: delta * Double(sublayer.speed)) }
    }

    /// Emitters here and below whose clock may run again join the scene's frames.
    private func resumeEmitters() {
        (self as? CAEmitterLayer)?.startEmitting()
        for sublayer in sublayers ?? [] { sublayer.resumeEmitters() }
    }

    /// Moves each held group on this layer and below by the time its layer ran on the old clock
    /// since the group finished (this layer's, scaled by the speeds down to the sublayer).
    private func catchUpHeldAnimations(scale: Double, now: Double, oldLocal: (Double) -> Double, held: inout [UIViewAnimationGroup]) {
        var seen = Set<ObjectIdentifier>()
        for group in animatingGroups where seen.insert(ObjectIdentifier(group)).inserted {
            guard let since = group.heldSince else { continue }
            group.shift(by: (oldLocal(now) - oldLocal(since)) * scale, for: self)
            if !held.contains(where: { $0 === group }) { held.append(group) }
        }
        for sublayer in sublayers ?? [] { sublayer.catchUpHeldAnimations(scale: scale * Double(sublayer.speed), now: now, oldLocal: oldLocal, held: &held) }
    }

    private func shiftAnimations(by delta: Double) {
        guard delta != 0 else { return }
        // A group lists its layer once per property it animates: each layer's clock moves once.
        var shifted = Set<ObjectIdentifier>()
        for group in animatingGroups where shifted.insert(ObjectIdentifier(group)).inserted { group.shift(by: delta, for: self) }
        for sublayer in sublayers ?? [] { sublayer.shiftAnimations(by: delta * Double(sublayer.speed)) }
    }
}

extension CALayer: CAMediaTiming {}
