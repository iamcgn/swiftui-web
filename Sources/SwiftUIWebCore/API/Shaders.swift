// Shaders (iOS 17): a function from an app's Metal library, its arguments, and the three effects
// that run one over a view (colorEffect, distortionEffect, layerEffect), plus a shader used as a
// shape style. A browser has no Metal: the MetalShaders build plugin translates a target's
// `[[ stitchable ]]` functions to GLSL and adds them to `ShaderLibrary` as members carrying that
// source (decision 0030); any other function goes through the dynamic members and has none. A
// shader effect with a translated function paints the view into one group the WebGL painter runs
// the function over (`DisplayFilter.shader`); the other painters, and a function with no source,
// draw the view as it is. A shader used as a fill draws nothing yet. `compile(as:)` succeeds for
// a translated function whose signature fits the use and the arguments, and throws otherwise, as
// it does on a device for a shader that won't compile.
#if os(WASI)
import WebFoundation   // never full Foundation on wasm: it links ICU (decisions 0006, 0017)
#else
import Foundation
#endif
import WebGraphics

/// A library of shader functions, from the app's Metal sources.
@dynamicMemberLookup
public struct ShaderLibrary: Equatable, Hashable, @unchecked Sendable {
    enum Source: Hashable {
        case bundle(ObjectIdentifier)
        case url(URL)
        case data(Data)
    }
    let source: Source

    /// The library in the app's main bundle.
    public static let `default` = ShaderLibrary(source: .bundle(ObjectIdentifier(Bundle.main)))

    /// The library in `bundle`.
    public static func bundle(_ bundle: Bundle) -> ShaderLibrary { ShaderLibrary(source: .bundle(ObjectIdentifier(bundle))) }

    /// The library in the Metal library file at `url`.
    public init(url: URL) { source = .url(url) }

    /// The library in `data`, a Metal library's contents.
    public init(data: Data) { source = .data(data) }

    init(source: Source) { self.source = source }

    /// The function called `name` in the default library.
    public static subscript(dynamicMember name: String) -> ShaderFunction { ShaderFunction(library: .default, name: name) }

    /// The function called `name` in this library.
    public subscript(dynamicMember name: String) -> ShaderFunction { ShaderFunction(library: self, name: name) }
}

/// A function in a shader library; call it with its arguments to make a shader.
@dynamicCallable
public struct ShaderFunction: Equatable, Hashable, Sendable {
    /// The library the function is in.
    public var library: ShaderLibrary
    /// The function's name.
    public var name: String
    /// The function translated to GLSL by the MetalShaders plugin, or nil.
    public var _source: _ShaderSource?

    public init(library: ShaderLibrary, name: String) {
        self.library = library
        self.name = name
    }

    public init(library: ShaderLibrary, name: String, _source: _ShaderSource?) {
        self.library = library
        self.name = name
        self._source = _source
    }

    /// The shader that runs this function with `arguments`.
    public func dynamicallyCall(withArguments arguments: [Shader.Argument]) -> Shader {
        Shader(function: self, arguments: arguments)
    }
}

/// A shader function with its arguments, to run as an effect on a view or to fill a shape.
public struct Shader: Equatable, Sendable, ShapeStyle {
    /// One argument a shader function receives after its position (and colour or layer).
    public struct Argument: Equatable, Sendable {
        enum Value: Equatable, Sendable {
            case float([Float])
            case floatArray([Float])
            case color(Color)
            case colorArray([Color])
            case image(Image)
            case data(Data)
            case boundingRect
        }
        let value: Value

        /// A `float`.
        public static func float<T: BinaryFloatingPoint>(_ x: T) -> Argument { Argument(value: .float([Float(x)])) }
        /// A `float2`.
        public static func float2<T: BinaryFloatingPoint>(_ x: T, _ y: T) -> Argument { Argument(value: .float([Float(x), Float(y)])) }
        /// A `float2` holding a point.
        public static func float2(_ point: CGPoint) -> Argument { float2(point.x, point.y) }
        /// A `float2` holding a size.
        public static func float2(_ size: CGSize) -> Argument { float2(size.width, size.height) }
        /// A `float2` holding a vector.
        public static func float2(_ vector: CGVector) -> Argument { float2(vector.dx, vector.dy) }
        /// A `float3`.
        public static func float3<T: BinaryFloatingPoint>(_ x: T, _ y: T, _ z: T) -> Argument {
            Argument(value: .float([Float(x), Float(y), Float(z)]))
        }
        /// A `float4`.
        public static func float4<T: BinaryFloatingPoint>(_ x: T, _ y: T, _ z: T, _ w: T) -> Argument {
            Argument(value: .float([Float(x), Float(y), Float(z), Float(w)]))
        }
        /// A `device const float *` and its count.
        public static func floatArray(_ array: [Float]) -> Argument { Argument(value: .floatArray(array)) }
        /// A `half4` holding a colour.
        public static func color(_ color: Color) -> Argument { Argument(value: .color(color)) }
        /// A `device const half4 *` and its count.
        public static func colorArray(_ array: [Color]) -> Argument { Argument(value: .colorArray(array)) }
        /// A `texture2d<half>` holding an image.
        public static func image(_ image: Image) -> Argument { Argument(value: .image(image)) }
        /// A `device const void *` and its size in bytes.
        public static func data(_ data: Data) -> Argument { Argument(value: .data(data)) }
        /// A `float4` holding the bounds of the view or shape being drawn.
        public static var boundingRect: Argument { Argument(value: .boundingRect) }
    }

