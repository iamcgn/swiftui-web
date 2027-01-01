// sensoryFeedback buzzes the browser's motor (AVFAudioHost's vibrate hook) when its trigger
// changes, on a screen that has one, and nothing elsewhere.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import AVFAudioHost

#if !os(WASI)
@Suite(.serialized) @MainActor struct SensoryFeedbackTests {
    @Observable final class Model: @unchecked Sendable {
        var count = 0
    }

    struct Counter: View {
        let model: Model
        var body: some View {
            Text("Count \(model.count)")
                .sensoryFeedback(.success, trigger: model.count)
                .sensoryFeedback(.impact(weight: .heavy), trigger: model.count) { _, newValue in newValue > 1 }
                .sensoryFeedback(trigger: model.count) { oldValue, newValue in newValue > oldValue ? .increase : .decrease }
        }
    }

    final class Motor: @unchecked Sendable {
        var buzzes: [[Int]] = []
        var present = true
    }

    @Test func eachFeedbackHasItsPattern() {
        let success: [Int] = SensoryFeedback.success._vibrationPattern
        #expect(success == [20, 80, 26])
        let warning: [Int] = SensoryFeedback.warning._vibrationPattern
        #expect(warning == [26, 100, 20])
        let error: [Int] = SensoryFeedback.error._vibrationPattern
        #expect(error == [24, 60, 24, 60, 30])
        let heavy: [Int] = SensoryFeedback.impact(weight: .heavy)._vibrationPattern
        #expect(heavy == [30])
        let light: [Int] = SensoryFeedback.impact(weight: .light, intensity: 0.5)._vibrationPattern
        #expect(light == [14])
        let selection: [Int] = SensoryFeedback.selection._vibrationPattern
        #expect(selection == [14])
    }

    @Test func aChangedTriggerBuzzesWhereThereIsAMotor() {
        let motor = Motor()
        _AVAudioHost.vibrate = { motor.buzzes.append($0) }
        _AVAudioHost.canVibrate = { motor.present }
        defer { _AVAudioHost.vibrate = nil; _AVAudioHost.canVibrate = nil }
        let model = Model()
        let r = Runtime()
        r.textEngine = MetricsTextEngine()
        r.mount(Counter(model: model))
        let size = CGSize(width: 200, height: 100)
        r.layout(in: size)
        #expect(motor.buzzes.isEmpty)
        model.count = 1
        r.layout(in: size)
        #expect(motor.buzzes.count == 2 && motor.buzzes.contains([20, 80, 26]) && motor.buzzes.contains([14]))
        model.count = 2
        r.layout(in: size)
        #expect(motor.buzzes.count == 5 && motor.buzzes.contains([30]))
        // A desktop browser has no motor: nothing buzzes.
        motor.present = false
        model.count = 0
        r.layout(in: size)
        #expect(motor.buzzes.count == 5)
    }
}
#endif
