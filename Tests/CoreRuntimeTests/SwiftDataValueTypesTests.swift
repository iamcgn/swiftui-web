// SwiftData attributes of the value types Apple stores that are not strings or plain numbers:
// UUID, Float, Int64, Int32, Decimal and Set, and an implicitly unwrapped optional (Thunderbird's
// `TempEmail` has `var uuid: UUID` and `var attachments: [Data]!`).
//
// What the tests prove: `@Model` compiles such a class, each value comes back from the host store
// as it went in (an Int64 past 32 bits, a Decimal with more digits than a double keeps), and a
// nil implicitly unwrapped optional comes back nil.
import Testing
import SwiftUI
import SwiftData
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)

@Model
final class ValueTypesRecord {
    var name: String
    var uuid: UUID
    var ratio: Float
    var big: Int64
    var small: Int32
    var price: Decimal
    var tags: Set<String>
    var attachments: [Data]!
    init(name: String, uuid: UUID, ratio: Float, big: Int64, small: Int32, price: Decimal, tags: Set<String>, attachments: [Data]!) {
        self.name = name; self.uuid = uuid; self.ratio = ratio; self.big = big; self.small = small
        self.price = price; self.tags = tags; self.attachments = attachments
    }
}

extension SwiftDataHostSuites {
@Suite(.serialized) struct SwiftDataValueTypesTests {
    @Test @MainActor func everyValueTypeComesBackFromTheStore() throws {
        nonisolated(unsafe) var saved: [String: String] = [:]
        _ModelStore.Host.store = (load: { saved[$0] }, save: { name, json in saved[name] = json })
        defer { _ModelStore.Host.store = nil }
        let name = "value-types-\(Int.random(in: 0..<1_000_000))"
        let schema = Schema([ValueTypesRecord.self])
        func open() throws -> ModelContainer {
            try ModelContainer(for: schema, configurations: [ModelConfiguration(name, schema: schema, isStoredInMemoryOnly: false)])
        }
        let id = UUID()
        let price = try #require(Decimal(string: "12345678901234.5678901"))
        do {
            let context = try open().mainContext
            context.insert(ValueTypesRecord(name: "a", uuid: id, ratio: 0.25, big: 9_000_000_000, small: -7, price: price,
                                            tags: ["inbox", "pinned"], attachments: [Data([1, 2, 3])]))
            context.insert(ValueTypesRecord(name: "b", uuid: UUID(), ratio: 1, big: 0, small: 0, price: 0, tags: [], attachments: nil))
            try context.save()
        }
        let records = try open().mainContext.fetch(FetchDescriptor<ValueTypesRecord>(sortBy: [SortDescriptor(\.name)]))
        #expect(records.count == 2)
        let first = try #require(records.first)
        #expect(first.uuid == id)
        #expect(first.ratio == 0.25)
        #expect(first.big == 9_000_000_000)
        #expect(first.small == -7)
        #expect(first.price == price)
        #expect(first.tags == ["inbox", "pinned"])
        #expect(first.attachments == [Data([1, 2, 3])])
        #expect(records.last?.attachments == nil)
    }
}
}
#endif
