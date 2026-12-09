// Core Foundation's names on the web (Packages/WebGraphics/Sources/WebFoundation/CoreFoundation.swift),
// as keychain wrappers use them, and `rangeOfCharacter(from:)`, which Alamofire's form encoder
// and TelemetryDeck call: the same answers as Foundation's on macOS and Linux.
import Testing
import WebFoundation

@Suite struct CoreFoundationTests {
    @Test func rangeOfCharacterFindsScalarsInTheSet() {
        let text = "ab1c2"
        #expect(text.rangeOfCharacter(from: .decimalDigits).map { String(text[$0]) } == "1")
        #expect(text.rangeOfCharacter(from: .decimalDigits, options: .backwards).map { String(text[$0]) } == "2")
        #expect(text.rangeOfCharacter(from: .decimalDigits, options: .anchored) == nil)
        #expect("1ab".rangeOfCharacter(from: .decimalDigits, options: .anchored).map { String("1ab"[$0]) } == "1")
        #expect(text.rangeOfCharacter(from: CharacterSet(charactersIn: "xyz")) == nil)
        let tail = text.index(text.startIndex, offsetBy: 3)
        #expect(text.rangeOfCharacter(from: .decimalDigits, range: tail..<text.endIndex).map { String(text[$0]) } == "2")
        #expect("a b".rangeOfCharacter(from: .whitespaces) != nil && "ab".rangeOfCharacter(from: .whitespaces) == nil)
    }

    #if os(WASI)
    // Apple's are Core Foundation objects bridged to these; the wasm names are the Swift types.
    @Test func coreFoundationNamesAreTheirSwiftTypes() {
        let query: CFDictionary = ["r_Data": kCFBooleanTrue as Any, "m_Limit": "m_LimitOne" as CFString]
        #expect(query["r_Data"] as? Bool == true && query["m_Limit"] as? String == "m_LimitOne")
        #expect((kCFBooleanFalse as Any) as? Bool == false)
        let status: OSStatus = noErr
        #expect(status == 0)
        let data: CFData = Data([1, 2])
        #expect(data.count == 2)
        let error: CFError = NSError(domain: "keychain", code: -25300)
        #expect(error.code == -25300)
        // Clendar's app name: `Bundle.main.object(forInfoDictionaryKey: kCFBundleNameKey as String)`.
        #expect(kCFBundleNameKey as String == "CFBundleName" && kCFBundleVersionKey as String == "CFBundleVersion")
        #expect(kCFBundleIdentifierKey as String == "CFBundleIdentifier")
    }
    #endif

    #if os(WASI) || canImport(Darwin)
    // SwiftyChrono's Japanese parser folds full-width text to half-width this way before it
    // reads the numbers. Linux's Foundation keeps Core Foundation to itself, so this runs on
    // macOS and wasm.
    private func transformed(_ text: String, reverse: Bool = false) -> (String, Bool) {
        let str = NSMutableString(string: text) as CFMutableString
        let known = CFStringTransform(str, nil, kCFStringTransformFullwidthHalfwidth, reverse)
        return (str as String, known)
    }

    @Test func theWidthTransformFoldsFullwidthFormsToHalfwidth() {
        #expect(transformed("２０２６年１１月２８日") == ("2026年11月28日", true))
        #expect(transformed("ＡＢＣ\u{3000}ｘｙｚ！") == ("ABC xyz!", true))
        #expect(transformed("アイウ").0 == "\u{FF71}\u{FF72}\u{FF73}")
        #expect(transformed("ガパ").0 == "\u{FF76}\u{FF9E}\u{FF8A}\u{FF9F}")
        #expect(transformed("漢字 abc").0 == "漢字 abc")
    }

    @Test func reversedItWidensHalfwidthFormsAndVoicesKana() {
        #expect(transformed("2026", reverse: true).0 == "２０２６")
        #expect(transformed("\u{FF76}\u{FF9E}\u{FF8A}\u{FF9F}\u{FF71}", reverse: true).0 == "ガパア")
    }

    @Test func aRangeLimitsTheTransformAndTakesTheNewLength() {
        let str = NSMutableString(string: "１２ガ３") as CFMutableString
        var range = CFRangeMake(1, 2)
        #expect(CFStringTransform(str, &range, kCFStringTransformFullwidthHalfwidth, false))
        #expect(str as String == "１2\u{FF76}\u{FF9E}３")
        #expect(range.location == 1 && range.length == 3)
    }
    #endif

