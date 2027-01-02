// Lists as prose in the locale's language (WebFoundation/ListPatterns.swift), held to
// Foundation's ListFormatStyle on macOS.
import Testing
import Foundation
@testable import WebFoundation

// Serialized: one test swaps the shared host formatter, which another's "xx" list would
// otherwise read (macOS CI, Jan 2, 2027).
@Suite(.serialized) struct ListPatternTests {
    static let locales = ["en_US", "de_DE", "fr_FR", "es_ES", "it_IT", "pt_BR", "nl_NL", "sv_SE", "da_DK", "nb_NO", "ru_RU", "pl_PL", "zh_Hans_CN", "ja_JP"]
    static let lists: [[String]] = [[], ["one"], ["one", "two"], ["one", "two", "three"], ["a", "b", "c", "d"]]

    /// A language the table doesn't carry goes to the host's formatter, as BCP 47; without a
    /// host, or for a carried language, the table answers.
    @Test func otherLanguagesGoToTheHost() {
        let saved = _ListPatterns.host
        defer { _ListPatterns.host = saved }
        _ListPatterns.host = { locale, items, or, width in "\(locale)|\(items.joined(separator: "+"))|\(or)|\(width)" }
        #expect(_ListPatterns.join(["a", "b", "c"], localeIdentifier: "fi_FI") == "fi-FI|a+b+c|false|0")
        #expect(_ListPatterns.join(["a", "b"], or: true, width: 2, localeIdentifier: "ko_KR@calendar=gregorian") == "ko-KR|a+b|true|2")
        #expect(_ListPatterns.join(["a"], localeIdentifier: "fi_FI") == "a")
        #expect(_ListPatterns.join(["a", "b", "c"], localeIdentifier: "de_DE") == "a, b und c")
        #expect(_ListPatterns.join(["a", "b", "c"], localeIdentifier: "en_GB") == "a, b, and c")
        _ListPatterns.host = nil
        #expect(_ListPatterns.join(["a", "b", "c"], localeIdentifier: "fi_FI") == "a, b, and c")
    }

    #if canImport(Darwin)
    /// Foundation's lists in languages the table leaves to the browser, printed for comparing
    /// with Intl.ListFormat (LISTPROBE lines: locale, type, width, text).
    @Test func printFoundationsOtherLanguages() {
        for identifier in ["fi_FI", "tr_TR", "ko_KR", "ar_EG", "he_IL", "hi_IN", "cs_CZ", "el_GR", "hu_HU", "uk_UA", "vi_VN", "th_TH", "id_ID", "ro_RO"] {
            let locale = Locale(identifier: identifier)
            let items = ["a", "b", "c"]
            print("LISTPROBE \(identifier) and standard \(items.formatted(.list(type: .and).locale(locale)))")
            print("LISTPROBE \(identifier) and short \(items.formatted(.list(type: .and, width: .short).locale(locale)))")
            print("LISTPROBE \(identifier) and narrow \(items.formatted(.list(type: .and, width: .narrow).locale(locale)))")
            print("LISTPROBE \(identifier) or standard \(items.formatted(.list(type: .or).locale(locale)))")
        }
    }

    @Test(arguments: locales) func listsMatchFoundation(_ identifier: String) {
        let locale = Locale(identifier: identifier)
        for items in Self.lists {
            #expect(_ListPatterns.join(items, localeIdentifier: identifier) == items.formatted(.list(type: .and).locale(locale)), "\(identifier) and \(items)")
            #expect(_ListPatterns.join(items, or: true, localeIdentifier: identifier) == items.formatted(.list(type: .or).locale(locale)), "\(identifier) or \(items)")
        }
    }

    @Test func englishWidthsMatchFoundation() {
        let locale = Locale(identifier: "en_US")
        for items in Self.lists {
            #expect(_ListPatterns.join(items, width: 1, localeIdentifier: "en_US") == items.formatted(.list(type: .and, width: .short).locale(locale)))
            #expect(_ListPatterns.join(items, width: 2, localeIdentifier: "en_US") == items.formatted(.list(type: .and, width: .narrow).locale(locale)))
        }
    }

    @Test func spanishConjunctionsMatchFoundation() {
        let locale = Locale(identifier: "es_ES")
        for items in [["Juan", "Inés"], ["agua", "hielo"], ["padre", "hijo"], ["siete", "ocho"], ["uno", "otro"], ["mujer", "hombre"], ["10", "11"], ["7", "8"]] {
            #expect(_ListPatterns.join(items, localeIdentifier: "es_ES") == items.formatted(.list(type: .and).locale(locale)), "y \(items)")
            #expect(_ListPatterns.join(items, or: true, localeIdentifier: "es_ES") == items.formatted(.list(type: .or).locale(locale)), "o \(items)")
        }
    }
    #endif

    @Test func listsReadInTheLocalesLanguage() {
        #expect(_ListPatterns.join(["a", "b", "c"], localeIdentifier: "en_US") == "a, b, and c")
        #expect(_ListPatterns.join(["a", "b", "c"], localeIdentifier: "de_DE") == "a, b und c")
        #expect(_ListPatterns.join(["a", "b"], or: true, localeIdentifier: "fr_FR") == "a ou b")
        #expect(_ListPatterns.join(["Juan", "Inés"], localeIdentifier: "es_ES") == "Juan e Inés")
        #expect(_ListPatterns.join(["agua", "hielo"], localeIdentifier: "es") == "agua y hielo")
        #expect(_ListPatterns.join(["siete", "ocho"], or: true, localeIdentifier: "es_MX") == "siete u ocho")
        #expect(_ListPatterns.join(["東京", "大阪", "京都"], localeIdentifier: "ja_JP") == "東京、大阪、京都")
        #expect(_ListPatterns.join(["北京", "上海", "广州"], localeIdentifier: "zh_Hans_CN") == "北京、上海和广州")
        #expect(_ListPatterns.join(["a", "b", "c"], width: 1, localeIdentifier: "en") == "a, b, & c")
        #expect(_ListPatterns.join(["a", "b"], localeIdentifier: "xx") == "a and b")
    }
}
