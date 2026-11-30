/// Makes a view, view modifier or shape animatable (iOS 26): the macro adds the `Animatable`
/// conformance and an `animatableData` made of the type's stored `var` properties, leaving out
/// constants, wrapped properties and those marked `@AnimatableIgnored`.
@attached(member, names: named(animatableData))
@attached(extension, conformances: Animatable)
public macro Animatable() = #externalMacro(module: "SwiftUIWebMacros", type: "AnimatableMacro")

/// Leaves a stored property out of the animatable data `@Animatable` makes.
@attached(peer)
public macro AnimatableIgnored() = #externalMacro(module: "SwiftUIWebMacros", type: "AnimatableIgnoredMacro")
