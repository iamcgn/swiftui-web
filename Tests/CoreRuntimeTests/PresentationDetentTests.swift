// PresentationDetent is a struct, as in SwiftUI (CriticalMaps imports
// `struct SwiftUI.PresentationDetent`), with custom detents told apart by their type.
import Testing
import struct SwiftUI.PresentationDetent
import SwiftUI
import SwiftUIWebCore

@Suite struct PresentationDetentTests {
    struct Third: CustomPresentationDetent {
        static func height(in context: Context) -> CGFloat? { context.maxDetentValue / 3 }
    }
    struct Compact: CustomPresentationDetent {
        static func height(in context: Context) -> CGFloat? { context.isEnabled ? 120 : nil }
    }

    @Test func detentsAreValuesFromStaticMembers() {
        let set: Set<PresentationDetent> = [.medium, .large, .fraction(0.25), .height(200), .custom(Third.self)]
        #expect(set.count == 5)
        #expect(set.contains(.medium) && set.contains(.large))
        #expect(PresentationDetent.fraction(0.25) == .fraction(0.25))
        #expect(PresentationDetent.fraction(0.25) != .fraction(0.5))
        #expect(PresentationDetent.height(200) != .fraction(200))
        #expect(PresentationDetent.custom(Third.self) == .custom(Third.self))
        #expect(PresentationDetent.custom(Third.self) != .custom(Compact.self))
    }

    @Test func customDetentsReadTheirContext() {
        var environment = EnvironmentValues()
        let context = PresentationDetent.Context(maxDetentValue: 600, environment: environment)
        #expect(Third.height(in: context) == 200)
        #expect(Compact.height(in: context) == 120)
        environment.isEnabled = false
        #expect(Compact.height(in: PresentationDetent.Context(maxDetentValue: 600, environment: environment)) == nil)
    }
}
