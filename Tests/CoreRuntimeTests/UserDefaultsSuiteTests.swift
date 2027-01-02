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

#if os(WASI)
/// A suite another tab of the app stores (the host's storage event): this tab's objects for the
/// suite take the other tab's values, key observers and the external change handler hear of each
/// key that changed, and keys that stayed the same are not reported.
@Suite(.serialized) struct UserDefaultsOtherTabTests {
    final class Heard: @unchecked Sendable { var keys: [String] = [] }

    @Test func anotherTabsValuesReplaceThisTabs() {
        let name = "swiftuiweb.othertab.\(Int.random(in: 0..<1_000_000_000))"
        let defaults = UserDefaults(suiteName: name)!
        defaults.set(1, forKey: "same")
        defaults.set("old", forKey: "changed")
        defaults.set(true, forKey: "removed")
        let heard = Heard()
        let previous = UserDefaults._externalChangeHandler
        UserDefaults._externalChangeHandler = { object, key in if object === defaults { heard.keys.append(key) } }
        defer { UserDefaults._externalChangeHandler = previous }
        // What another tab wrote: the suite's whole JSON, as the host keeps it.
        let theirs: [String: UserDefaults._Value] = ["same": .int(1), "changed": .string("new"), "added": .double(2.5)]
        let text = (try? _TransferJSONEncoder().encode(theirs)).map { String(decoding: $0, as: UTF8.self) }
        UserDefaults._hostChanged(suite: name, text: text)
        #expect(heard.keys == ["added", "changed", "removed"], "\(heard.keys)")
        #expect(defaults.string(forKey: "changed") == "new" && defaults.double(forKey: "added") == 2.5)
        #expect(defaults.object(forKey: "removed") == nil && defaults.integer(forKey: "same") == 1)
        // A fresh object for the suite reads the same; removing the suite empties it.
        #expect(UserDefaults(suiteName: name)!.string(forKey: "changed") == "new")
        heard.keys = []
        UserDefaults._hostChanged(suite: name, text: nil)
        #expect(heard.keys == ["added", "changed", "same"] && defaults.dictionaryRepresentation()["same"] == nil)
        #expect(UserDefaults._loadedSuiteNames.contains(name))
    }
}
#endif
