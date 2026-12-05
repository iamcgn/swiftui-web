// CGFloat bridges to NSNumber as Double does, where CGFloat is its own struct (the Objective-C
// runtime SDK, decision 0027): `kern as NSNumber` in an attributes dictionary (Runestone, so
// GistHub), and `value as? CGFloat` back from one. With the stock SDK CGFloat is Double, which
// WebFoundation already bridges.
#if os(WASI) && canImport(ObjectiveC)
import WebFoundation

extension CGFloat: _WebNumberBridged {
    public typealias _ObjectiveCType = NSNumber
    public static func _webExactly(_ number: NSNumber) -> CGFloat? { Double._webExactly(number).map { CGFloat($0) } }
    public static func _webTruncating(_ number: NSNumber) -> CGFloat { CGFloat(number.doubleValue) }
    public var _webNumber: NSNumber { NSNumber(value: native) }
}

extension CGFloat {
    /// The number's value as a CGFloat, as Foundation's initializer has it.
    public init(truncating number: NSNumber) { self.init(number.doubleValue) }
}
#endif
