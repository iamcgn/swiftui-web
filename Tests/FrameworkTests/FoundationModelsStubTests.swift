// Foundation Models' model and its requests are stubs only (Sources/FoundationModels): each warns
// once in the console that it is one and answers as before, as no page or desktop app can reach
// Apple's on-device model.
import Testing
import FoundationModels
import WebFoundation

/// Whether a request throws `GenerationError.assetsUnavailable`.
private func throwsUnavailable(_ body: () async throws -> Void) async -> Bool {
    do {
        try await body()
        return false
    } catch let error as LanguageModelSession.GenerationError {
        if case .assetsUnavailable = error { return true }
        return false
    } catch {
        return false
    }
}

/// Whether a stream throws `GenerationError.assetsUnavailable` when it is read.
private func failsUnavailable<Content: Generable>(_ stream: LanguageModelSession.ResponseStream<Content>) async -> Bool {
    await throwsUnavailable { _ = try await stream.collect() }
}

@Suite(.serialized) struct FoundationModelsStubTests {
    @Test func theModelWarnsThatItIsAStub() {
        #expect(SystemLanguageModel.default.availability == .unavailable(.deviceNotEligible))
        #expect(!SystemLanguageModel(useCase: .contentTagging).isAvailable)
        #expect(_WebStub.hasWarned("SystemLanguageModel.availability"))
        #expect(!SystemLanguageModel.default.supportsLocale())
        #expect(_WebStub.hasWarned("SystemLanguageModel.supportsLocale(_:)"))
        #expect(_WebStub.hasWarned("SystemLanguageModel.availability"))
    }

    @Test func aSessionsRequestsWarnThatTheyAreStubs() async {
        let session = LanguageModelSession(model: .default) { "You help write posts." }
        let schema = GeneratedTags.generationSchema
        session.prewarm()
        #expect(!session.isResponding)
        #expect(_WebStub.hasWarned("LanguageModelSession.prewarm(promptPrefix:)"))

        let failed1 = await throwsUnavailable { _ = try await session.respond(to: "Fix this text") }
        #expect(failed1)
        #expect(_WebStub.hasWarned("LanguageModelSession.respond(to:options:)"))
        let failed2 = await throwsUnavailable { _ = try await session.respond { "Fix this text" } }
        #expect(failed2)
        #expect(_WebStub.hasWarned("LanguageModelSession.respond(options:prompt:)"))
        let failed3 = await throwsUnavailable { _ = try await session.respond(to: "Tags for this post", generating: GeneratedTags.self) }
        #expect(failed3)
        #expect(_WebStub.hasWarned("LanguageModelSession.respond(to:generating:includeSchemaInPrompt:options:)"))
        let failed4 = await throwsUnavailable { _ = try await session.respond(generating: GeneratedTags.self) { "Tags for this post" } }
        #expect(failed4)
        #expect(_WebStub.hasWarned("LanguageModelSession.respond(generating:includeSchemaInPrompt:options:prompt:)"))
        let failed5 = await throwsUnavailable { _ = try await session.respond(to: "Tags for this post", schema: schema) }
        #expect(failed5)
        #expect(_WebStub.hasWarned("LanguageModelSession.respond(to:schema:includeSchemaInPrompt:options:)"))
        let failed6 = await throwsUnavailable { _ = try await session.respond(schema: schema) { "Tags for this post" } }
        #expect(failed6)
        #expect(_WebStub.hasWarned("LanguageModelSession.respond(schema:includeSchemaInPrompt:options:prompt:)"))

        let text = session.streamResponse(to: "Shorten this")
        #expect(_WebStub.hasWarned("LanguageModelSession.streamResponse(to:options:)"))
        #expect(await failsUnavailable(text))
        let built = session.streamResponse { "Shorten this" }
        #expect(_WebStub.hasWarned("LanguageModelSession.streamResponse(options:prompt:)"))
        #expect(await failsUnavailable(built))
        let tags = session.streamResponse(to: "Tags for this post", generating: GeneratedTags.self)
        #expect(_WebStub.hasWarned("LanguageModelSession.streamResponse(to:generating:includeSchemaInPrompt:options:)"))
        #expect(await failsUnavailable(tags))
        let builtTags = session.streamResponse(generating: GeneratedTags.self) { "Tags for this post" }
        #expect(_WebStub.hasWarned("LanguageModelSession.streamResponse(generating:includeSchemaInPrompt:options:prompt:)"))
        #expect(await failsUnavailable(builtTags))
        let content = session.streamResponse(to: "Tags for this post", schema: schema)
        #expect(_WebStub.hasWarned("LanguageModelSession.streamResponse(to:schema:includeSchemaInPrompt:options:)"))
        #expect(await failsUnavailable(content))

        #expect(_WebStub.hasWarned("LanguageModelSession.respond(to:options:)"))
    }
}
