# Animation, withAnimation, transitions

Apple docs: [Animation](https://developer.apple.com/documentation/swiftui/animation),
[withAnimation(_:_:)](https://developer.apple.com/documentation/swiftui/withanimation(_:_:)),
[animation(_:value:)](https://developer.apple.com/documentation/swiftui/view/animation(_:value:)),
[transaction(_:)](https://developer.apple.com/documentation/swiftui/view/transaction(_:)-1r5uc),
[AnyTransition](https://developer.apple.com/documentation/swiftui/anytransition),
[transition(_:)](https://developer.apple.com/documentation/swiftui/view/transition(_:)-1hq0g).

## API surface

| API | Notes |
|---|---|
| `Animation`: `.default`, `linear`, `easeIn`, `easeOut`, `easeInOut` (with and without `duration:`), `timingCurve` | implemented (cubic Bézier solved by bisection) |
| `spring(response:dampingFraction:blendDuration:)`, `interactiveSpring`, `interpolatingSpring(mass:stiffness:damping:initialVelocity:)`, `spring(duration:bounce:)`, `smooth`, `snappy`, `bouncy` | implemented as damped springs; `initialVelocity` starts the step response moving (2026-10-04); `blendDuration` is accepted (a retargeted animation already starts from the value presented at that moment, which is the blend's effect); a spring's duration is its settling time |
| `delay`, `speed`, `repeatCount(_:autoreverses:)`, `repeatForever(autoreverses:)` | implemented |
| `withAnimation(_:_:)`, `Transaction.animation`, `withTransaction` | implemented |
| `withAnimation(_:completionCriteria:_:completion:)`, `Transaction.addAnimationCompletion(criteria:_:)`, `AnimationCompletionCriteria` | implemented (2026-10-04): the runtime of the first node invalidated under the transaction claims the completion and runs it when its animation's duration has passed (`logicallyComplete`) or it has ended entirely (`removed`: never for `repeatForever`); without an animation it runs at the next layout, and when nothing was invalidated on the next turn |
| `accessibilityReduceMotion` (`accessibilityReduceTransparency`, `accessibilityDifferentiateWithoutColor`, `accessibilityInvertColors`) | the first follows the host's `prefers-reduced-motion` (`Runtime.hostReducesMotion`); the others are always false (2026-10-04) |
| Ghosts in `List`, `Picker` and grouped `Form` | implemented: containers that paint their own children paint their exiting ghosts too |
| `contentTransition` on symbol images (`.symbolEffect`, `.opacity`, `.interpolate`) | implemented: a symbol replaced under an animation crossfades from the old glyph |
| `animation(_:value:)`, `animation(_:)` (deprecated), `transaction(_:)` | implemented as scopes that take precedence over the transaction for their subtree (`.animation(nil, value:)` switches animation off there) |
| What animates | every layout node's frame (position and size), `opacity(_:)`, `Color` fills, transitions; not yet: `foregroundColor`, shape fills and strokes, `rotationEffect`/`scaleEffect` (no transforms), text content, `Animatable` custom data, `animatableData` of shapes, `matchedGeometryEffect`, `phaseAnimator`, `keyframeAnimator` |
| `AnyTransition`: `.identity`, `.opacity`, `.move(edge:)`, `.slide`, `.offset`, `.combined(with:)`, `.asymmetric(insertion:removal:)`, `.animation(_:)` | implemented; `transition(_:)` on the removed or inserted view (or a modifier chain inside it); the default transition is a fade |
| `Transaction.disablesAnimations`, `isContinuous` | honoured (`disablesAnimations` drops the transaction's animation) |

## Behaviour

`ViewNode.invalidate` records `Transaction._current.animation` on the runtime; `Runtime.layout`
makes it the update animation for the flush (transitions, opacity and colour changes look it up
through `effectiveUpdateAnimation`, scopes first) and the layout animation for the placement
pass. `place` compares the new frame with the old target: a change under an animation starts a
`Tween` from the currently presented frame (so retargeting mid-flight is smooth), a change
without one clears any tween. Painting uses `presentedFrame` everywhere (the tween's frame plus a
transition's offset) and `absoluteBounds` the presented size; `OpacityNode` and `ColorNode` tween
their values. Structural nodes (`_ConditionalContent`, `Optional`, `ForEach`) call `noteInserted`
and `retire`: a new subtree's layout nodes start their transition from the removed look, a
removed subtree stays in the parent's `exitingChildren` and its layout nodes are painted as
ghosts (at their last frames, offset and faded by the transition) by the nearest layout ancestor's
base `paint`, then unmounted when the transition ends. A view whose
transition changes nothing at its removed end is no ghost: it leaves at once, `onDisappear` with
it, and its neighbours still move over (measured on macOS 27.0.1 and iOS 27.2, 2026-12-30, in a
1 s animation: `.identity`, also as the removal of an asymmetric one or with an animation of its
own, an offset of zero, a scale of 1, `.symbolEffect` on a view without symbols; combined with
`.opacity` it fades as usual). An app's own transition or modifier pair is applied
(`CustomTransitionNode`, 2027-01-01): inserted under an animation the view lays out once at the
active look (`.willAppear`) with animation off, then on the next frame moves to identity under the
transition's animation; removed, it moves to the active look (`.didDisappear`) as its ghost
lingers, and leaves when the animation ends. Apple's lets one that changes nothing leave at once;
ours keeps it to the end of the animation. `Runtime.advanceAnimations(elapsed:)`
moves the clock, drops finished tweens and requests a repaint while anything runs (and once
more when the last ends). The canvas host calls it every frame alongside the scroll animations
and keeps scheduling frames while `isAnimating`; `__swiftuiwebDebug.animating()` lets Tier B
wait for the settled state after a step.

A view with a body that conforms to `Animatable`, and an `AnimatableModifier` (or any modifier
with a body that conforms to `Animatable`), gets a node of its own,
`AnimatableBodyNode` or `AnimatableModifierBodyNode` (Runtime/AnimatableBodies.swift), chosen by
`_makeNode` defaults constrained to `Animatable`, so the composite and modifier nodes every other
type uses carry nothing for it. When its animatable data changes under an animation, the node
subscribes to frames and evaluates the body each frame with the data interpolated from the value
on screen to the new one; a change without an animation jumps, and the subscription ends with
the tween. A custom `Shape` is such a view, so its data (a trimmed arc's progress, a corner
radius) interpolates the same way. Geometry effects keep their own node, and a representable
that conforms to `Animatable` is hosted as before.

## Measured (macOS 26.2, `animation/frame`, `animation/transition`, `animation/implicit`, 2026-09-03)

| Property | Value | Probe |
|---|---|---|
| Frames during an animation | `GeometryReader` reports the target frames at once (the box is 200 × 60 right after `withAnimation`), so Tier A compares end states | `box`, `below` |
| Harness and `withAnimation` | the golden window disables transactions' animations (`.transaction { $0.animation = nil }`): pixels are end states | steps `expand`, `collapse`, `hide`, `show` |
| `animation(_:value:)` and the harness | the modifier's animation overrides the outer transaction: with a real duration Apple's pixels were mid-flight (the green box 20 pt short after 1 capture), so the fixture uses a zero-length animation; ours settles at the target | `moved`, pixels |
| Removal | the removed view leaves the layout at once (the stack is 40 tall while the ghost slides out) | `stack` after `hide` |
| Browser motion | the red box's painted width grows 100 → 111 → 128 → … → 200 over 0.3 s and `animating()` turns false | `Playwright/animation-probe.mjs` |

## Verification (2026-09-03)

Tier A: 3 fixtures exact with all 6 steps. Tier B 9/9 renders in Chromium (≤ 0.29 %) and WebKit
(≤ 0.94 %), Firefox 6/9 with every failure the 0.5 pt narrower "Above" (the known hinting class);
each step is compared after the animation settles. `AnimationTests` cover curves, springs
(overshoot for `.bouncy`, settling), delay/speed/repeat, frame tweens and snapping, scoped
implicit animation, opacity and colour tweens, insertion and removal transitions with ghosts.
wasm js tests pass.

## Not yet covered

Animating a text's colour, a change between gradients or other non-colour styles, a foreground
style inherited from the environment, `blendDuration` as a real blend, animating `ScrollView` offsets through `withAnimation`,
`contentTransition(.interpolate)` as a true interpolation (a crossfade here).

## Shape views (2026-12-25)

A shape view (`fill`, `stroke`, `strokeBorder`, or a shape drawn bare) whose values change under
an animation tweens them from what is shown, as SwiftUI's shape views do: the shape's
`animatableData` (a trim's fractions, a rounded rectangle's corner size, an offset, scale or
rotation, an app's own shape's data), a stroke's line width, miter limit and dash phase, and a
change from one plain `Color` to another (component by component in sRGB, as a `Color` view's).
`ShapeNode` keeps the view shown when the change arrived and paints
`_shapeInterpolated(from:amount:in:)` while `presentation.effect` runs; a change mid-flight
starts from what is shown, one without an animation jumps.
`AnimationTests.shapeViewsTweenTheirShapeStrokeAndColour` holds a ring's trim and line width
and a rounded rectangle's colour halfway and at the end. No golden: an animation's middle
frame cannot be captured from the harness.

A gradient fill or stroke tweens to another gradient of its kind (linear, radial, elliptical,
angular) with as many stops: each stop's colour and location, and the gradient's points, radii
and angles. Gradients with different stop counts, a gradient and a colour, and other styles
jump (`AnimationTests.shapeViewsTweenBetweenGradients`). This is modelled on SwiftUI's
behaviour, not measured.

## Curve and spring values against SwiftUI's own (2026-12-29)

`UnitCurve` and `Spring` were asked of SwiftUI itself (macOS 27.0.1): ten curves at seven
points (value and velocity), eleven springs (parameters, `value` and `velocity` over time with
and without an initial velocity, settling durations).

- The circular curves are arcs of a circle, not Béziers: easing in is `1 − sqrt(1 − t²)`.
  Ours approximated them with Béziers (in-and-out was 0.0421 at a quarter where SwiftUI's is
  0.0670); they are exact now, with the infinite slope at the arc's end. An *animation* along a
  circular curve still runs on the nearest Bézier.
- Every spring's `value(target:initialVelocity:time:)` and `velocity` agree within 0.0015, and
  its duration, bounce, response, damping ratio, mass, stiffness and damping, except as below.

Known differences, not changed:

| What | SwiftUI | Ours |
|---|---|---|
| `settlingDuration` (the property) | 0.8 for the default spring, 1.0447 bouncy, 1.5969 for 0.8 s with 0.3 bounce, 3.594 for mass 2, stiffness 120, damping 9 | 0.7321, 0.864, 1.3824, 3.3778: an envelope formula; SwiftUI's rule was not found (it is not one tolerance on the envelope: the product of time, damping ratio and frequency runs from 8.1 to 10.1 over the eleven) |
| `settlingDuration(target:initialVelocity:epsilon:)` | 0.6 for the default spring to 0.001 | 0.7611 |
| `Spring(settlingDuration: 1.2, dampingRatio: 0.7)` | response 0.7663, stiffness 67.24 | response 0.7042, stiffness 79.61 (follows from the rule above; its values over time differ by up to 0.057) |
| a spring with a negative bounce (−0.4 over 0.5 s) | reports stiffness 719.38 (the plain one times 2ζ² − 1) and a velocity 1.0 above ours at every time after 0, with the same values over time | stiffness 157.91 |
| `velocity(at:)` at the singular end of `easeIn` (1) and `easeOut` (0) | 0 and 1 | the limit, 1.7241 |
| `Color.primary` and `.secondary` resolved in light | opacity 0.8471 (216/255) and 0.498 | 0.85 and 0.5 |
