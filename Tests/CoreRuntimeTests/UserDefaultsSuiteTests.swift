// User defaults suites held to Foundation's (#1020, #1021): the same tests run natively against
// Foundation's own defaults, so each expectation is Foundation's.
import Testing
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

@Suite(.serialized) struct UserDefaultsSuiteTests {
    private func freshName(_ label: String) -> String { "swiftuiweb.\(label).\(Int.random(in: 0..<1_000_000_000))" }

    /// #1021: two objects for one suite see each other's writes, and a fresh one sees both.
    @Test func twoObjectsForOneSuiteShareTheirValues() {
        let name = freshName("shared")
        let first = UserDefaults(suiteName: name)!, second = UserDefaults(suiteName: name)!
        first.set(17, forKey: "left")
        second.set(23, forKey: "right")
        let fresh = UserDefaults(suiteName: name)!
        #expect(fresh.integer(forKey: "left") == 17 && fresh.integer(forKey: "right") == 23)
        #expect(first.integer(forKey: "right") == 23 && second.integer(forKey: "left") == 17)
        first.removePersistentDomain(forName: name)
    }

    /// #1020: removing a persistent domain by name removes that one, and nothing for a name no
    /// suite has.
    @Test func removingADomainRemovesTheNamedOne() {
        let a = freshName("a"), b = freshName("b")
        func seeded() -> UserDefaults {
            UserDefaults(suiteName: a)!.set(11, forKey: "value")
            UserDefaults(suiteName: b)!.set(22, forKey: "value")
            return UserDefaults(suiteName: a)!
        }
        func read() -> [Int] { [UserDefaults(suiteName: a)!.integer(forKey: "value"), UserDefaults(suiteName: b)!.integer(forKey: "value")] }
        seeded().removePersistentDomain(forName: freshName("missing"))
        #expect(read() == [11, 22])
        seeded().removePersistentDomain(forName: b)
        #expect(read() == [11, 0])
        seeded().removePersistentDomain(forName: a)
        #expect(read() == [0, 22])
        UserDefaults(suiteName: a)!.removePersistentDomain(forName: a)
        UserDefaults(suiteName: b)!.removePersistentDomain(forName: b)
    }
}
