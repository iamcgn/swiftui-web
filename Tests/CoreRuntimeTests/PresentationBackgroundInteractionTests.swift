// presentationBackgroundInteraction: enabled, a press beside an iOS medium sheet reaches the
// button behind it and the sheet stays, undimmed; automatic, the press is the sheet's; up
// through a detent, the medium sheet passes presses while the large one would not. A popover
// tip with tipBackgroundInteraction(.enabled) stays when the view behind it is pressed.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct PresentationBackgroundInteractionTests {
    @Observable final class Model: @unchecked Sendable { var taps = 0 }

    struct Presenter: View {
        let model: Model
        let interaction: PresentationBackgroundInteraction?
        var body: some View {
            VStack {
                Button("Behind") { model.taps += 1 }.buttonStyle(.plain)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .sheet(isPresented: .constant(true)) {
                Group {
                    if let interaction {
                        Text("Sheet").presentationDetents([.medium]).presentationBackgroundInteraction(interaction)
                    } else {
                        Text("Sheet").presentationDetents([.medium])
                    }
                }
            }
        }
    }

    private func runtime(_ interaction: PresentationBackgroundInteraction?, model: Model) -> Runtime {
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let r = Runtime(environment: environment)
        r.textEngine = MetricsTextEngine()
        r.mount(Presenter(model: model, interaction: interaction))
        r.layout(in: CGSize(width: 375, height: 667))
        r.layout(in: CGSize(width: 375, height: 667))
        return r
    }

    private func pressBehind(_ r: Runtime) {
        guard let button = r.semanticsTree().first(where: { $0.label == "Behind" }) else { return }
        let point = CGPoint(x: button.frame.midX, y: button.frame.midY)
        r.pointerDown(at: point)
        r.pointerUp(at: point)
        r.layout(in: CGSize(width: 375, height: 667))
    }

    @Test func anEnabledSheetPassesPressesBehindIt() {
        let model = Model()
        let r = runtime(.enabled, model: model)
        #expect(r.presentations.count == 1)
        #expect(r.presentations.first?.passesPressesBehind == true)
        pressBehind(r)
        #expect(model.taps == 1)
        #expect(r.presentations.count == 1)
    }

    @Test func theAutomaticSheetTakesThePress() {
        let model = Model()
        let r = runtime(nil, model: model)
        #expect(r.presentations.first?.passesPressesBehind == false)
        pressBehind(r)
        #expect(model.taps == 0)
    }

    @Test func upThroughADetentFollowsWhereTheSheetRests() {
        let model = Model()
        // Each runtime is kept while its sheet is asked: a presentation reads its runtime's size.
        let medium = runtime(.enabled(upThrough: .medium), model: model)
        let short = runtime(.enabled(upThrough: .height(100)), model: model)
        let disabled = runtime(.disabled, model: model)
        withExtendedLifetime((medium, short, disabled)) {
            #expect(medium.presentations.first?.passesPressesBehind == true)
            #expect(short.presentations.first?.passesPressesBehind == false)
            #expect(disabled.presentations.first?.passesPressesBehind == false)
        }
    }
}
#endif
