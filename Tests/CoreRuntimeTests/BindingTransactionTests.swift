// A binding's transaction reaches the update its write causes, as in SwiftUI: a control writing
// through `$flag.animation(_:)` or `$flag.transaction(_:)` animates the change, whether the
// binding comes from `@State`, an `@Observable` model through `@Bindable` or an
// `ObservableObject` through `@ObservedObject`; a plain binding's write snaps.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import WebCombine

#if !os(WASI)
@Suite @MainActor struct BindingTransactionTests {
    @Observable final class Model: @unchecked Sendable {
        var expanded = false
    }

    final class Legacy: ObservableObject {
        @Published var expanded = false
    }

    static let red = "#FF383C"

    /// A box whose width follows `expanded` (100 → 200) above a label-less toggle bound to it.
    struct Panel: View {
        let expanded: Bool
        let isOn: Binding<Bool>
        var body: some View {
            VStack(spacing: 8) {
                Color.red.frame(width: expanded ? 200 : 100, height: 40)._probe("box")
                Toggle("Expanded", isOn: isOn).labelsHidden()._probe("toggle")
            }
        }
    }

    struct StatePanel: View {
        let animated: Bool
        @State private var expanded = false
        var body: some View {
            Panel(expanded: expanded, isOn: animated ? $expanded.animation(.linear(duration: 1)) : $expanded)
        }
    }

    struct TransactionPanel: View {
        @State private var expanded = false
        var body: some View {
            Panel(expanded: expanded, isOn: $expanded.transaction(Transaction(animation: .linear(duration: 1))))
        }
    }

    /// The toggle writes through an element of an animated collection binding.
    struct ElementPanel: View {
        @State private var flags = [false]
        var body: some View {
            Panel(expanded: flags[0], isOn: $flags.animation(.linear(duration: 1))[0])
        }
    }

    struct BindablePanel: View {
        @Bindable var model: Model
        var body: some View {
            Panel(expanded: model.expanded, isOn: $model.expanded.animation(.linear(duration: 1)))
        }
    }

    struct ObservedPanel: View {
        @ObservedObject var model: Legacy
        var body: some View {
            Panel(expanded: model.expanded, isOn: $model.expanded.animation(.linear(duration: 1)))
        }
    }

    private func runtime<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 200))
        return runtime
    }

    private func tapToggle(_ r: Runtime) {
        guard let frame = r.probeFrames["toggle"] else { Issue.record("no toggle"); return }
        let point = CGPoint(x: frame.midX, y: frame.midY)
        r.pointerDown(at: point)
        r.pointerUp(at: point)
        r.layout(in: CGSize(width: 320, height: 200))
    }

    /// The painted width of the red box.
    private func paintedWidth(_ r: Runtime) -> Double? {
        for command in r.render(scale: 2).commands.map(\.description) where command.hasPrefix("fillRect(") && command.hasSuffix(Self.red) {
            let numbers = command.dropFirst("fillRect(".count).prefix { $0 != ")" }.split(separator: ",")
            if numbers.count == 4 { return Double(numbers[2].trimmingCharacters(in: .whitespaces)) }
        }
        return nil
    }

    /// Taps the toggle and checks the box's width tweens from 100 to 200 over one second.
    private func expectAnimatedExpansion(_ r: Runtime) {
        #expect(paintedWidth(r) == 100)
        tapToggle(r)
        #expect(r.probeFrames["box"]?.width == 200)
        #expect(r.isAnimating)
        #expect(paintedWidth(r) == 100)
        r.advanceAnimations(elapsed: 0.5)
        #expect(paintedWidth(r) == 150)
        r.advanceAnimations(elapsed: 0.5)
        #expect(paintedWidth(r) == 200)
        #expect(!r.isAnimating)
    }

    @Test func anAnimatedStateBindingAnimatesTheToggleChange() {
        expectAnimatedExpansion(runtime(StatePanel(animated: true)))
    }

    @Test func aBindingTransactionAnimatesTheToggleChange() {
        expectAnimatedExpansion(runtime(TransactionPanel()))
    }

    @Test func anElementOfAnAnimatedCollectionBindingAnimates() {
        expectAnimatedExpansion(runtime(ElementPanel()))
        let flags = Binding.constant([false, true]).animation(.linear(duration: 1))
        let element = flags[1]
        #expect(element.transaction.animation != nil)
    }

    @Test func anAnimatedBindableModelBindingAnimates() {
        expectAnimatedExpansion(runtime(BindablePanel(model: Model())))
    }

    @Test func anAnimatedObservedObjectBindingAnimates() {
        expectAnimatedExpansion(runtime(ObservedPanel(model: Legacy())))
    }

    @Test func aPlainBindingWriteSnaps() {
        let r = runtime(StatePanel(animated: false))
        tapToggle(r)
        #expect(r.probeFrames["box"]?.width == 200)
        #expect(!r.isAnimating)
        #expect(paintedWidth(r) == 200)
    }

    /// A plain binding written inside `withAnimation` still takes the current transaction.
    @Test func aPlainBindingWriteTakesTheCurrentTransaction() {
        let model = Model()
        let r = runtime(BindablePanel(model: model))
        let binding = Bindable(model).expanded
        withAnimation(.linear(duration: 1)) { binding.wrappedValue = true }
        r.layout(in: CGSize(width: 320, height: 200))
        #expect(r.isAnimating)
        #expect(paintedWidth(r) == 100)
    }
}
#endif
