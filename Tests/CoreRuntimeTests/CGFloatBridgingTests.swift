// CGFloat crosses the Objective-C bridge as Double does, now that it is its own struct with the
// Objective-C runtime SDK (decision 0027): Runestone's text attributes carry `kern as NSNumber`.
#if os(WASI) && canImport(ObjectiveC)
import Testing
import WebFoundation
import WebGraphics

@Suite struct CGFloatBridgingTests {
    @Test func cgFloatBridgesToNSNumberAndBack() {
        let kern: CGFloat = 1.5
        let attributes: [String: Any] = ["kern": kern as NSNumber]
        let number = attributes["kern"] as? NSNumber
        #expect(number?.doubleValue == 1.5)
        #expect(attributes["kern"] as? CGFloat == 1.5)
        #expect(CGFloat(truncating: NSNumber(value: 2.25)) == 2.25)
        #expect(NSNumber(value: 3) as? CGFloat == 3)
    }
}
#endif
