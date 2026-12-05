// CGFloat crosses into JavaScript as a number, as Double does. Where CGFloat is its own struct
// (the Objective-C runtime SDK, decision 0027), JavaScriptKit knows nothing of it, and the
// implicit Double conversion does not reach a generic `ConvertibleToJSValue` argument. With the
// stock SDK CGFloat is Double, which already conforms.
#if os(WASI) && canImport(ObjectiveC)
import WebGraphics
import JavaScriptKit

extension CGFloat: @retroactive ConvertibleToJSValue {
    public var jsValue: JSValue { .number(native) }
}

// `construct(from:)` comes from JavaScriptKit's BinaryFloatingPoint default.
extension CGFloat: @retroactive ConstructibleFromJSValue {}
#endif
