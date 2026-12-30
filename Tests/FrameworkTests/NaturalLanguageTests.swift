// The language recognizer (Sources/NaturalLanguage) on a sentence in each script it tells apart
// and in the Latin-script languages it scores by common words, the way IceCubes tags a post
// (the first hypothesis, kept at 0.85 or more) and Mlem picks what to translate from.
import Testing
import NaturalLanguage

private func top(_ text: String) -> (String, Double)? {
    let recognizer = NLLanguageRecognizer()
    recognizer.processString(text)
    guard let (language, confidence) = recognizer.languageHypotheses(withMaximum: 1).first else { return nil }
    return (language.rawValue, confidence)
}

@Suite struct NaturalLanguageTests {
    @Test func latinSentencesReachConfidence() {
        let sentences: [(String, String)] = [
            ("en", "The quick brown fox jumps over the lazy dog and the cat is happy"),
            ("fr", "Je pense que c'est une très bonne idée pour le projet de la semaine"),
            ("de", "Ich glaube, dass das eine sehr gute Idee für das Projekt ist"),
            ("it", "Questa è una bella giornata e non vedo l'ora di andare al mare con gli amici"),
            ("pt", "Eu acho que isso é uma boa ideia para o projeto da semana"),
            ("nl", "Ik denk dat het een goed idee is voor het project van de week"),
            ("sv", "Jag tror att det är en bra idé för projektet"),
            ("pl", "Myślę, że to jest bardzo dobry pomysł na ten projekt"),
            ("tr", "Bugün hava çok güzel ve ben de dışarı çıkmak istiyorum"),
            ("vi", "Tôi nghĩ rằng đây là một ý tưởng tốt cho dự án"),
            ("id", "Saya pikir ini adalah ide yang bagus untuk proyek kita"),
            ("es", "Hola, ¿cómo estás? Me gusta mucho la comida de este lugar porque es muy buena"),
        ]
        for (expected, sentence) in sentences {
            let result = top(sentence)
            #expect(result?.0 == expected, "\(sentence)")
            #expect((result?.1 ?? 0) >= 0.85, "\(sentence)")
        }
    }

    @Test func scriptsPickTheirLanguage() {
        let sentences: [(NLLanguage, String)] = [
            (.japanese, "今日はいい天気ですね"),
            (.simplifiedChinese, "我们今天去学校"),
            (.traditionalChinese, "我們今天去學校"),
            (.korean, "안녕하세요, 만나서 반갑습니다"),
            (.russian, "Привет, как дела? Это хороший день."),
            (.ukrainian, "Привіт, як справи? Сьогодні гарний день."),
            (.arabic, "مرحبا كيف حالك"),
            (.persian, "سلام، حال شما چطور است؟"),
            (.hebrew, "שלום, מה שלומך?"),
            (.greek, "Καλημέρα, τι κάνεις;"),
            (.thai, "สวัสดีครับ วันนี้อากาศดี"),
            (.hindi, "नमस्ते, आप कैसे हैं?"),
            (.georgian, "გამარჯობა"),
        ]
        for (expected, sentence) in sentences {
            #expect(NLLanguageRecognizer.dominantLanguage(for: sentence) == expected, "\(sentence)")
            let hypotheses = NLLanguageRecognizer().with(sentence).languageHypotheses(withMaximum: 3)
            #expect(hypotheses[expected] == 1, "\(sentence)")
        }
    }

    @Test func bulgarianIsToldFromRussianByItsWords() {
        #expect(NLLanguageRecognizer.dominantLanguage(for: "Здравейте, как сте? Днес е много хубав ден.") == .bulgarian)
        // No word or letter of either language's own: neither is sure enough for a 0.85 cut-off (#308).
        let unsure = NLLanguageRecognizer().with("Мама мыла раму").languageHypotheses(withMaximum: 2)
        #expect(unsure[.russian] == 1)
        let neither = NLLanguageRecognizer().with("Мама, кафе, банан").languageHypotheses(withMaximum: 2)
        #expect((neither[.russian] ?? 1) < 0.85 && (neither[.bulgarian] ?? 1) < 0.85)
    }

