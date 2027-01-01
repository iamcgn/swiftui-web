// Putting items in the system's search is a stub only in a page (Sources/CoreSpotlight/
// CoreSpotlight.swift): indexing warns once in the console and keeps the items, as before, for
// the app's own queries.
#if os(WASI)
import WebFoundation
#else
import Foundation
import WebFoundation
#endif
import Testing
import CoreSpotlight

@Suite @MainActor struct CoreSpotlightPageStubTests {
    @Test func indexingWarnsThatItemsStayInsideTheApp() async throws {
        let index = CSSearchableIndex(name: "page-stub")
        let attributes = CSSearchableItemAttributeSet(contentType: .url)
        attributes.title = "Trip"
        var errors: [Bool] = []
        index.indexSearchableItems([CSSearchableItem(uniqueIdentifier: "trip", domainIdentifier: "page-stub", attributeSet: attributes)]) { errors.append($0 == nil) }
        #expect(errors == [true])
        #expect(_WebStub.hasWarned("CSSearchableIndex.indexSearchableItems(_:completionHandler:)"))
        try await index.indexSearchableItems([CSSearchableItem(uniqueIdentifier: "notes", domainIdentifier: "page-stub", attributeSet: attributes)])
        #expect(Set(index._items.keys) == ["trip", "notes"])
        try await index.deleteAllSearchableItems()
    }
}
