// `@Generable` makes a struct or an enum generable: its schema (each stored property, with the
// description and guides its `@Guide` gives, or each case), its conversions to and from generated
// content, and, for a struct, a `PartiallyGenerated` form with every property optional.

/// Makes the type generable.
@attached(extension, conformances: Generable, names: named(init(_:)), named(generatedContent), named(generationSchema), named(PartiallyGenerated))
public macro Generable(description: String? = nil) = #externalMacro(module: "FoundationModelsMacros", type: "GenerableMacro")

/// Describes a property of a generable type for the model, and narrows what it may generate.
@attached(peer)
public macro Guide(description: String? = nil, _ guides: _GuideArgument...) = #externalMacro(module: "FoundationModelsMacros", type: "GuideMacro")

/// Describes a string property of a generable type, which must match `guide`.
@attached(peer)
public macro Guide<RegexOutput>(description: String? = nil, _ guide: Regex<RegexOutput>) = #externalMacro(module: "FoundationModelsMacros", type: "GuideMacro")
