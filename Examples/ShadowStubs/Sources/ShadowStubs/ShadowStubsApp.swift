// One view that, on appear, calls each page-only stub of Packages/Shadows once and shows one line
// per call: the stub's real answer and whether it wrote its console warning ("warned"), so the
// page text proves both (Playwright/shadow-stubs-probe.mjs). "Run again" calls them all a second
// time: the answers stay the same and no stub warns again.
import SwiftUI

@main
struct ShadowStubsApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    @StateObject private var checks = StubChecks()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Shadow stubs")
                .font(.title)
            ForEach(checks.lines, id: \.self) { line in
                Text(line)
            }
            Button("Run again") { checks.run() }
        }
        .padding()
        .onAppear {
            if checks.runs == 0 { checks.run() }
        }
    }
}
