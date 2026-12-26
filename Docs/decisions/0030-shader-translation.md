# 0030 — SwiftUI's shaders, translated from Metal to GLSL

## Context

SwiftUI runs an app's shader functions over a view (`colorEffect`, `distortionEffect`,
`layerEffect`) or as a fill. The functions are `[[ stitchable ]]` functions in the app's `.metal`
files, written in the Metal Shading Language. A browser has no Metal, but SwiftUIWeb already
paints with WebGL2 (decision 0026). In the 32 apps of the sweep, 2 use such functions
(OscarWeather 10, SwiftUIExperiments 1), and none uses compute kernels.

## Decision

- **Build time:** the MetalShaders build plugin reads a target's `.metal` files and translates
  their stitchable functions to GLSL ES 3.0 with our own translator (`MetalShaderTranslator`, pure
  Swift). No outside tool, so no outside licence, and the translator runs only on the build host.
- **Library:** the plugin writes each translated function as a `ShaderLibrary` member, static and
  instance, carrying the GLSL (`_ShaderSource`). Members are internal to the target, as its
  library is. A function the translator leaves out still goes through `ShaderLibrary`'s dynamic
  members, has no source, and the view draws without it.
- **Scope:** the part of the Metal Shading Language that stitchable functions use: scalars,
  vectors and matrices, structs, helper functions, file-scope constants, loops, Metal's maths,
  `SwiftUI::Layer.sample`, and float and colour arrays (as uniform arrays of 64). Images, raw
  data, pointers beyond array arguments, `as_type` and templates are left out, with the reason.
- **Literals:** GLSL ES doesn't convert integers to floats. An integer literal stays an integer
  beside integers (an index, an integer declaration, an integer operand, a bit operation) and
  becomes a float elsewhere; an integer variable in float arithmetic is wrapped in `float()`;
  a vector initialised from a scalar gets its constructor.
- **Page size:** an app with no `.metal` files pays nothing: the plugin writes no members. An app with shaders carries its
  functions' GLSL as strings.

## Consequences

- `compile(as:)` succeeds for a translated function whose signature fits the use and whose
  arguments match its parameters, and throws otherwise.
- The painter is to run a translated function over the view's offscreen group in WebGL2 (the
  change after this one). The Canvas2D painter can't run shaders, so there the view will draw
  without the effect, as it does now.
- Metal's own drawing API (MapLibre's custom layers, an `MTKView`) is not covered: it stays a gap.