    @Test func mixedScriptsSplitTheHypotheses() {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString("Привет")
        recognizer.processString("γεια σου")
        let hypotheses = recognizer.languageHypotheses(withMaximum: 5)
        #expect(hypotheses.count == 2)
        #expect(abs((hypotheses[.russian] ?? 0) - 6.0 / 13.0) < 1e-9)
        #expect(abs((hypotheses[.greek] ?? 0) - 7.0 / 13.0) < 1e-9)
        #expect(recognizer.dominantLanguage == .greek)
        #expect(recognizer.languageHypotheses(withMaximum: 1).count == 1)
        #expect(recognizer.languageHypotheses(withMaximum: 0).isEmpty)
    }

    @Test func nothingToTellByIsNil() {
        #expect(NLLanguageRecognizer.dominantLanguage(for: "") == nil)
        #expect(NLLanguageRecognizer.dominantLanguage(for: "1234 !? 🎉") == nil)
        let recognizer = NLLanguageRecognizer()
        #expect(recognizer.languageHypotheses(withMaximum: 3).isEmpty)
        recognizer.processString("Das ist gut")
        #expect(recognizer.dominantLanguage == .german)
        recognizer.reset()
        #expect(recognizer.dominantLanguage == nil)
    }

    @Test func constraintsAndHints() {
        let recognizer = NLLanguageRecognizer()
        recognizer.processString("Ich glaube, dass das eine sehr gute Idee für das Projekt ist")
        recognizer.languageConstraints = [.english, .french]
        #expect(recognizer.dominantLanguage != .german)
        recognizer.languageConstraints = [.japanese]
        #expect(recognizer.dominantLanguage == nil)
        recognizer.languageConstraints = []
        #expect(recognizer.dominantLanguage == .german)

        // Danish and Norwegian share their common words: a hint settles it.
        let nordic = NLLanguageRecognizer()
        nordic.processString("det er ikke")
        nordic.languageHints = [.norwegian: 0.9, .danish: 0.1]
        #expect(nordic.dominantLanguage == .norwegian)
        nordic.languageHints = [.danish: 0.9]
        #expect(nordic.dominantLanguage == .danish)
    }

    @Test func languageValues() {
        #expect(NLLanguage.english.rawValue == "en")
        #expect(NLLanguage("zh-Hans") == .simplifiedChinese)
        #expect(NLLanguage(rawValue: "nb") == .norwegian)
        #expect(NLLanguage.undetermined.rawValue == "und")
    }
}

private extension NLLanguageRecognizer {
    func with(_ text: String) -> NLLanguageRecognizer {
        processString(text)
        return self
    }
}

/// Words, sentences and paragraphs, as apps count words and step through sentences.
@Suite struct NaturalLanguageTokenizerTests {
    private func tokens(_ text: String, _ unit: NLTokenUnit) -> [String] {
        let tokenizer = NLTokenizer(unit: unit)
        tokenizer.string = text
        return tokenizer.tokens(for: text.startIndex..<text.endIndex).map { String(text[$0]) }
    }

    @Test func wordsLeaveOutSpacesAndPunctuation() {
        #expect(tokens("Hello, world! Don't stop.", .word) == ["Hello", "world", "Don't", "stop"])
        #expect(tokens("It costs 1,000.50 in the U.S.A today", .word) == ["It", "costs", "1,000.50", "in", "the", "U.S.A", "today"])
        #expect(tokens("e-mail me_now", .word) == ["e", "mail", "me_now"])
        #expect(tokens("カタカナとひらがな漢字", .word) == ["カタカナ", "とひらがな", "漢", "字"])
        #expect(tokens("", .word).isEmpty)
    }

