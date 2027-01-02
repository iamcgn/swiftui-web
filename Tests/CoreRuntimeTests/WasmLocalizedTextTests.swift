// Localized text on wasm: `Text` keys and `String(localized:)` values looked up as Apple forms
// their keys (each interpolated value a format specifier, `"%lld rockets"`), in `.strings`,
// `.stringsdict` and string catalog (`.xcstrings`) tables, plural forms chosen by the values
// with each language's plural rules, and a looked-up plural format filled by `String(format:)`.
//
// What the tests prove: a stringsdict's zero, one and other forms; positional variables; a
// catalog's plain entry, plural variation, device variation and substitution; Russian and
// Arabic categories; a Text key with no entry shows its values in the locale's format; and a
// Text with an entry shows the entry.
#if os(WASI)
import Testing
import WebFoundation
import SwiftUIWebCore

@Suite(.serialized) struct WasmLocalizedTextTests {
    static let stringsdict = """
    <?xml version="1.0" encoding="UTF-8"?>
    <plist version="1.0"><dict>
      <key>%lld rockets</key><dict>
        <key>NSStringLocalizedFormatKey</key><string>%#@rockets@</string>
        <key>rockets</key><dict>
          <key>NSStringFormatSpecTypeKey</key><string>NSStringPluralRuleType</string>
          <key>NSStringFormatValueTypeKey</key><string>lld</string>
          <key>zero</key><string>no rockets</string>
          <key>one</key><string>%lld rocket</string>
          <key>few</key><string>%lld ракеты</string>
          <key>many</key><string>%lld ракет</string>
          <key>other</key><string>%lld rockets</string>
        </dict>
      </dict>
      <key>%@ flew %lld times</key><dict>
        <key>NSStringLocalizedFormatKey</key><string>%2$#@times@ for %1$@</string>
        <key>times</key><dict>
          <key>NSStringFormatSpecTypeKey</key><string>NSStringPluralRuleType</string>
          <key>one</key><string>once</string>
          <key>two</key><string>twice</string>
          <key>other</key><string>%d times</string>
        </dict>
      </dict>
    </dict></plist>
    """

    static let catalog = """
    {"sourceLanguage": "en", "version": "1.0", "strings": {
      "title": {"localizations": {"en": {"stringUnit": {"state": "translated", "value": "Launch day"}},
                                  "fr": {"stringUnit": {"state": "translated", "value": "Jour de lancement"}}}},
      "%lld boosters": {"localizations": {"en": {"variations": {"plural": {
          "one": {"stringUnit": {"state": "translated", "value": "%lld booster"}},
          "other": {"stringUnit": {"state": "translated", "value": "%lld boosters"}}}}}}},
      "Tap here": {"localizations": {"en": {"variations": {"device": {
          "iphone": {"stringUnit": {"state": "translated", "value": "Tap here"}},
          "mac": {"stringUnit": {"state": "translated", "value": "Click here"}},
          "other": {"stringUnit": {"state": "translated", "value": "Choose here"}}}}}}},
      "%@ has %lld crew": {"localizations": {"en": {
          "stringUnit": {"state": "translated", "value": "%1$@ has %2$#@crew@"},
          "substitutions": {"crew": {"argNum": 2, "formatSpecifier": "lld", "variations": {"plural": {
              "one": {"stringUnit": {"state": "translated", "value": "%arg astronaut"}},
              "other": {"stringUnit": {"state": "translated", "value": "%arg astronauts"}}}}}}}}}
    }}
    """

    private func install(_ body: () throws -> Void) rethrows {
        let files: [String: String] = [
            "assets/en.lproj/Plurals.stringsdict": Self.stringsdict,
            "assets/Plurals.stringsdict": Self.stringsdict,
            "assets/Catalog.xcstrings": Self.catalog,
            "assets/en.lproj/Localizable.strings": "\"%lld launches\" = \"%lld launches so far\";\n\"Hello\" = \"Hi there\";\n\"Hello %@!\" = \"Bonjour %@ !\";\n\"%@ and %@\" = \"%2$@ et %1$@\";\n\"%@ waits %lld days\" = \"%@ attend %lld jours\";\n",
        ]
        Bundle._hostResources = Set(files.keys.map { String($0.dropFirst("assets/".count)) })
        Bundle._hostReadResource = { files[$0].map { Array($0.utf8) } }
        Bundle._hostLocalizations = (languages: ["en", "fr"], source: "en")
        defer { Bundle._hostResources = nil; Bundle._hostReadResource = nil; Bundle._hostLocalizations = nil }
        try body()
    }