    /// How a shader is used, for `compile(as:)`.
    public struct UsageType: Hashable, Sendable {
        let kind: Int
        /// As the shader of `colorEffect`.
        public static let colorEffect = UsageType(kind: 0)
        /// As the shader of `distortionEffect`.
        public static let distortionEffect = UsageType(kind: 1)
        /// As the shader of `layerEffect`.
        public static let layerEffect = UsageType(kind: 2)
        /// As a fill: the shader passed to `fill(_:)` or `foregroundStyle(_:)` as a shape style.
        public static let shapeStyle = UsageType(kind: 3)
    }

    /// The function the shader runs.
    public var function: ShaderFunction
    /// The arguments it passes the function.
    public var arguments: [Argument]
    /// Whether colours the shader returns are dithered.
    public var dithersColor: Bool = true

    public init(function: ShaderFunction, arguments: [Argument]) {
        self.function = function
        self.arguments = arguments
    }

    /// Compiles the shader ahead of its first use: it succeeds for a function the MetalShaders
    /// plugin translated whose signature fits the use and the arguments, and throws otherwise,
    /// as it does on a device for a shader that won't compile.
    public func compile(as type: UsageType) async throws {
        guard let source = function._source, source.fits(type, arguments: arguments) else { throw _ShaderUnavailable(name: function.name) }
    }
}

/// A shader function translated from Metal to GLSL by the MetalShaders build plugin.
public struct _ShaderSource: Hashable, Sendable {
    /// What the function takes, in order.
    public enum Parameter: String, Hashable, Sendable {
        case position, color, layer, float, float2, float3, float4, int, floatArray, colorArray
    }
    /// The GLSL name of the function.
    public let entry: String
    public let parameters: [Parameter]
    /// Whether it returns a colour (else a position, for a distortion).
    public let returnsColor: Bool
    /// The function with its helpers and uniforms.
    public let glsl: String

    public init(entry: String, parameters: [Parameter], returnsColor: Bool, glsl: String) {
        self.entry = entry
        self.parameters = parameters
        self.returnsColor = returnsColor
        self.glsl = glsl
    }

    /// The parameters as `use` fills them. The translator marks a second `half4` or `float4` as the
    /// pixel's colour, which only a colour effect passes in: for every other use (a fill, say) it is
    /// an ordinary uniform the app supplies (#1291).
    func parameters(for use: Shader.UsageType) -> [Parameter] {
        use == .colorEffect ? parameters : parameters.map { $0 == .color ? .float4 : $0 }
    }

    /// The parameters the app's arguments fill for `use` (after the position, colour or layer).
    func argumentParameters(for use: Shader.UsageType) -> [Parameter] {
        parameters(for: use).filter { $0 != .position && $0 != .color && $0 != .layer }
    }

    /// How many values a float or colour array argument can hold in the browser (the translator's
    /// `MetalShaderTranslator.arrayCapacity`).
    public static let arrayCapacity = 64

    /// Whether the function can serve as `use` with `arguments`.
    func fits(_ use: Shader.UsageType, arguments: [Shader.Argument]) -> Bool {
        let kinds = self.parameters(for: use)
        let shape: Bool
        switch use {
        case .colorEffect: shape = returnsColor && kinds.starts(with: [.position, .color])
        case .distortionEffect: shape = !returnsColor && kinds.first == .position && !kinds.contains(.color) && !kinds.contains(.layer)
        case .layerEffect: shape = returnsColor && kinds.starts(with: [.position, .layer])
        default: shape = returnsColor && kinds.first == .position && !kinds.contains(.color) && !kinds.contains(.layer)
        }
        let expected = argumentParameters(for: use)
        guard shape, expected.count == arguments.count else { return false }
        return zip(expected, arguments).allSatisfy { parameter, argument in
            switch (parameter, argument.value) {
            case (.float, .float(let v)): v.count == 1
            case (.float2, .float(let v)): v.count == 2
            case (.float3, .float(let v)): v.count == 3
            case (.float4, .float(let v)): v.count == 4
            case (.float4, .color), (.float4, .boundingRect): true
            case (.int, .float(let v)): v.count == 1
            // The GLSL holds MetalShaderTranslator.arrayCapacity values an array: a longer one
            // doesn't fit, so its shader won't compile and its effect is left out, rather than
            // the shader seeing a shorter array than the app passed (#1294).
            case (.floatArray, .floatArray(let v)): v.count <= Self.arrayCapacity
            case (.colorArray, .colorArray(let v)): v.count <= Self.arrayCapacity
            default: false
            }
        }
    }
}

