// The ISO lists `Locale.isoLanguageCodes` and `Locale.isoRegionCodes` answer on wasm
// (WebFoundationFormats' LocaleCodes.swift): ICU's makeup, two-letter codes where ISO 639-1 has
// them and three-letter codes for the other languages; and on macOS, held to Foundation's lists
// with a LOCALEPROBE line for each code one list has and the other doesn't.
import Testing
import Foundation
@testable import WebFoundationFormats

@Suite struct ISOCodesTests {
    @Test func languagesAreTwoLettersWhereISO6391HasThemAndThreeOtherwise() {
        let languages = _ISOCodes.languages
        #expect(languages.count == 601)
        #expect(Set(languages).count == languages.count)
        #expect(languages == languages.sorted())
        let wellFormed = languages.allSatisfy { code in (code.count == 2 || code.count == 3) && code.allSatisfy { $0.isASCII && $0.isLowercase } }
        #expect(wellFormed)
        let twoLetter = languages.filter { $0.count == 2 }.count
        #expect(twoLetter == 182)
        // Languages with no two-letter code, by their three-letter ones.
        for code in ["haw", "fil", "yue", "ast", "chr", "gsw", "ckb", "mis", "mul", "und", "zxx"] { #expect(languages.contains(code), "\(code)") }
        // A language with a two-letter code isn't listed by its three-letter one as well.
        for code in ["eng", "fra", "deu", "zho", "jpn"] { #expect(!languages.contains(code), "\(code)") }
        #expect(languages.contains("en") && languages.contains("fr") && languages.contains("zh"))
    }

    @Test func regionsAreISO3166WithCLDRsAdditions() {
        let regions = _ISOCodes.regions
        #expect(regions.count == 254)
        #expect(Set(regions).count == regions.count)
        #expect(regions == regions.sorted())
        let wellFormed = regions.allSatisfy { code in code.count == 2 && code.allSatisfy { $0.isASCII && $0.isUppercase } }
        #expect(wellFormed)
        for code in ["US", "GB", "IC", "EA", "DG", "CQ", "XK"] { #expect(regions.contains(code), "\(code)") }
    }

    #if canImport(Darwin)
    /// Our lists against Foundation's: a LOCALEPROBE line for each difference. Foundation's lists
    /// follow the ICU the Mac ships, which gains and drops a few codes between versions, so a
    /// handful of differences is tolerated and printed; a different makeup (two-letter codes
    /// only, or every three-letter code) would be hundreds.
    @Test func listsMatchFoundation() {
        let theirLanguages = NSLocale.isoLanguageCodes
        let theirRegions = NSLocale.isoCountryCodes
        var differences: [String] = []
        let ourLanguages = Set(_ISOCodes.languages), foundationLanguages = Set(theirLanguages)
        for code in ourLanguages.subtracting(foundationLanguages).sorted() { differences.append("language \(code) ours only") }
        for code in foundationLanguages.subtracting(ourLanguages).sorted() { differences.append("language \(code) Foundation only") }
        let ourRegions = Set(_ISOCodes.regions), foundationRegions = Set(theirRegions)
        for code in ourRegions.subtracting(foundationRegions).sorted() { differences.append("region \(code) ours only") }
        for code in foundationRegions.subtracting(ourRegions).sorted() { differences.append("region \(code) Foundation only") }
        // The typed lists, which Foundation may build otherwise (printed, not compared).
        let typedLanguages = Set(Locale.LanguageCode.isoLanguageCodes.map(\.identifier))
        let typedRegions = Locale.Region.isoRegions.map(\.identifier)
        print("LOCALEPROBE languages \(theirLanguages.count) regions \(theirRegions.count) typed languages differ by \(typedLanguages.symmetricDifference(foundationLanguages).count) typed regions \(typedRegions.count) not two letters \(typedRegions.filter { $0.count != 2 }.joined(separator: ","))")
        for difference in differences { print("LOCALEPROBE DIFF \(difference)") }
        #expect(differences.count < 12, "\(differences.count) differences")
    }
    #endif
}