    @Test func stringsdictFormsFollowTheNumber() {
        install {
            let bundle = Bundle.main
            #expect(bundle._localizedFormat(forKey: "%lld rockets", table: "Plurals", arguments: [0]) == "no rockets")
            #expect(bundle._localizedFormat(forKey: "%lld rockets", table: "Plurals", arguments: [1]) == "1 rocket")
            #expect(bundle._localizedFormat(forKey: "%lld rockets", table: "Plurals", arguments: [7]) == "7 rockets")
            #expect(bundle._localizedFormat(forKey: "%@ flew %lld times", table: "Plurals", arguments: ["Ada", 1]) == "once for Ada")
            #expect(bundle._localizedFormat(forKey: "%@ flew %lld times", table: "Plurals", arguments: ["Ada", 3]) == "3 times for Ada")
            #expect(bundle._localizedFormat(forKey: "absent", table: "Plurals", arguments: []) == nil)
            // Foundation's idiom: the looked-up format, filled by localizedStringWithFormat.
            let format = NSLocalizedString("%lld rockets", tableName: "Plurals", comment: "")
            #expect(String.localizedStringWithFormat(format, 1) == "1 rocket")
            #expect(String(format: format, 4) == "4 rockets")
        }
    }

    @Test func pluralRulesOfOtherLanguages() {
        install {
            let russian = Locale(identifier: "ru")
            func ru(_ n: Int) -> String? { Bundle.main._localizedFormat(forKey: "%lld rockets", table: "Plurals", arguments: [n], locale: russian) }
            #expect(ru(21) == "21 rocket")      // one: ends in 1, not 11
            #expect(ru(22) == "22 ракеты")      // few
            #expect(ru(25) == "25 ракет")       // many
            #expect(ru(11) == "11 ракет")
            let arabic = Locale(identifier: "ar")
            #expect(Bundle.main._localizedFormat(forKey: "%@ flew %lld times", table: "Plurals", arguments: ["Ada", 2], locale: arabic) == "twice for Ada")
            #expect(Bundle.main._localizedFormat(forKey: "%@ flew %lld times", table: "Plurals", arguments: ["Ada", 2]) == "2 times for Ada")
        }
    }

    /// CLDR's operands v, f and t of a fraction past the digits a double's text shows plainly:
    /// a small one written with an exponent ("1e-07") keeps its digits after the point, and a
    /// fraction longer than an `Int` holds keeps its last digits (Jan 2, 2027).
    @Test func pluralOperandsOfSmallAndLongFractions() {
        #expect(_PluralRules.fractional(0.0000001).fraction == "0000001")
        #expect(_PluralRules.fractional(0.000025).fraction == "000025")
        #expect(_PluralRules.fractional(-1.5).fraction == "5")
        #expect(_PluralRules.fractional(0.0001).fraction == "0001")
        #expect(_PluralRules.fractional(2.0).fraction == "")
        #expect(_PluralRules.fractional(1e20).fraction == "")
        // Danish and Icelandic read t: 0.0000001 has t 1 ("one"), where dropping the digits made it 0.
        #expect(_PluralRules.category(of: _PluralRules.fractional(0.0000001), language: "da") == "one")
        #expect(_PluralRules.category(of: _PluralRules.fractional(0.0000001), language: "is") == "one")
        #expect(_PluralRules.category(of: _PluralRules.fractional(0.00000011), language: "is") == "other")
        // Croatian reads f's last digits: 0.0000021 ends in 21 ("one"), 0.0000023 in 23 ("few").
        #expect(_PluralRules.category(of: _PluralRules.fractional(0.0000021), language: "hr") == "one")
        #expect(_PluralRules.category(of: _PluralRules.fractional(0.0000023), language: "hr") == "few")
        // Twenty-two visible digits, more than an Int holds.
        let long = _PluralNumber(0.5, fraction: "5000000000000000000001")
        #expect(_PluralRules.category(of: long, language: "hr") == "one")
        #expect(_PluralRules.category(of: long, language: "da") == "one")
        #expect(_PluralRules.category(of: _PluralNumber(1.5, fraction: "5000000000000000000000"), language: "is") == "other")
        #expect(_PluralRules.category(of: _PluralRules.fractional(0.0000001), language: "en") == "other")
        #expect(_PluralRules.category(of: _PluralRules.number(1) ?? _PluralNumber(0), language: "en") == "one")
    }

