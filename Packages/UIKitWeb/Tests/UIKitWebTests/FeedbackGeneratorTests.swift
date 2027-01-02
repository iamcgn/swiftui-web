// UIKit's feedback generators buzz the host's motor (`UIFeedbackGenerator._vibrate`, the
// browser's navigator.vibrate): one tap for an impact or a selection, growing with the style
// and intensity, two for success and warning, three for error.
import Testing
import UIKitWebCore

@Suite(.serialized) @MainActor struct FeedbackGeneratorTests {
    final class Motor: @unchecked Sendable {
        var buzzes: [[Int]] = []
    }

    @Test func eachFeedbackBuzzesItsPattern() {
        let motor = Motor()
        UIFeedbackGenerator._vibrate = { motor.buzzes.append($0) }
        defer { UIFeedbackGenerator._vibrate = nil }
        let light = UIImpactFeedbackGenerator(style: .light)
        light.prepare()
        light.impactOccurred()
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        UIImpactFeedbackGenerator().impactOccurred(intensity: 0.5)
        UISelectionFeedbackGenerator().selectionChanged()
        let notifications = UINotificationFeedbackGenerator()
        notifications.notificationOccurred(.success)
        notifications.notificationOccurred(.warning)
        notifications.notificationOccurred(.error)
        let expected: [[Int]] = [[18], [30], [17], [14], [20, 80, 26], [26, 100, 20], [24, 60, 24, 60, 30]]
        #expect(motor.buzzes == expected)
    }
}
