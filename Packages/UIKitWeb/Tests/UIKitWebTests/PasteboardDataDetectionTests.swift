// Data detection's iOS 15 kinds on the pasteboard (App/PasteboardDataDetection.swift): money
// amounts, flight and tracking numbers, postal addresses and calendar events, by our own rules,
// through DataDetection's matches and UIPasteboard.DetectedValues' key paths.
import Testing
import Foundation
import UIKit
@testable import UIKitWebCore

@Suite @MainActor struct PasteboardDataDetectionTests {
    @Test func moneyAmountsWithSymbolsAndCodes() {
        let found = DataDetectionRules.moneyAmounts(in: "Lunch was $12.50, the room €1.234,56 and 20 CHF, plus US$5 and 3,000 JPY")
        #expect(found.map(\.matchedString) == ["$12.50", "€1.234,56", "20 CHF", "US$5", "3,000 JPY"])
        #expect(found.map(\.amount) == [12.5, 1234.56, 20, 5, 3000])
        #expect(found.map(\.currency) == ["USD", "EUR", "CHF", "USD", "JPY"])
        #expect(DataDetectionRules.moneyAmounts(in: "room 12 at 5").isEmpty)
    }

    @Test func flightNumbersNeedAKnownAirline() {
        let found = DataDetectionRules.flightNumbers(in: "I'm on UA 123 then BA2490; not XX 12 or UA12345")
        #expect(found.map(\.matchedString) == ["UA 123", "BA2490"])
        #expect(found.map(\.airline) == ["United Airlines", "British Airways"])
        #expect(found.map(\.flightNumber) == ["123", "2490"])
    }

    @Test func trackingNumbersByCarrier() {
        let found = DataDetectionRules.trackingNumbers(in: "UPS 1Z999AA10123456784, USPS 9400 1000 0000 0000 0000 00 and FedEx 123456789012")
        #expect(found.map(\.carrier) == ["UPS", "USPS", "FedEx"])
        #expect(found.map(\.trackingNumber) == ["1Z999AA10123456784", "9400100000000000000000", "123456789012"])
        #expect(found[1].matchedString == "9400 1000 0000 0000 0000 00")
        // Twelve digits are a FedEx number only when the text names FedEx.
        #expect(DataDetectionRules.trackingNumbers(in: "order 123456789012").isEmpty)
    }

    @Test func postalAddressesAndTheirParts() {
        let found = DataDetectionRules.postalAddresses(in: "Ship to 1 Infinite Loop, Cupertino, CA 95014, USA please, or 350 5th Ave.")
        #expect(found.count == 2)
        #expect(found.first?.matchedString == "1 Infinite Loop, Cupertino, CA 95014, USA")
        #expect(found.first?.street == "1 Infinite Loop" && found.first?.city == "Cupertino")
        #expect(found.first?.state == "CA" && found.first?.postalCode == "95014" && found.first?.country == "USA")
        #expect(found.last?.street == "350 5th Ave" && found.last?.city == nil)
        #expect(DataDetectionRules.postalAddresses(in: "I have 3 Big Dogs").isEmpty)
    }

    @Test func calendarEventsFromDatesAndTimes() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        // Saturday, January 2, 2027, 10 AM.
        let now = try #require(calendar.date(from: DateComponents(year: 2027, month: 1, day: 2, hour: 10)))
        func parts(_ date: Date?) -> [Int] {
            guard let date else { return [] }
            let c = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            return [c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0]
        }
        let lunch = DataDetectionRules.calendarEvents(in: "Lunch January 5 at 12:30 pm?", now: now)
        #expect(lunch.map(\.matchedString) == ["January 5 at 12:30 pm"])
        #expect(parts(lunch.first?.startDate) == [2027, 1, 5, 12, 30])
        #expect(lunch.first?.isAllDay == false && lunch.first?.startTimeZone == TimeZone.current && lunch.first?.endDate == nil)

        let party = DataDetectionRules.calendarEvents(in: "the party on 2027-03-14 from 7pm to 10pm", now: now)
        #expect(parts(party.first?.startDate) == [2027, 3, 14, 19, 0])
        #expect(parts(party.first?.endDate) == [2027, 3, 14, 22, 0])

        // Without a year: the next such day. Without a time: all day.
        let days = DataDetectionRules.calendarEvents(in: "Dec 24, then Jan 1, tomorrow at 9am and Friday", now: now)
        #expect(days.map(\.matchedString) == ["Dec 24", "Jan 1", "tomorrow at 9am", "Friday"])
        #expect(parts(days[0].startDate) == [2027, 12, 24, 0, 0] && days[0].isAllDay)
        #expect(parts(days[1].startDate) == [2028, 1, 1, 0, 0])
        #expect(parts(days[2].startDate) == [2027, 1, 3, 9, 0] && !days[2].isAllDay)
        #expect(parts(days[3].startDate) == [2027, 1, 8, 0, 0])

        let trip = DataDetectionRules.calendarEvents(in: "away January 5 to January 7", now: now)
        #expect(trip.count == 1)
        #expect(parts(trip.first?.endDate) == [2027, 1, 7, 0, 0] && trip.first?.isAllDay == true)
        #expect(DataDetectionRules.calendarEvents(in: "I may bring 5 apples", now: now).isEmpty)
    }

    @Test func keyPathsGiveTheMatches() async throws {
        let board = UIPasteboard.withUniqueName()
        board.string = "Flight UA 123, $40, mail ana@example.org"
        let values = try await board.detectedValues(for: [\.flightNumbers, \.moneyAmounts, \.emailAddresses, \.links])
        #expect(values.patterns == [\.flightNumbers, \.moneyAmounts, \.emailAddresses])
        #expect(values.flightNumbers.first?.airline == "United Airlines")
        #expect(values.moneyAmounts.first?.amount == 40 && values.moneyAmounts.first?.currency == "USD")
        #expect(values.emailAddresses.map(\.emailAddress) == ["ana@example.org"])
        #expect(values.links.isEmpty)
        let found = try await board.detectedPatterns(for: [\.flightNumbers, \.phoneNumbers])
        #expect(found == [\.flightNumbers])

        board.strings = ["swift.org", "42"]
        let items = try await board.detectedValues(for: [\.probableWebURL, \.number, \.links], inItemSet: nil)
        #expect(items.count == 2)
        #expect(items[0].probableWebURL == "swift.org" && items[0].links.first?.url.absoluteString == "http://swift.org")
        #expect(items[1].number == 42 && items[1].probableWebURL.isEmpty)
    }

    @Test func thePatternKeyedFormReportsAsUIKitDocuments() async throws {
        let board = UIPasteboard.withUniqueName()
        board.string = "UA 123 with 1Z999AA10123456784 for €30"
        let values = try await board.detectedValues(for: [.flightNumber, .shipmentTrackingNumber, .moneyAmount])
        #expect(values[.flightNumber] as? [String] == ["UA 123"])
        #expect(values[.shipmentTrackingNumber] as? [String] == ["1Z999AA10123456784"])
        #expect((values[.moneyAmount] as? [DDMatchMoneyAmount])?.first?.amount == 30)
    }
}
