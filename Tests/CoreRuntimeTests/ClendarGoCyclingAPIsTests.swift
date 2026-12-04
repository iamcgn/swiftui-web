// The SwiftUI and Charts forms Clendar and Go Cycling call: the iOS 14 group box with its label
// given first, the read-only `isFocused` environment value, and an axis title placed by an
// annotation position.
import Testing
import SwiftUI
import SwiftUIWebCore
import Charts

#if !os(WASI)
@Suite @MainActor struct ClendarGoCyclingAPIsTests {
    /// Clendar's event rows: `GroupBox(label: Text(...), content: { ... })`.
    @Test func aGroupBoxTakesItsLabelFirst() {
        let box = GroupBox(label: Text("All day"), content: { Text("Standup") })
        #expect(box.label == Text("All day") && box.content == Text("Standup"))
        let current = GroupBox(content: { Text("Body") }, label: { Text("Title") })
        #expect(current.label == Text("Title"))
    }

    /// Clendar's widget rows read `@Environment(\.isFocused)`; nothing focusable is focused.
    @Test func isFocusedReadsFalseByDefault() {
        #expect(EnvironmentValues().isFocused == false)
    }

    /// Go Cycling titles its y axis `.chartYAxisLabel(units, position: .topLeading)`.
    @Test func axisTitlesTakeAnAnnotationPosition() {
        let position: AnnotationPosition = .topLeading
        _ = Text("Speed").chartYAxisLabel("km/h", position: position)
        _ = Text("Rides").chartXAxisLabel(position: .bottomTrailing) { Text("Date") }
        #expect(position != .automatic)
    }
}
#endif