    @Test func emojiSymbolsAndNumbersAreMarked() {
        let text = "I ❤️ cats + Route 66 🐶"
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = text
        var found: [(String, NLTokenizer.Attributes)] = []
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, attributes in
            found.append((String(text[range]), attributes))
            return true
        }
        #expect(found.map(\.0) == ["I", "❤️", "cats", "+", "Route", "66", "🐶"])
        #expect(found.map(\.1) == [[], .emoji, [], .symbolic, [], .numeric, .emoji])
        var first: [String] = []
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in first.append(String(text[range])); return false }
        #expect(first == ["I"])
    }

    @Test func sentencesKeepTheSpacesAfterThem() {
        #expect(tokens("Hello world. How are you? I'm fine!\nNext line", .sentence)
                == ["Hello world. ", "How are you? ", "I'm fine!\n", "Next line"])
        #expect(tokens("Use e.g. this one. Then stop.", .sentence) == ["Use e.g. this one. ", "Then stop."])
        #expect(tokens("He said \"Go.\" Then he left.", .sentence) == ["He said \"Go.\" ", "Then he left."])
        // "!" and "?" end a sentence even before a lowercase word (#1457).
        #expect(tokens("Hi! yes.", .sentence) == ["Hi! ", "yes."])
        #expect(tokens("Really? no way.", .sentence) == ["Really? ", "no way."])
    }

    @Test func paragraphsAndTheDocument() {
        #expect(tokens("One\nTwo\n\nThree", .paragraph) == ["One\n", "Two\n", "\n", "Three"])
        #expect(tokens("One\nTwo", .document) == ["One\nTwo"])
    }

    @Test func theTokenAtAnIndex() {
        let text = "alpha beta"
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = text
        let insideBeta = text.index(text.startIndex, offsetBy: 7)
        #expect(String(text[tokenizer.tokenRange(at: insideBeta)]) == "beta")
        let space = text.index(text.startIndex, offsetBy: 5)
        #expect(tokenizer.tokenRange(at: space).isEmpty)
        let span = tokenizer.tokenRange(for: text.index(text.startIndex, offsetBy: 2)..<insideBeta)
        #expect(String(text[span]) == "alpha beta")
    }
}

