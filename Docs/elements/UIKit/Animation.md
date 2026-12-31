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
same transaction shows its values at once, as Core Animation's does (2026-10-09). The
completion block runs once every animation the transaction added has ended or been removed:
its implicit animations, those its changes' actions run, those added with `add(_:forKey:)`
while it was open, and those of transactions nested in it (2026-12-29).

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
fills forwards. A layer's own negative speed (2026-12-28, modelled, not measured) runs its local
time backwards, and its animations and its sublayers' with it: a running animation plays back
towards its start, and one that finished and stayed on the layer holding its end
(`isRemovedOnCompletion` false, filling forwards) plays back from its end, as does one whose
layer's time moves back into its run by a `timeOffset` or `beginTime` change. Back before its
start an animation shows the model, or its first frame when it fills backwards, and stays on the
layer unfinished; its time stops there rather than running on down, so a layer turned forward
again plays it from its start at once (Core Animation would first wait out the time spent before
the start). Two negative speeds above one another run forwards.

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
matrix. A perspective matrix comes after the parts; a shear, mirror or right-angle turn about y
comes between the turns and the translation, so the model rebuilds as it was and a translation
set on it lands where it says (2026-12-29). A `byValue` is a change read against nothing, so `position.x` by 50 keeps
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
varies uniformly by its range either side; the random numbers come from the layer's `seed`. The layer's `birthRate`,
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
velocity.

Particles move in depth (2026-12-28, modelled on Apple's documentation, not measured). A
cell's direction is `emissionLongitude` in the layer's plane, tilted out of it by
`emissionLatitude`. `emissionRange` is the half angle of a cone around that direction, with
every direction in the cone equally likely, so π sends particles every way. Particles are born
at `emitterZPosition`. A `cuboid` in the `volume` mode spreads them through `emitterDepth`, and
a `sphere` spreads them through its ball (or over its surface in the `outline` and `surface`
modes). `zAcceleration` pulls them along z. Particles move under constant acceleration on all
three axes, so where one is doesn't depend on how the time was split into frames
(2026-12-29).

A layer that doesn't preserve depth draws its particles flat, where they are in its plane, so
only the velocity's part in the plane shows. With `preservesDepth`, each particle is drawn
through the layer's `sublayerTransform` about its anchor. Under perspective a particle coming
towards the viewer draws larger and further from the centre, and one behind the eye isn't
drawn. `renderMode` `backToFront` draws the furthest particles first.

## Layer actions (2026-12-28)

`Layers/CAAction.swift`, modelled on Core Animation's documented behaviour, not measured. When
an animatable property of a standalone layer changes outside a transaction that disables
actions, the layer asks `action(forKey:)` with the property's name (`opacity`, `position`,
`bounds`, `transform`, `backgroundColor` and the rest the implicit animations cover). That asks
the delegate's `action(for:forKey:)`, then the `actions` dictionary, then the class's
`defaultAction(forKey:)` (none by default); nil from one looks at the next, and an `NSNull`
stops the search with no action, so the change shows at once. With none of them it gives the
implicit animation (a `CABasicAnimation` for the key, the transaction's duration; none for
the path-valued `path` and `shadowPath`, as in Core Animation), which runs
under the transaction as before; a subclass can override `action(forKey:)` itself. Any other
action is run with `run(forKey:object:arguments:)`: an animation adds itself to the layer under
the key, animating that key when it names no key path, and starting from what the layer showed
before the change when it gives no `fromValue`. `UIView.action(for:forKey:)` gives `NSNull`
outside an animation block, so a sublayer a view is made the delegate of doesn't animate
implicitly, as in UIKit; a view's own layer animates only in blocks either way.

Other events (2026-12-30) ask the same chain, with no implicit animation behind it, and run
what it gives: `kCAOnOrderIn` when a layer comes into a painted layer tree, by being added to a
superlayer that has been painted or by being shown again after `isHidden`; `kCAOnOrderOut` when
a painted layer leaves it, by `removeFromSuperlayer()` or by being hidden; `contents` when its
image is set; and `sublayers` when its `sublayers` list is set. Moving a layer within its own
superlayer (`insertSublayer` of a layer it already holds) keeps it in the tree and asks neither
order event. A layer hidden at the time asks no order event, and a transaction that disables
actions asks none. An animation with no key path run for one of these animates nothing: name
the key path, such as `opacity` for a fade in. `sublayers` can be set, as in Core Animation:
each new layer is taken from its old superlayer (asking its `onOrderOut` there and its
`onOrderIn` here), the old ones left out lose their superlayer, and `replaceSublayer(_:with:)`
puts a layer in another's place. Open: the `style` dictionary, and whether a replaced layer
asks `kCATransition`.

## CAReplicatorLayer (2026-12-28)

A replicator draws its sublayers `instanceCount` times (none at 0 or below), modelled on Core
Animation's documented behaviour, not measured. Instance 0 is the sublayers as they are; each
instance after it takes the one before through `instanceTransform` about the centre of the
replicator's bounds, before the replicator's own `sublayerTransform`, so a twelfth of a turn and
a count of 12 ring a spinner's spokes round the middle. Each instance's colour multiplies what
it draws (a colour-matrix group, plus an opacity group for its alpha): `instanceColor` for the
first, with `instanceRedOffset`, `instanceGreenOffset`, `instanceBlueOffset` and
`instanceAlphaOffset` added once more for each instance after it and clamped to 0…1; an instance
whose alpha reaches 0 isn't drawn. Each instance shows its sublayers' animations
`instanceDelay` seconds later than the one before, on the replicator's clock, so before an
instance's time reaches an animation's start that instance shows the model (or the first frame,
filling backwards). The copies are drawn only: hit testing and the layer tree hold the sublayers
once, and with `preservesDepth` off the instances are drawn flat in order, last on top. With it on, every copy of every sublayer is drawn farthest first by the depth its position lands at (its own transform and zPosition, the copy's steps and the replicator's sublayer transform), as a transform layer's sublayers are, ties keeping instance and sublayer order.
Instance properties change at once rather than animating.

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