/// The error `Shader.compile(as:)` throws: the browser can't run Metal shaders.
public struct _ShaderUnavailable: Error, Sendable {
    public let name: String
}

extension Shader {
    /// The shader as the painters run it for `use` over a view of `size`, or nil when it can't
    /// run in a browser: a function the MetalShaders plugin didn't translate, one whose signature
    /// doesn't fit, or an image or data argument.
    package func _display(as use: UsageType, maxSampleOffset: CGSize, size: CGSize, environment: EnvironmentValues) -> DisplayShader? {
        guard let source = function._source, source.fits(use, arguments: arguments) else { return nil }
        func premultiplied(_ color: Color) -> [Double] {
            let c = color.resolve(in: environment) as RGBA
            return [c.red * c.alpha, c.green * c.alpha, c.blue * c.alpha, c.alpha]
        }
        var values: [DisplayShader.Value] = []
        for (parameter, argument) in zip(source.argumentParameters(for: use), arguments) {
            switch argument.value {
            case .float(let v): values.append(parameter == .int ? .int(Int(v[0])) : .float(v.map { Double($0) }))
            case .floatArray(let v): values.append(.floatArray(v.map { Double($0) }))
            case .color(let color): values.append(.float(premultiplied(color)))
            case .colorArray(let colors): values.append(.colorArray(colors.flatMap(premultiplied)))
            case .boundingRect: values.append(.float([0, 0, Double(size.width), Double(size.height)]))
            case .image, .data: return nil
            }
        }
        let kind: DisplayShader.Kind = use == .colorEffect ? .color : use == .distortionEffect ? .distortion : .layer
        return DisplayShader(kind: kind, entry: source.entry, glsl: source.glsl, values: values, maxSampleOffset: maxSampleOffset)
    }
}

/// Runs a shader over the content's rendering: `colorEffect`, `distortionEffect` or `layerEffect`.
public struct _ShaderEffect: Equatable {
    public var shader: Shader
    public var usage: Shader.UsageType
    public var maxSampleOffset: CGSize
    public var isEnabled: Bool

    public init(shader: Shader, usage: Shader.UsageType, maxSampleOffset: CGSize, isEnabled: Bool) {
        self.shader = shader
        self.usage = usage
        self.maxSampleOffset = maxSampleOffset
        self.isEnabled = isEnabled
    }
}

extension _ShaderEffect: ViewModifier {
    public typealias Body = Never

    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        ShaderEffectNode(context)
    }
}

extension View {
    /// Runs `shader` over each pixel's colour: it takes the pixel's position and colour and
    /// returns its new colour.
    nonisolated public func colorEffect(_ shader: Shader, isEnabled: Bool = true) -> some View {
        modifier(_ShaderEffect(shader: shader, usage: .colorEffect, maxSampleOffset: .zero, isEnabled: isEnabled))
    }

    /// Runs `shader` to move each pixel: it takes the pixel's position and returns where to take
    /// its colour from, at most `maxSampleOffset` away.
    nonisolated public func distortionEffect(_ shader: Shader, maxSampleOffset: CGSize, isEnabled: Bool = true) -> some View {
        modifier(_ShaderEffect(shader: shader, usage: .distortionEffect, maxSampleOffset: maxSampleOffset, isEnabled: isEnabled))
    }

    /// Runs `shader` over the view's rendered layer: it takes the pixel's position and samples
    /// the layer, at most `maxSampleOffset` away.
    nonisolated public func layerEffect(_ shader: Shader, maxSampleOffset: CGSize, isEnabled: Bool = true) -> some View {
        modifier(_ShaderEffect(shader: shader, usage: .layerEffect, maxSampleOffset: maxSampleOffset, isEnabled: isEnabled))
    }
}

extension VisualEffect {
    private func shading(_ shader: Shader, _ usage: Shader.UsageType, _ maxSampleOffset: CGSize, _ isEnabled: Bool) -> _VisualEffectModified {
        _VisualEffectModified(_steps: isEnabled ? _steps + [.shader(shader, usage: usage, maxSampleOffset: maxSampleOffset)] : _steps)
    }

    /// Runs `shader` over each pixel's colour.
    public func colorEffect(_ shader: Shader, isEnabled: Bool = true) -> some VisualEffect { shading(shader, .colorEffect, .zero, isEnabled) }

    /// Runs `shader` to move each pixel, at most `maxSampleOffset`.
    public func distortionEffect(_ shader: Shader, maxSampleOffset: CGSize, isEnabled: Bool = true) -> some VisualEffect {
        shading(shader, .distortionEffect, maxSampleOffset, isEnabled)
    }

    /// Runs `shader` over the view's layer, sampling at most `maxSampleOffset` away.
    public func layerEffect(_ shader: Shader, maxSampleOffset: CGSize, isEnabled: Bool = true) -> some VisualEffect {
        shading(shader, .layerEffect, maxSampleOffset, isEnabled)
    }
}