/// Token types, languages and scripts in any language; lexical classes, lemmas, names and
/// sentiment in English.
@Suite struct NaturalLanguageTaggerTests {
    @Test func tokenTypesCoverEveryCharacter() {
        let text = "Hi, you 2!"
        let tagger = NLTagger(tagSchemes: [.tokenType])
        tagger.string = text
        let tagged = tagger.tags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .tokenType)
        #expect(tagged.map { String(text[$0.1]) } == ["Hi", ",", " ", "you", " ", "2", "!"])
        #expect(tagged.map(\.0) == [.word, .punctuation, .whitespace, .word, .whitespace, .word, .punctuation])
        let words = tagger.tags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .tokenType,
                                options: [.omitPunctuation, .omitWhitespace])
        #expect(words.map { String(text[$0.1]) } == ["Hi", "you", "2"])
    }

    @Test func languagesBySentenceAndFixedRanges() {
        let text = "The quick brown fox jumps over the lazy dog. Je pense que c'est une très bonne idée pour le projet."
        let tagger = NLTagger(tagSchemes: [.language, .lexicalClass])
        tagger.string = text
        let sentences = tagger.tags(in: text.startIndex..<text.endIndex, unit: .sentence, scheme: .language)
        #expect(sentences.map(\.0) == [NLTag("en"), NLTag("fr")])
        #expect(tagger.dominantLanguage != nil)
        let (lexical, range) = tagger.tag(at: text.startIndex, unit: .word, scheme: .lexicalClass)
        #expect(lexical == .determiner)
        #expect(String(text[range]) == "The")
        tagger.setLanguage(.german, range: text.startIndex..<text.index(text.startIndex, offsetBy: 3))
        #expect(tagger.tag(at: text.startIndex, unit: .word, scheme: .language).0 == NLTag("de"))
        // A scheme the tagger wasn't made with tags nothing.
        #expect(tagger.tag(at: text.startIndex, unit: .word, scheme: .tokenType).0 == nil)
    }

    @Test func englishLexicalClassesAndLemmas() {
        let text = "The quick brown fox jumps over the lazy dog."
        let tagger = NLTagger(tagSchemes: [.lexicalClass, .lemma])
        tagger.string = text
        let all = text.startIndex..<text.endIndex
        let classes = tagger.tags(in: all, unit: .word, scheme: .lexicalClass, options: [.omitWhitespace]).map(\.0)
        #expect(classes == [.determiner, .adjective, .adjective, .noun, .verb, .preposition, .determiner, .adjective, .noun, .sentenceTerminator])
        let lemmas = tagger.tags(in: all, unit: .word, scheme: .lemma, options: [.omitWhitespace, .omitPunctuation]).map { $0.0?.rawValue ?? "-" }
        #expect(lemmas == ["the", "quick", "brown", "fox", "jump", "over", "the", "lazy", "dog"])

        let other = "She was running to the stores and bought better shoes."
        tagger.string = other
        let otherLemmas = tagger.tags(in: other.startIndex..<other.endIndex, unit: .word, scheme: .lemma,
                                      options: [.omitWhitespace, .omitPunctuation]).map { $0.0?.rawValue ?? "-" }
        #expect(otherLemmas == ["she", "be", "run", "to", "the", "store", "and", "buy", "good", "shoe"])
        #expect(NLTagger.availableTagSchemes(for: .word, language: .english).contains(.lemma))
        #expect(!NLTagger.availableTagSchemes(for: .word, language: .french).contains(.lemma))
    }

    @Test func englishNamesJoinAndSentimentScores() {
        let text = "Yesterday Mary Jones flew from Paris to visit the people at Apple in Cupertino and they were very happy about it."
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = text
        let names = tagger.tags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType,
                                options: [.omitWhitespace, .omitPunctuation, .joinNames])
            .filter { $0.0 != .otherWord }
            .map { "\(text[$0.1]): \($0.0?.rawValue ?? "-")" }
        #expect(names == ["Mary Jones: PersonalName", "Paris: PlaceName", "Apple: OrganizationName", "Cupertino: PlaceName"])

        let review = "I really love this wonderful app! This is not good and the service was terrible."
        let scorer = NLTagger(tagSchemes: [.sentimentScore])
        scorer.string = review
        let scores = scorer.tags(in: review.startIndex..<review.endIndex, unit: .sentence, scheme: .sentimentScore)
            .compactMap { $0.0.flatMap { Double($0.rawValue) } }
        #expect(scores.count == 2)
        #expect((scores.first ?? 0) > 0.5 && (scores.last ?? 0) < -0.3)
        #expect(scores.allSatisfy { (-1...1).contains($0) })
    }

    @Test func scriptsTagEveryLanguage() {
        let text = "Hello Привет 你好"
        let tagger = NLTagger(tagSchemes: [.script])
        tagger.string = text
        let scripts = tagger.tags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .script, options: [.omitWhitespace])
            .map { $0.0?.rawValue ?? "-" }
        #expect(scripts == ["Latn", "Cyrl", "Hani", "Hani"])
    }

    @Test func gazetteersLabelWordsForAScheme() throws {
        let wines = try NLGazetteer(dictionary: ["Red": ["Merlot", "Malbec"], "White": ["Riesling"]], language: .english)
        #expect(wines.label(for: "merlot") == "Red" && wines.label(for: " RIESLING ") == "White" && wines.label(for: "Cola") == nil)
        let copy = try NLGazetteer(data: wines.data)
        #expect(copy.label(for: "Malbec") == "Red" && copy.language == .english)
        let text = "I had a Malbec and a Riesling."
        let tagger = NLTagger(tagSchemes: [.lexicalClass])
        tagger.string = text
        tagger.setLanguage(.english, range: text.startIndex..<text.endIndex)
        tagger.setGazetteers([wines], for: .lexicalClass)
        let tags = tagger.tags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .lexicalClass, options: [.omitWhitespace, .omitPunctuation])
            .map { "\(text[$0.1]):\($0.0?.rawValue ?? "-")" }
        #expect(tags.contains("Malbec:Red") && tags.contains("Riesling:White") && tags.contains("had:Verb"))
        #expect(tagger.gazetteers(for: .lexicalClass).count == 1)
    }

    @Test func customEmbeddingsMeasureDistances() throws {
        #expect(NLEmbedding.wordEmbedding(for: .english) == nil)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("embedding-\(UUID().uuidString).json")
        try NLEmbedding.write(["cat": [1, 0], "kitten": [0.9, 0.1], "car": [0, 1]], language: .english, revision: 1, to: url)
        let embedding = try NLEmbedding(contentsOf: url)
        #expect(embedding.dimension == 2 && embedding.vocabularySize == 3 && embedding.contains("cat"))
        #expect(embedding.distance(between: "cat", and: "kitten") < embedding.distance(between: "cat", and: "car"))
        #expect(embedding.neighbors(for: "cat", maximumCount: 1).map(\.0) == ["kitten"])
        try? FileManager.default.removeItem(at: url)
    }
}
