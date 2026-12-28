# UIView.animate

`Packages/UIKitWeb/Sources/UIKitWebCore/Layers/LayerAnimation.swift` (decision 0014, Phase 3);
`AnimationTests` holds the mechanics. Animations in flight cannot be captured as goldens
(Docs/ELEMENT_WORKFLOW.md), so the curves are UIKit's documented ones, not measured.

## API

`UIView.animate(withDuration:animations:)`, `animate(withDuration:delay:options:animations:completion:)`,
`animate(withDuration:delay:usingSpringWithDamping:initialSpringVelocity:options:animations:completion:)`,
`transition(with:duration:options:animations:completion:)` and
`transition(from:to:duration:options:completion:)` (a cross dissolve fades a picture of the
view's old look out over the new one; the flips and curls apply the changes at once and turn
pictures of the old and new looks: a flip turns them about the vertical axis (from the left or
right) or the horizontal one (from the top or bottom) in depth under a perspective of -1/1000,
the named edge swinging out towards the viewer, so a flip from the left and one from the right
turn opposite ways (2026-12-27, modelled, not measured); a curl rolls the old page up to its top
edge or the new one down; the completion runs after the duration), `performWithoutAnimation`, `setAnimationsEnabled`,
`areAnimationsEnabled`. The `curveEaseInOut` (default), `curveEaseIn`, `curveEaseOut` and
`curveLinear` options; `repeat` (the group cycles until its layers' animations are removed),
`autoreverse` and `beginFromCurrentState` (a new block on a running property starts from the
presented value) since 2026-10-09.

## How it works

The animation block runs with a recording group current: every animatable layer property set
inside it (`position`, `bounds`, `opacity`, `backgroundColor`, `transform`, `cornerRadius`,
`borderWidth`, `borderColor`, `shadowOpacity`; a view's `frame`, `center`, `alpha`,
`transform`, `backgroundColor` go through them) records its old and new value. The model takes
the new value at once, as in UIKit; painting reads the presented value, the interpolation at
the group's eased progress, while the group runs. The scene advances every group in
`advanceFrame(elapsed:)` (the hosts' frame clock; a hosted tree's through its node), reports
`isAnimating` while any runs, and calls the completion with `true` when one ends. A block that
animates nothing still waits the duration out before its completion. Nested blocks record into
the innermost. Curves: CSS's cubic-bezier for ease in-out (0.42, 0, 0.58, 1), ease in
(0.42, 0, 1, 1), ease out (0, 0, 0.58, 1); the spring is a damped oscillator settling at the
end of the duration (ζ = damping, ω = 6.9 / ζ, the initial velocity as UIKit scales it).

Without `beginFromCurrentState` a new block on a running property starts from the model's
value, as UIKit's does. Open: `layoutIfNeeded` inside a block animating Auto Layout changes
(it does: the constraint pass sets frames inside the block), hit testing during a block
animation (the model's frame), the transition options' flips and curls. A property animator's
views are hit-tested where they show and within the size they show (a view growing from 40 to
240 wide takes a touch 180 in only once it has grown past it); with `isManualHitTestingEnabled`
the model's frame counts.

## Core Animation (2026-09-11)

`Layers/CAAnimation.swift`. `CABasicAnimation(keyPath:)` (`fromValue`, `toValue`, `byValue`,
`isAdditive`), `CAKeyframeAnimation` (`values`, `keyTimes`, `calculationMode`),
`CAAnimationGroup` (`animations`), `duration`, `beginTime` (a delay), `timingFunction` (`CAMediaTimingFunction` named or by
control points), `repeatCount`, `repeatDuration`, `autoreverses`, `fillMode`,
`isRemovedOnCompletion`, `delegate` (`animationDidStart`, `animationDidStop(_:finished:)`);
`CALayer.add(_:forKey:)`, `removeAnimation(forKey:)`, `removeAllAnimations`,
`animation(forKey:)`, `animationKeys()`. Key paths: `opacity`, `position` (`.x`, `.y`),
`bounds` (`.size.width`, `.size.height`), `transform` (`.scale`, `.rotation`), `cornerRadius`,
`borderWidth`, `backgroundColor`, `borderColor`, `shadowOpacity`. An explicit animation drives
the layer's presented value from the scene's frame clock and leaves the model alone; on
completion it is removed (the presented value snaps back to the model, as Core Animation's
does) unless `fillMode` is `forwards` and `isRemovedOnCompletion` is false, when it stays until
removed. `CATransaction` (`begin`, `commit`, `setAnimationDuration`, `setDisableActions`,
`setAnimationTimingFunction`, `setCompletionBlock`, `flush`): a standalone layer's property
changes animate implicitly over the transaction's duration (0.25 s by default); a view's
backing layer animates only inside `UIView.animate`, as in UIKit. Changes made outside any
transaction join an implicit one the scene commits at its next frame. A standalone layer
animates implicitly only once it has been painted (committed): one added and configured in the
same transaction shows its values at once, as Core Animation's does (2026-10-09).

Each animation becomes entries in a scene group, every entry with its own window of the
group's cycle, curve and optional keyframes (2026-10-09). A keyframe animation passes through
every value: `keyTimes` place them (evenly spaced without), `linear` interpolates between
neighbours, `discrete` holds each until the next, and `paced` spreads the time by the distance
between values. A `path` moves `position` along it: each line or curve takes an equal share of
the time (or of `keyTimes`, one per segment end), or its share of the length when paced, and a
curve is followed through 16 points along its parameter; `rotationMode` (`rotateAuto`,
`rotateAutoReverse`) turns the layer to the path's direction, at once at a corner
(2026-12-23). An additive animation's values are deltas
added to the layer's model at paint time, so the model may move underneath. A
`CAAnimationGroup` plays its children windowed by their `beginTime` and `duration` within the
group's duration, each with its own timing function. Open: `cubic` interpolation (it is
linear), per-span `timingFunctions` (stored), `removedOnCompletion` semantics for a group's children, timing functions beyond the
four names and control points.

Clocks (2026-12-26, `Layers/LayerTiming.swift`, `CALayerTimingTests`): an animation's
`timeOffset` starts its run that far in and wraps round to the start for the rest of its
length, and a `speed` of 0 holds it at its `timeOffset` for as long as it stays on the layer.
A layer keeps its own `speed`, `timeOffset` and `beginTime`: its local time is the superlayer's
minus `beginTime`, times `speed`, plus `timeOffset`, and `convertTime(_:from:)` and
`convertTime(_:to:)` move times between layers (nil is CACurrentMediaTime()'s clock). The
animations on a layer run at the product of the speeds above it, a new animation's
`beginTime` is in its layer's time, and a change to a layer's clock jumps its animations (and
its sublayers') by the change in its local time, so the usual pause (speed 0, `timeOffset` the
current local time) and resume (`beginTime` the time since the pause) hold an animation and
carry it on. Each view changed in one `UIView.animate` block runs on its own layer's clock, so
siblings at different speeds move at their own pace and the block completes when the slowest
lands. An emitter's particles run on its clock too: at the product of the speeds, frozen
while one above it is 0, carried on from where they are by a new speed, and run on at once by a
`timeOffset` or `beginTime` change that moves the layer's time forward (only the last longest
lifetime of a long jump is simulated, counting particles already alive, whose lives were fixed
at birth, since nothing older would still be alive). An animation's own negative speed
(2026-12-28, modelled, not measured) runs its time backwards from its `timeOffset` at that rate:
a speed of -1 with a `timeOffset` of the duration plays it in reverse, and it ends when its time
reaches the start (at once with no `timeOffset`), holding the start values only when it stays on
the layer and fills backwards; while its time stands past the end it shows the end only when it
fills forwards. Open: a layer's own negative speed.

## Perspective (2026-12-27)

A layer is drawn through its whole 3D transform with depth dropped. The layer's `transform`
applies about its position, then its superlayer's `sublayerTransform` about the superlayer's
anchor, multiplied as 4 × 4 matrices, so the depth a turn about the x or y axis gives a layer
meets a perspective term (`m34`) on either. A point (x, y, 0, 1) of the layer goes to
(X, Y, Z, W) and is drawn at (X / W, Y / W). With no perspective that is one affine transform: a
card turned 60° about its vertical axis draws half as wide. With perspective the layer, its
content and its sublayers are painted into a projection group, the same one SwiftUI's
`rotation3DEffect` uses: the near side draws larger and the far side smaller.

A layer seen from behind (its projection turns the picture over) is left out when
`isDoubleSided` is false. A layer wholly behind the eye draws nothing; one partly behind it is
cut at the eye. `CATransform3DMakeRotation`, `CATransform3DMakeTranslation` and
`CATransform3DMakeScale` build whole 3D transforms (they kept only the flat part before).
`zPosition` places a layer along z after its own transform, as Core Animation's frame transform
does: under a superlayer's perspective of `m34 = -1/500`, a layer at z = 250 draws twice its
size and one at z = -500 half (issue 1318); without perspective it changes nothing drawn.

Points, rects and touches go through the same projection (Layers/LayerProjection.swift):
`convert(_:to:)` and `convert(_:from:)` between views or layers, and `hitTest`, so a touch lands
on what is drawn under it. On a 200 pt card turned 60° about y under `m34 = -1/500`, the near
edge stands 60.5 from the centre and the far edge 42.6, where the flat turn puts both at 50; a
rect comes back as the box around its projected corners. A layer that draws nothing (wholly
behind the eye, or showing its back with `isDoubleSided` off) takes no touch, which goes on to
the view beneath. With no depth anywhere the conversions are the affine ones.

`CATransformLayer` (2026-12-27) keeps its sublayers in 3D: it draws nothing of its own (its
background, border and contents are ignored, as Core Animation ignores them, and it takes no hit
outside its sublayers), passes its whole transform and sublayer transform on to each sublayer so
each meets the perspective above on its own, and draws them farthest first by the depth their
position lands at (two faces 50 in front of and behind its middle swap order when it turns half
round). A plain `CALayer` still flattens its sublayers into its own plane, sorted by
`zPosition` only, as Core Animation's does. Since 2026-12-28 its opacity goes to each sublayer on
its own (times the sublayer's), not to one group over them all, so overlapping faces at half
opacity each show through; and points convert and touches land through it in depth, its step
and its sublayers' multiplied before they are flattened, so a face standing 250 in front under
`m34 = -1/500` converts and takes touches across the twice-size picture it draws, the nearest
face first where two overlap.

Open: a transform layer sorts its own sublayers, not the faces of transform layers nested in
it (each nested one sorts its own), and sorts by each sublayer's position, not per pixel, so
faces that cross are not cut; a whole transform animates entry by entry rather than by
Core Animation's decomposition (a turn given as two whole matrices narrows a little mid-way;
the component key paths below don't); a view mid-animation is hit tested by the affine part of
its transform. These are modelled on Core Animation's arithmetic, not measured against pictures.

3D transforms animate in 3D (2026-12-27): a running animation's transform keeps its depth and
perspective terms, from `CABasicAnimation(keyPath: "transform")`, keyframes, or a 3D transform
set in an animation block. The component key paths `transform.rotation.z` (and
`transform.rotation`), `.rotation.x`, `.rotation.y`, `.scale`, `.scale.x`, `.scale.y`,
`.scale.z`, `.translation.x`, `.translation.y`, `.translation.z` and `.translation` (a size)
animate their part as a number (scale, then the turns about x, y and z, then the translation).
The model's transform is split into those parts first, as Core Animation splits it (2026-12-28),
so the part named replaces the model's own: a layer already moved 100 along z and animated from
100 to 200 stands at 150 half way, not 250, and a turn with no `fromValue` goes on from the
model's turn. A model with perspective, shear or a mirror image keeps what can't be split as a
matrix after the parts. A `byValue` is a change read against nothing, so `position.x` by 50 keeps
the model's y. A spinner's `transform.rotation.z` from 0 to 2π
stands at a quarter turn a quarter of the way in, and a flip about y from 0 to π is turned 45°
(in depth, drawn through a projection under perspective) a quarter of the way.

## Value functions (2026-12-28)

A `transform` animation can take numbers instead of transforms when its `valueFunction` is set
(`CAValueFunction(name: .rotateZ)`). The numbers interpolate, and the function turns each
result into the transform the layer is drawn with, so `rotateZ` from 0 to 2π spins all the way
round. All eleven of Core Animation's functions are there: `rotateX`, `rotateY` and `rotateZ`
take an angle in radians; `scaleX`, `scaleY`, `scaleZ`, `translateX`, `translateY` and
`translateZ` take one number; `scale` takes three numbers (or one for all three axes), and
`translate` takes up to three, with missing ones read as 0.

The function works for `CABasicAnimation` (`fromValue`, `toValue` and `byValue`, which adds its
turn, translation or scale to the start) and for `CAKeyframeAnimation`'s `values`. The
function's transform replaces the layer's own transform while the animation runs, as on iOS.
When `fromValue` or `toValue` is missing, the layer's own transform is split into its turns,
scales and translation, so the given end interpolates against those parts.

## CAGradientLayer and CATextLayer (2026-10-09)

`Layers/CALayer.swift`; measured on the simulator in `uikit/layer/content` (Tier A exact, Tier C
2.7 %). `CAGradientLayer`: `colors`, `locations` (evenly spaced without), `startPoint` (0.5, 0)
and `endPoint` (0.5, 1) in unit coordinates, `type` (`axial`, `radial`, `conic`). The radial
gradient is an ellipse centred on the start point whose radii are the end point's x and y
offsets (drawn as a circle under a vertical scale); the conic one starts toward the end point
and sweeps clockwise. `CATextLayer`: `string` (a `String` or an attributed string's text),
`font` (a `UIFont` or a font name), `fontSize` (36), `foregroundColor` (black), `isWrapped`,
`alignmentMode`, `truncationMode`. The text draws from the layer's top edge in Helvetica, the
default Core Animation font, lines `lineHeight` apart; `Fixtures/UIKit/TextMetrics` records
the strings. Open: attributed runs beyond their plain text, `allowsFontSubpixelQuantization`.

## CAEmitterLayer and CAEmitterCell (2026-11-24)

`Layers/CAEmitterLayer.swift`. While an emitter layer has cells to emit or particles alive it
joins the scene's clock, as an animating activity indicator does. Each frame every enabled
cell gives birth at `birthRate` (times the layer's) a second, the births spread over the
frame; a particle starts at a point of the emitter shape (`point`: `emitterPosition`; `line`:
along `emitterSize.width`; `rectangle`: inside, or on the edge for the `outline` mode;
`circle`: inside the circle of diameter `emitterSize.width`, or on it), leaves at `velocity`
in the direction `emissionLongitude` (radians from the x axis, y down as in UIKit), moves
under `xAcceleration` and `yAcceleration`, and scales, fades, recolours and spins at
`scaleSpeed`, `alphaSpeed`, the colour speeds and `spin` until `lifetime` is up. Each value
varies uniformly by its range either side (`emissionRange` either side of the longitude, so
π emits all round); the random numbers come from the layer's `seed`. The layer's `birthRate`,
`lifetime`, `velocity`, `scale` and `spin` multiply the cells'. A particle draws the cell's
`contents` CGImage, its size the image's pixels over `contentsScale` times the particle's
scale, centred on the particle, turned by its angle, at its alpha; `renderMode` `oldestLast`
draws the newest underneath. At most 4,000 particles live at once. The contents are tinted by
the particle's colour. Cells are timed as CAMediaTiming times them: a cell emits from its
`beginTime` for its `duration` (times `repeatCount`, or for `repeatDuration`, doubled by
`autoreverses`; 0 is for ever), `timeOffset` starting it part way and `speed` scaling its
clock. A top-level cell's clock is the layer's, from when it starts emitting; a cell's own
`emitterCells` run on each particle's age, so each particle emits them from where it is (a
rocket bursting into sparks), nested up to eight deep, even a particle born and dead within
one frame emitting what it would have in its short life; particles do not take on their parent's
velocity. A cell's `emissionLatitude` (2026-12-28, modelled, not measured) tilts its direction
out of the layer's plane; the layer draws its particles flat, as one that doesn't preserve depth
does, so only the velocity's part in the plane shows: the speed times the latitude's cosine, and
none at a right angle. Open: depth itself (`preservesDepth`, `emitterZPosition`,
`zAcceleration` and a range that spreads in a cone rather than a fan).

## CADisplayLink (2026-10-09)

`Layers/CADisplayLink.swift`. `CADisplayLink(target:handler:)` and `CADisplayLink(handler:)`
(the handler gets the link and runs while the target lives), iOS's
`CADisplayLink(target:selector:)` where there is an Objective-C runtime, `add(to:forMode:)`
(taking a `RunLoop` and a `RunLoop.Mode`, as iOS's does), `remove(from:forMode:)`, `invalidate`, `isPaused`, `timestamp`,
`targetTimestamp`, `duration`, `preferredFramesPerSecond`, `preferredFrameRateRange`
(`CAFrameRateRange`, also as `CAFrameRateRange(minimum:maximum:__preferred:)`). An added link keeps the scene animating; the scene ticks it from its
frame clock in `advanceFrame(elapsed:)` (and a hosted tree's `advanceTimers`) before the
animation groups and painting, with the frame's elapsed time as `duration`. The host's requestAnimationFrame cadence is the rate; the
preferred rates are stored. Open: run loop modes, rate throttling.

## UIViewPropertyAnimator (2026-09-11)

`Layers/PropertyAnimator.swift`. `init(duration:curve:animations:)`, `init(duration:controlPoint1:controlPoint2:)`,
`init(duration:dampingRatio:)`, `init(duration:timingParameters:)` (`UICubicTimingParameters`,
`UISpringTimingParameters`), `runningPropertyAnimator(withDuration:delay:options:animations:completion:)`,
`addAnimations`, `addCompletion`, `startAnimation` / `startAnimation(afterDelay:)`,
`pauseAnimation`, `fractionComplete` (scrubbing), `isReversed`, `stopAnimation(_:)`,
`finishAnimation(at:)`, `state`, `isRunning`, `pausesOnCompletion`. The blocks run inside an
animation group as `UIView.animate`'s do (the models take the end values; painting interpolates);
pausing takes the group off the clock and keeps the presented values, reversing swaps the
group's ends and mirrors its clock, stopping writes the presented values into the models
(`withoutFinishing` leaves the animator stopped for `finishAnimation(at:)`, which puts the views
at the start, the end or where they are), and completions get the position the run ended at.
`addAnimations(_:delayFactor:)` records a block that starts at the factor of the remaining
duration (recorded now with its own window when the animator runs, else when it starts);
`scrubsLinearly` shows the values without the curve while paused or scrubbed, the curve
returning when the animator runs; `continueAnimation(withTimingParameters:durationFactor:)`
restarts the group from the presented values over the factor of the duration with the new
curve (a spring's initial velocity carries) (2026-10-09). Open: `isManualHitTestingEnabled`,
`isInterruptible`, `isUserInteractionEnabled` during a run.