    #if os(WASI) || canImport(Darwin)
    // Dime's stall detector watches the main run loop sleep and wake this way.
    @Test func runLoopObserversAreAddedAndInvalidated() {
        let both = CFRunLoopActivity.beforeWaiting.rawValue | CFRunLoopActivity.afterWaiting.rawValue
        let observer = CFRunLoopObserverCreateWithHandler(kCFAllocatorDefault, both, true, CFIndex.max) { _, _ in }
        #expect(CFRunLoopObserverIsValid(observer) && CFRunLoopObserverDoesRepeat(observer))
        #expect(CFRunLoopObserverGetActivities(observer) == both && CFRunLoopObserverGetOrder(observer) == CFIndex.max)
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        #expect(CFRunLoopContainsObserver(CFRunLoopGetMain(), observer, .commonModes))
        CFRunLoopObserverInvalidate(observer)
        #expect(!CFRunLoopObserverIsValid(observer))
        #expect(!CFRunLoopContainsObserver(CFRunLoopGetMain(), observer, .commonModes))
    }
    #endif

    #if os(WASI)
    // The browser's loop is the main actor's: an observer hears it enter, then each turn end
    // once the queued work has run, until it is removed. (Waking for the next frame waits out
    // real time, which the wasm test runner can't: Node's WASI has no async io, so these
    // observers stop before the loop sleeps.)
    @MainActor @Test func runLoopObserversHearTheMainActorsTurns() async {
        final class Heard { var list: [CFRunLoopActivity] = [] }
        let heard = Heard()
        let observer = CFRunLoopObserverCreateWithHandler(kCFAllocatorDefault, CFRunLoopActivity.allActivities.rawValue, true, 0) { observer, activity in
            heard.list.append(activity)
            if activity == .beforeWaiting { CFRunLoopRemoveObserver(CFRunLoopGetMain(), observer, .commonModes) }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .defaultMode)
        #expect(heard.list.isEmpty && CFRunLoopContainsObserver(CFRunLoopGetMain(), observer, .defaultMode))
        for _ in 0..<200 where !heard.list.contains(.beforeWaiting) { await Task.yield() }
        #expect(heard.list == [.entry, .beforeTimers, .beforeSources, .beforeWaiting])
        #expect(CFRunLoopCopyCurrentMode(CFRunLoopGetMain()).map { $0.rawValue as String } == "kCFRunLoopDefaultMode")
        #expect(CFRunLoopObserverIsValid(observer) && !CFRunLoopContainsObserver(CFRunLoopGetMain(), observer, .commonModes))
        for _ in 0..<20 { await Task.yield() }
        #expect(heard.list.count == 4)
        CFRunLoopObserverInvalidate(observer)
    }

    @MainActor @Test func aRunLoopObserverThatDoesntRepeatHearsOnce() async {
        final class Heard { var count = 0 }
        let heard = Heard()
        let observer = CFRunLoopObserverCreateWithHandler(kCFAllocatorDefault, CFRunLoopActivity.beforeWaiting.rawValue, false, 0) { _, activity in
            if activity == .beforeWaiting { heard.count += 1 }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        for _ in 0..<200 where CFRunLoopObserverIsValid(observer) { await Task.yield() }
        for _ in 0..<20 { await Task.yield() }
        #expect(heard.count == 1 && !CFRunLoopObserverIsValid(observer))
        #expect(!CFRunLoopContainsObserver(CFRunLoopGetMain(), observer, .commonModes))
    }

    // Observers of one activity hear it lowest order first, whichever was added first.
    @MainActor @Test func runLoopObserversHearAnActivityLowestOrderFirst() async {
        final class Heard { var orders: [CFIndex] = [] }
        for orders in [[10, -10], [-10, 10]] as [[CFIndex]] {
            let heard = Heard()
            var observers: [CFRunLoopObserver] = []
            for order in orders {
                let observer = CFRunLoopObserverCreateWithHandler(kCFAllocatorDefault, CFRunLoopActivity.beforeWaiting.rawValue, true, order) { _, _ in
                    heard.orders.append(order)
                    if heard.orders.count == 2 { observers.forEach { CFRunLoopRemoveObserver(CFRunLoopGetMain(), $0, .commonModes) } }
                }!
                observers.append(observer)
            }
            observers.forEach { CFRunLoopAddObserver(CFRunLoopGetMain(), $0, .commonModes) }
            for _ in 0..<200 where heard.orders.count < 2 { await Task.yield() }
            #expect(heard.orders == [-10, 10])
            observers.forEach { CFRunLoopObserverInvalidate($0) }
        }
    }
    #endif
}
