// AppIntents' assistant schemas (Sources/AppIntents/AssistantSchemas.swift): `.domain.name`
// schemas name themselves, and the schema macros make an intent, entity or enum conform to its
// schema protocol, which supplies the title or type name the schema stands for.
import WebFoundation
import Testing
import AppIntents

@AssistantEnum(schema: .photos.assetType)
private enum AssetKind: String, AppEnum {
    case photo, video
    static var caseDisplayRepresentations: [AssetKind: DisplayRepresentation] { [.photo: "Photo", .video: "Video"] }
}

@AssistantEntity(schema: .photos.asset)
private struct Asset: AppEntity {
    let id: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: LocalizedStringResource(stringLiteral: id)) }
    static var defaultQuery: AssetQuery { AssetQuery() }
}

private struct AssetQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [Asset] { identifiers.map(Asset.init(id:)) }
}

@AssistantIntent(schema: .photos.openAsset)
private struct OpenAssetIntent: AppIntent {
    @Parameter(title: "Asset") var target: Asset?
    func perform() async throws -> some IntentResult { .result() }
}

@Suite struct AppIntentsAssistantSchemaTests {
    @Test func schemasNameTheirDomainAndShape() {
        let intent: AssistantSchemas.Intent = .photos.openAsset
        #expect(intent.identifier == "photos.openAsset")
        #expect(AssistantSchemas.Intent.mail.sendDraft == AssistantSchemas.Intent("mail", "sendDraft"))
        #expect(AssistantSchemas.Enum.photos.assetType.description == "photos.assetType")
        #expect(AssistantSchemas.Intent.wordProcessor.open.identifier == "wordProcessor.open")
    }

    @Test func theMacrosAddTheSchemaConformance() async throws {
        #expect((OpenAssetIntent.self as Any.Type) is any AssistantSchemaIntent.Type)
        #expect(!OpenAssetIntent.isAssistantOnly)
        #expect(OpenAssetIntent.title.key == "OpenAssetIntent")
        #expect((Asset.self as Any.Type) is any AssistantSchemaEntity.Type)
        #expect(Asset.typeDisplayRepresentation.name.key == "Asset")
        #expect((AssetKind.self as Any.Type) is any AssistantSchemaEnum.Type)
        _ = try await OpenAssetIntent().perform()
    }
}
