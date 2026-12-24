// A NavigationLink with no NavigationStack or NavigationSplitView above it has nowhere to push:
// SwiftUI disables it (measured on the iPhone SE simulator, iOS 26.0 and 27.0, and on macOS 27).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

@Suite @MainActor struct StacklessNavigationLinkTests {
    private func runtime(_ profile: PlatformProfile, _ view: some View) -> Runtime {
        var environment = EnvironmentValues()
        environment.platformProfile = profile
        let runtime = Runtime(environment: environment)
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 400))
        return runtime
    }

    private struct EnabledReader: View {
        @Environment(\.isEnabled) private var isEnabled
        let log: Log
        var body: some View {
            let _ = log.enabled = isEnabled
            Text("Label")
        }
    }

    private final class Log { var enabled: Bool? }

    @Test(arguments: [PlatformProfile.iOS, .macOS])
    func aLinkOutsideAStackIsADisabledButton(profile: PlatformProfile) {
        let outside = Log(), inside = Log()
        _ = runtime(profile, NavigationLink(destination: Text("Pushed")) { EnabledReader(log: outside) })
        #expect(outside.enabled == false)
        _ = runtime(profile, NavigationStack { NavigationLink(destination: Text("Pushed")) { EnabledReader(log: inside) } })
        #expect(inside.enabled == true)
    }

    @Test func aValueLinkOutsideAStackIsDisabledToo() {
        let log = Log()
        _ = runtime(.iOS, NavigationLink(value: 1) { EnabledReader(log: log) })
        #expect(log.enabled == false)
    }

    /// The label's opacity (a group's, or folded into the text's colour) and the chevron strokes' alphas.
    private func rowLooks(_ runtime: Runtime) -> (opacities: [Double], chevrons: [Double]) {
        var opacities: [Double] = [], chevrons: [Double] = []
        for command in runtime.render(scale: 2).commands {
            switch command {
            case .beginGroup(let opacity): opacities.append(opacity)
            case .fillRect(_, let color) where color.red == 1 && color.blue == 1 && color.green == 0: opacities.append((color.alpha * 100).rounded() / 100)
            case .strokePath(_, _, let color): chevrons.append((color.alpha * 100).rounded() / 100)
            default: break
            }
        }
        return (opacities, chevrons)
    }

    @Test func aListRowLinkOutsideAStackIsDimmedWithItsChevron() {
        let outside = rowLooks(runtime(.iOS, List { NavigationLink(destination: Text("Pushed")) { Color(red: 1, green: 0, blue: 1).frame(width: 20, height: 20) } }))
        #expect(outside.opacities.contains(0.5))
        #expect(outside.chevrons == [0.15])
        let inside = rowLooks(runtime(.iOS, NavigationStack { List { NavigationLink(destination: Text("Pushed")) { Text("Settings") } } }))
        #expect(!inside.opacities.contains(0.5))
        #expect(inside.chevrons.contains(0.3) && !inside.chevrons.contains(0.15))
    }
}
