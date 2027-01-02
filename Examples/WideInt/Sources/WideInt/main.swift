// Passes integers wider than 32 bits to JavaScript and back, the way an app with a 64-bit Int
// (decision 0033) does, and leaves what JavaScript saw in `globalThis.__wideInt` for
// Playwright/wide-int-probe.mjs. A check that fails in Swift is written there too, so the probe
// names it; a trap (JavaScriptKit's 32-bit assertion) stops the app before `done`.
import JavaScriptKit

let global = JSObject.global
let result = JSObject.global.Object.function!.new()
result.bitWidth = .number(Double(Int.bitWidth))

// Int and UInt to JavaScript: each arrives as the same number.
let wide = 419_320_825_566          // EasyCrypto's literal: above 2^31
let negative = -5_000_000_000
let unsigned: UInt = 6_000_000_000
let largest = 9_007_199_254_740_991 // 2^53 - 1, the largest integer a JavaScript number holds exactly
result.wide = wide.jsValue
result.negative = negative.jsValue
result.unsigned = unsigned.jsValue
result.largest = largest.jsValue

// And back: a JavaScript number above 32 bits decodes into Int and UInt.
let fromJS = global.Number.function!(419_320_825_566.0)
result.intBack = .boolean(Int.construct(from: fromJS) == wide)
result.uintBack = .boolean(UInt.construct(from: global.Number.function!(6_000_000_000.0)) == unsigned)
result.negativeBack = .boolean(Int.construct(from: negative.jsValue) == negative)

// A typed array of Int: JavaScript sees 8-byte elements, and the bytes come back unchanged.
let values = [wide, negative, 1, largest]
let typed = JSTypedArray<Int>(values)
result.typedClass = .string(typed.jsObject.constructor.name.string ?? "")
result.typedLength = .number(Double(typed.jsObject.length.number ?? -1))
result.typedFirst = .string(global.String.function!(typed.jsObject[0]).string ?? "")
var copied = [Int](repeating: 0, count: values.count)
copied.withUnsafeMutableBufferPointer { typed.copyMemory(to: $0) }
result.typedRoundTrip = .boolean(copied == values)
let unsignedTyped = JSTypedArray<UInt>([unsigned, 2])
result.unsignedTypedClass = .string(unsignedTyped.jsObject.constructor.name.string ?? "")

result.done = .boolean(true)
global.__wideInt = .object(result)
