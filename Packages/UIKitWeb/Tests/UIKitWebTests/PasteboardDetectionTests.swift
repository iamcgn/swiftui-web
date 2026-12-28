// Pattern detection on the pasteboard (App/PasteboardDetection.swift): probable web URLs and
// searches, numbers, links, email addresses and phone numbers, found in each item's text.
import Testing
import Foundation
import UIKit
@testable import UIKitWebCore

@Suite @MainActor struct PasteboardDetectionTests {
    private let all: Set<UIPasteboard.DetectionPattern> = [.probableWebURL, .probableWebSearch, .number, .link, .emailAddress, .phoneNumber, .postalAddress]

    private func patterns(_ text: String) -> Set<UIPasteboard.DetectionPattern> {
        let board = UIPasteboard.withUniqueName()
        board.string = text
        var found: Set<UIPasteboard.DetectionPattern> = []
        board.detectPatterns(for: all) { result in
            if case .success(let patterns) = result { found = patterns }
        }
        return found
    }

    @Test func addressesAndSearchesAreToldApart() {
        #expect(patterns("https://example.com/a?b=1") == [.probableWebURL, .link])
        #expect(patterns("  swift.org  ") == [.probableWebURL, .link])
        #expect(patterns("best pizza near me") == [.probableWebSearch])
        #expect(patterns("not.a.d0main") == [.probableWebSearch])
        #expect(patterns("") == [])
    }

    @Test func numbersEmailsAndPhoneNumbersAreFound() {
        #expect(patterns("42.5") == [.probableWebSearch, .number])
        #expect(patterns("write to ana@example.org today") == [.probableWebSearch, .emailAddress])
        #expect(patterns("call (312) 555-0100 now") == [.probableWebSearch, .phoneNumber])
        #expect(patterns("see https://swift.org, then rest") == [.probableWebSearch, .link])
        // Too few digits for a phone number, and a year is not one.
        #expect(!patterns("room 4512 in 2026").contains(.phoneNumber))
    }

    @Test func valuesComeWithThePatterns() async throws {
        let board = UIPasteboard.withUniqueName()
        board.string = "mail ana@example.org or +1 312 555 0100 about swift.org"
        let values = try await board.detectedValues(for: all)
        #expect(values[.emailAddress] as? [String] == ["ana@example.org"])
        #expect(values[.phoneNumber] as? [String] == ["+1 312 555 0100"])
        #expect((values[.link] as? URL)?.absoluteString == "http://swift.org")
        #expect(values[.probableWebSearch] as? String == "mail ana@example.org or +1 312 555 0100 about swift.org")
        #expect(values[.probableWebURL] == nil && values[.postalAddress] == nil)
        board.string = "12"
        let number = try await board.detectedValues(for: [.number])
        #expect((number[.number] as? NSNumber)?.doubleValue == 12)
    }

    /// Every email address and phone number is kept, in order (issue 1296).
    @Test func emailsAndPhoneNumbersComeAsArraysOfEveryMatch() async throws {
        let board = UIPasteboard.withUniqueName()
        board.string = "First: alice@example.invalid; second: bob@example.invalid"
        let emails = try await board.detectedValues(for: [.emailAddress])
        #expect(emails[.emailAddress] as? [String] == ["alice@example.invalid", "bob@example.invalid"])
        board.string = "Call (202) 555-0100 or 312.555.0199"
        let phones = try await board.detectedValues(for: [.phoneNumber])
        #expect(phones[.phoneNumber] as? [String] == ["(202) 555-0100", "312.555.0199"], "\(String(describing: phones[.phoneNumber]))")
        board.string = "nothing here"
        let none = try await board.detectedValues(for: [.emailAddress, .phoneNumber])
        #expect(none.isEmpty)
    }

    @Test func eachItemIsReadOnItsOwn() async throws {
        let board = UIPasteboard.withUniqueName()
        board.strings = ["example.com", "hello there", "7"]
        let found = try await board.detectedPatterns(for: [.probableWebURL, .number], inItemSet: nil)
        #expect(found == [[.probableWebURL], [], [.number]])
        let some = try await board.detectedPatterns(for: [.probableWebURL], inItemSet: IndexSet([0, 2]))
        #expect(some == [[.probableWebURL], []])
        board.url = URL(string: "https://swift.org/blog")
        #expect(try await board.detectedPatterns(for: [.probableWebURL]) == [.probableWebURL])
    }
}
