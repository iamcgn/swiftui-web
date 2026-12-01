// Foundation Models (Sources/FoundationModels) as IceCubes' writing assistant uses it: the model
// reports itself unavailable, a session's requests and streams fail with `assetsUnavailable`,
// and `@Generable` types round-trip through generated content and JSON with the schema their
// `@Guide`s describe.
import Testing
import FoundationModels

@Generable(description: "Hashtags for a post")
struct GeneratedTags: Equatable {
    @Guide(description: "The hashtags, camelCased and prefixed with #.", .count(5))
    let values: [String]
    var note: String?
    @Guide(.range(1...10))
    var score: Int
}

@Generable
enum Tone: Equatable {
    case professional
    case casual
}

@Generable
enum Reply: Equatable {
    case empty
    case text(String)
    case scored(label: String, Int)
}

@Suite struct FoundationModelsTests {
    @Test func theModelIsUnavailable() {
        #expect(SystemLanguageModel.default.availability == .unavailable(.deviceNotEligible))
        #expect(!SystemLanguageModel.default.isAvailable)
        let model = SystemLanguageModel(useCase: .contentTagging, guardrails: .permissiveContentTransformations)
        #expect(model.useCase == .contentTagging)
        #expect(!model.supportsLocale())
    }

    @Test func requestsFailAsAssetsUnavailable() async {
        let session = LanguageModelSession(model: .init(useCase: .general)) {
            "You help write posts."
            "Keep them short."
        }
        session.prewarm()
        #expect(!session.isResponding)
        #expect(session.transcript.count == 1)
        if case .instructions(let instructions)? = session.transcript.first {
            #expect(instructions.segments.map(\.description) == ["You help write posts.\nKeep them short."])
        } else {
            Issue.record("the transcript doesn't start with the instructions")
        }
        do {
            _ = try await session.respond(to: "Fix this text", options: .init(temperature: 0.3))
            Issue.record("a request succeeded")
        } catch let error as LanguageModelSession.GenerationError {
            guard case .assetsUnavailable = error else { Issue.record("\(error)"); return }
            #expect(error.errorDescription != nil)
        } catch {
            Issue.record("\(error)")
        }
        await #expect(throws: LanguageModelSession.GenerationError.self) {
            _ = try await session.respond(to: "Tags for this post", generating: GeneratedTags.self)
        }
        await #expect(throws: LanguageModelSession.GenerationError.self) {
            for try await snapshot in session.streamResponse(to: "Shorten this", options: .init(temperature: 0.8)) {
                _ = snapshot.content
            }
        }
    }

    @Test func aStructRoundTrips() throws {
        let tags = GeneratedTags(values: ["#swift", "#web"], note: nil, score: 3)
        #expect(tags.generatedContent.jsonString == ##"{"values": ["#swift", "#web"], "note": null, "score": 3}"##)
        let read = try GeneratedTags(GeneratedContent(json: ##"{"values": ["#a"], "score": 7, "note": "x"}"##))
        #expect(read == GeneratedTags(values: ["#a"], note: "x", score: 7))
        #expect(try GeneratedTags(GeneratedContent(json: #"{"values": [], "score": 1}"#)).note == nil)
        #expect(throws: LanguageModelSession.GenerationError.self) { try GeneratedTags(GeneratedContent(json: #"{"score": 1}"#)) }

        let partial = try GeneratedTags.PartiallyGenerated(GeneratedContent(json: ##"{"values": ["#a"]}"##))
        #expect(partial.values == ["#a"])
        #expect(partial.score == nil)
        #expect(tags.asPartiallyGenerated().score == 3)
    }

    @Test func aStructsSchemaHasItsGuides() {
        let schema = GeneratedTags.generationSchema.debugDescription
        #expect(schema.hasPrefix(#"{"type": "object", "title": "GeneratedTags", "description": "Hashtags for a post""#))
        #expect(schema.contains(#""values": {"type": "array", "items": {"type": "string"}, "minItems": 5, "maxItems": 5, "description": "The hashtags, camelCased and prefixed with #."}"#))
        #expect(schema.contains(#""score": {"type": "integer", "minimum": 1, "maximum": 10}"#))
        #expect(schema.contains(#""required": ["values", "score"]"#))
    }

    @Test func enumsRoundTrip() throws {
        #expect(Tone.casual.generatedContent.jsonString == #""casual""#)
        #expect(try Tone(GeneratedContent(json: #""professional""#)) == .professional)
        #expect(throws: LanguageModelSession.GenerationError.self) { try Tone(GeneratedContent(json: #""angry""#)) }
        #expect(Tone.generationSchema.debugDescription == #"{"type": "string", "title": "Tone", "enum": ["professional", "casual"]}"#)

        for reply in [Reply.empty, .text("hi"), .scored(label: "ok", 2)] {
            #expect(try Reply(reply.generatedContent) == reply)
        }
        #expect(Reply.scored(label: "ok", 2).generatedContent.jsonString == #"{"scored": {"label": "ok", "_1": 2}}"#)
    }

    @Test func jsonReadsAndWrites() throws {
        let content = try GeneratedContent(json: #" {"a": [1, 2.5, -3e2, true, false, null], "b": "q\"\\\n\u00e9\ud83d\ude00"} "#)
        let properties = try content.properties()
        #expect(try properties["a"]?.elements().count == 6)
        #expect(try content.value(String.self, forProperty: "b") == "q\"\\\n\u{e9}\u{1F600}")
        #expect(content.jsonString == #"{"a": [1, 2.5, -300, true, false, null], "b": "q\"\\\n\#u{e9}\#u{1F600}"}"#)
        #expect(throws: LanguageModelSession.GenerationError.self) { try GeneratedContent(json: "[1, 2") }
        // RFC 8259 section 7: only the listed escapes, no raw control characters, surrogates in pairs.
        for malformed in [#"{"text": "\q"}"#, "{\"text\": \"line1\nline2\"}", #"["\ud83d"]"#, #"["\ude00"]"#,
                          #"["\ud83d\n"]"#, #"["\u+1ab"]"#, "[\"tab\there\"]"] {
            #expect(throws: LanguageModelSession.GenerationError.self, "\(malformed)") { try GeneratedContent(json: malformed) }
        }
        let escapes = try GeneratedContent(json: #"["a\nb", "\"q\"", "x\/y", "back\\slash", "\b\f\r\t"]"#).elements()
        #expect(try escapes.map { try $0.value(String.self) } == ["a\nb", "\"q\"", "x/y", "back\\slash", "\u{08}\u{0C}\r\t"])
        let made = GeneratedContent(properties: ["name": "Ada", "age": 36, "tags": ["x"]])
        #expect(made.jsonString == #"{"name": "Ada", "age": 36, "tags": ["x"]}"#)
        #expect(try made.value(Int.self, forProperty: "age") == 36)
    }
}
