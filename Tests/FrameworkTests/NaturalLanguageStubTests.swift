// Natural Language's stubs (Sources/NaturalLanguage/Embedding.swift and Gazetteer.swift): Apple's
// trained embeddings and data in Apple's compiled formats each warn once in the console and answer
// as before (no embedding, a load that throws); the tokenizer, tagger and recognizer are not stubs.
import Testing
import NaturalLanguage
import WebFoundation

/// Bytes in no format this module reads, as a file in Apple's compiled format is.
private let compiled = Data([0x62, 0x70, 0x6C, 0x69, 0x73, 0x74, 0x30, 0x30, 0x00, 0x01])

@Suite(.serialized) struct NaturalLanguageStubTests {
    @Test func applesEmbeddingsWarnThatTheyAreStubs() throws {
        #expect(NLEmbedding.wordEmbedding(for: .english) == nil)
        #expect(NLEmbedding.wordEmbedding(for: .english, revision: 1) == nil)
        #expect(_WebStub.hasWarned("NLEmbedding.wordEmbedding(for:)"))
        #expect(NLEmbedding.sentenceEmbedding(for: .english) == nil)
        #expect(NLEmbedding.sentenceEmbedding(for: .english, revision: 1) == nil)
        #expect(_WebStub.hasWarned("NLEmbedding.sentenceEmbedding(for:)"))
        #expect(NLEmbedding.supportedRevisions(for: .english).isEmpty)
        #expect(_WebStub.hasWarned("NLEmbedding.supportedRevisions(for:)"))
        #expect(NLEmbedding.currentRevision(for: .english) == 0)
        #expect(_WebStub.hasWarned("NLEmbedding.currentRevision(for:)"))
        #expect(NLEmbedding.supportedSentenceEmbeddingRevisions(for: .english).isEmpty)
        #expect(_WebStub.hasWarned("NLEmbedding.supportedSentenceEmbeddingRevisions(for:)"))
        #expect(NLEmbedding.currentSentenceEmbeddingRevision(for: .english) == 0)
        #expect(_WebStub.hasWarned("NLEmbedding.currentSentenceEmbeddingRevision(for:)"))

        let url = FileManager.default.temporaryDirectory.appendingPathComponent("compiled-\(UUID().uuidString).mlmodelc")
        try compiled.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(throws: (any Error).self) { _ = try NLEmbedding(contentsOf: url) }
        #expect(_WebStub.hasWarned("NLEmbedding.init(contentsOf:)"))
        #expect(_WebStub.hasWarned("NLEmbedding.wordEmbedding(for:)"))
    }

    @Test func applesGazetteerDataWarnsThatItIsAStub() throws {
        #expect(throws: (any Error).self) { _ = try NLGazetteer(data: compiled) }
        #expect(_WebStub.hasWarned("NLGazetteer.init(data:)"))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("compiled-\(UUID().uuidString).mlmodelc")
        try compiled.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(throws: (any Error).self) { _ = try NLGazetteer(contentsOf: url) }
        #expect(_WebStub.hasWarned("NLGazetteer.init(contentsOf:)"))
        // The module's own data still loads.
        let wines = try NLGazetteer(dictionary: ["Red": ["Merlot"]], language: .english)
        #expect(try NLGazetteer(data: wines.data).label(for: "merlot") == "Red")
        #expect(_WebStub.hasWarned("NLGazetteer.init(data:)"))
    }
}