    @Test func catalogEntriesVariationsAndSubstitutions() {
        install {
            let bundle = Bundle.main
            #expect(bundle.localizedString(forKey: "title", value: nil, table: "Catalog") == "Launch day")
            #expect(bundle._localizedFormat(forKey: "%lld boosters", table: "Catalog", arguments: [1]) == "1 booster")
            #expect(bundle._localizedFormat(forKey: "%lld boosters", table: "Catalog", arguments: [3]) == "3 boosters")
            #expect(bundle.localizedString(forKey: "Tap here", value: nil, table: "Catalog") == "Tap here")
            #expect(bundle._localizedFormat(forKey: "%@ has %lld crew", table: "Catalog", arguments: ["Ada", 1]) == "Ada has 1 astronaut")
            #expect(bundle._localizedFormat(forKey: "%@ has %lld crew", table: "Catalog", arguments: ["Ada", 4]) == "Ada has 4 astronauts")
            #expect(String(localized: "\(1) boosters", table: "Catalog") == "1 booster")
            #expect(String(localized: "\("Ada") has \(2) crew", table: "Catalog") == "Ada has 2 astronauts")
            #expect(String(localized: "\(5) missing", table: "Catalog") == "5 missing")
        }
    }

    @Test func textKeysAreLookedUpWithTheirValues() {
        install {
            #expect(Text("Hello").resolvedString == "Hi there")
            #expect(Text("\(3) launches").resolvedString == "3 launches so far")
            #expect(Text("\(1) rockets", tableName: "Plurals").resolvedString == "1 rocket")
            #expect(Text("\(0) rockets", tableName: "Plurals").resolvedString == "no rockets")
            #expect(Text("title", tableName: "Catalog").resolvedString == "Launch day")
            #expect(Text("\("Ada") has \(1) crew", tableName: "Catalog").resolvedString == "Ada has 1 astronaut")
            // No entry: the key with its values in the locale's format, as SwiftUI shows it.
            #expect(Text("\(1250) seats").resolvedString == String(format: "%lld", locale: .current, 1250) + " seats")
            #expect(Text("\(2.5) km").resolvedString == String(format: "%lf", locale: .current, 2.5) + " km")
            #expect(Text("\(7, specifier: "%03d") left").resolvedString == "007 left")
            #expect(Text("100% sure").resolvedString == "100% sure")
            #expect(Text("\(5)% done").resolvedString == "5% done")
            #expect(Text(verbatim: "Hello").resolvedString == "Hello")
        }
    }

    /// A key that interpolates texts is looked up too, each text placed where the entry puts
    /// it and keeping its own styling.
    @Test func keysWithTextsKeepThemWhereTheEntryPutsThem() {
        install {
            let bold = Text("Ada").bold()
            let greeting = Text("Hello \(bold)!")
            #expect(greeting.resolvedString == "Bonjour Ada !")
            #expect(greeting.parts().contains { $0.string == "Ada" && $0.modifiers.bold == true })
            #expect(greeting.parts().contains { $0.string == "Bonjour " && $0.modifiers.bold != true })
            #expect(Text("\(Text("tea")) and \(Text("cake"))").resolvedString == "cake et tea")
            #expect(Text("\(Text("Ada")) waits \(3) days").resolvedString == "Ada attend 3 jours")
            // No entry for the whole key: the literal with its texts (the inner key is looked up).
            #expect(Text("Say \(Text("Hello")) twice").resolvedString == "Say Hi there twice")
        }
    }
}
#endif