## CAScrollLayer (2026-12-28)

A scroll layer shows part of its sublayers by moving its bounds' origin, with no scroll bars or
touch handling of its own, modelled on Core Animation's documented behaviour, not measured.
`scroll(to:)` with a point moves the origin there along the directions `scrollMode` allows
(both by default; `none` keeps it); with a rect it scrolls the least that brings the rect into
view, lining up its leading and top edges when it comes before the origin or is bigger than the
bounds. Any layer inside asks the nearest scroll layer above it: `scroll(_:)` puts a point of
the layer at the scroll layer's origin and `scrollRectToVisible(_:)` brings a rect of it into
view, both in the layer's own coordinates; `visibleRect` is the part of the layer's bounds that
scroll layer shows (the whole bounds without one). The origin changes as any bounds change does,
so a scroll layer already on screen animates it implicitly unless actions are disabled.

## CATransition (2026-12-28)

`Layers/CATransition.swift`, modelled on Core Animation's documented behaviour, not measured. A
transition added to a layer keeps a picture of the layer as it shows at that moment (in its own
plane, its sublayers and any running transition included); while it runs the layer is drawn
passing from that picture to how the changes leave it, through its own transform and
perspective as usual. `fade` dissolves one into the other, their shares adding up (a plus
lighter blend in a group of their own) so a glyph only one of them has fades on its own;
`moveIn` slides the new content in over the old, which stays; `push` slides the old out as the
new comes in; `reveal` slides the old out from on top of the new. The slides run by the layer's
width or height from the side `subtype` names, from the left without one, and aren't clipped to
the layer (the superlayer's `masksToBounds` clips them). `startProgress` and `endProgress` pick
the part that plays, on the animation's timing function. A transition added without a key is
kept under `kCATransition`, so a second replaces the first. Kinds other than the four (the
private `cube` or `pageCurl` some apps name) play as a fade, and `filter` is kept but changes
nothing.

Unlike Core Animation, the old picture is the layer as it shows when the transition is added,
not as it was at the last commit: add the transition before changing the layer, as Apple's
examples do. A change made earlier in the same turn is already in the old picture, so the two
look the same and nothing seems to move.

`CAMediaTimingFunction.getControlPoint(at:values:)` gives the curve's four control points: 0 is
(0, 0), 1 and 2 are the bezier's own, 3 is (1, 1); the named curves give CSS's points for their
keywords (`easeIn` 0.42, 0 and 1, 1; `default` 0.25, 0.1 and 0.25, 1).

## Paths and shadows (2026-12-28)

A shape layer's `path` animates explicitly under the key `path`. Like Core Animation, it has
no implicit animation: a new path shows at once unless the layer's delegate, `actions` or
`defaultAction(forKey:)` gives an action for `path`, which then runs from the old path. When the two paths have the same elements
(the same moves, lines, curves and closes in the same order), each point moves along a
straight line to its new place, as Core Animation's paths interpolate. When they differ, the
start shows until the animation ends and then the end shows; Core Animation leaves that case
undefined. An animation's values can be the substrate's `Path` (what `UIBezierPath.cgPath`
gives), a `UIBezierPath` or a `CGPath`. Keyframes through paths move from one to the next in
straight lines, even in the cubic modes.

A layer's `shadowRadius`, `shadowOffset` and `shadowColor` animate too, explicitly and
implicitly, like `shadowOpacity`: the painted shadow takes the presented blur, offset and
colour. An offset value can be a `CGSize` or a `CGPoint`.

## Gradients (2026-12-28)

A gradient layer's `colors`, `locations`, `startPoint` and `endPoint` animate, explicitly
under those keys and implicitly on a committed standalone gradient layer. Lists of the same
length move element by element, so a shimmer that animates the locations from `[0, 0.1, 0.2]`
to `[0.8, 0.9, 1]` sweeps its band across the layer. Lists of different lengths show the start
until the animation ends. A layer with no `locations` animates from or to its evenly spread
stops. Colours can be `CGColor`s or `UIColor`s, and locations any kind of number.

## More layer keys (2026-12-28)

These keys animate too, explicitly and implicitly on a committed standalone layer (all but
`shadowPath`, which, like every path-valued property, animates only when asked):

- A shape layer's `lineDashPhase` (marching ants), `lineDashPattern` (lists of the same length
  move element by element) and `miterLimit`.
- A layer's `zPosition`, `anchorPoint` with `anchorPoint.x` and `anchorPoint.y`, `contentsRect`
  (a sprite sheet steps through its frames with a discrete keyframe animation) and `shadowPath`
  (paths with the same elements move point by point).
- `bounds.origin`, `bounds.origin.x`, `bounds.origin.y`, `bounds.size`, `shadowOffset.width`
  and `shadowOffset.height`, each keeping the rest of the model's value.

Values can be boxed, as Foundation-style code passes them: `NSNumber` for numbers and
`NSValue(cgPoint:)`, `NSValue(cgSize:)` and `NSValue(cgRect:)` for geometry. A box of the wrong
kind gives no value. Sublayers are painted back to front by their presented `zPosition`, so
an animated depth changes which of two overlapping siblings is on top part way through, and equal
depths keep the sublayers' order (issue 1423). Divergence: the sublayer transform still turns
about the model's anchor point.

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
