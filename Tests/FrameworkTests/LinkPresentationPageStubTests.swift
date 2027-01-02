// Link Presentation's metadata fetch is a stub only in a page (Sources/LinkPresentation): a fetch
// warns once in the console when it starts, as the browser's CORS refusal can't be told from other
// failures, and answers as before.
import Testing
import LinkPresentation
import WebFoundation

@Suite struct LinkPresentationPageStubTests {
    @Test func aFetchWarnsWhenItStarts() async {
        let provider = LPMetadataProvider()
        await #expect(throws: LPError(.metadataFetchNotAllowed)) {
            _ = try await provider.startFetchingMetadata(for: URL(string: "file:///etc/hosts")!)
        }
        #expect(_WebStub.hasWarned("LPMetadataProvider.startFetchingMetadata(for:)"))
    }
}
