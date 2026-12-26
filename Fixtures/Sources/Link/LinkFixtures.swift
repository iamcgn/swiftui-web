// Link fixtures: a titled link, a link with a custom label, links in a stack next to text
// (colour and spacing) and a disabled link.
import SwiftUI
import FixtureKit

public enum LinkFixtures {
    public static let basic = Fixture("link/basic", size: CGSize(width: 320, height: 200)) {
        VStack(spacing: 12) {
            Link("Apple", destination: URL(string: "https://www.apple.com")!).probe("titled")
            Link(destination: URL(string: "https://www.apple.com")!) { Label("Open site", image: "icon").probe("customLabel") }.probe("custom")
            HStack(spacing: 8) {
                Text("Visit").probe("text")
                Link("the site", destination: URL(string: "https://www.apple.com")!).probe("inline")
            }
            .probe("row")
            Link("Disabled", destination: URL(string: "https://www.apple.com")!).disabled(true).probe("disabled")
            Link("Large", destination: URL(string: "https://www.apple.com")!).font(.title).probe("large")
        }
        .probe("stack")
    }

    /// Links in dark mode: enabled and disabled, a title and a label with a symbol, beside a
    /// secondary text for the disabled colour.
    @MainActor static func darkSamples(label: String = "Site") -> some View {
        let url = URL(string: "https://example.com")!
        return VStack(spacing: 12) {
            Link("Hello", destination: url).probe("title")
            Link(destination: url) { Label(label, systemImage: "globe") }.probe("label")
            Link("Disabled", destination: url).disabled(true).probe("disabled")
            Link(destination: url) { Label(label, systemImage: "globe") }.disabled(true).probe("disabledLabel")
            Link("Hello", destination: url).font(.title).disabled(true).probe("disabledLarge")
            Text("Apple").foregroundStyle(.secondary).probe("secondary")
        }
        .padding()
        .probe("stack")
    }

    public static let dark = Fixture("dark/link", size: CGSize(width: 320, height: 260)) { darkSamples(label: "Open site") }.colorScheme(.dark)
    public static let iOSDark = Fixture("ios/dark/link", size: CGSize(width: 320, height: 300)) { darkSamples() }
        .platform(.iOS).colorScheme(.dark)
    /// The same in light mode on iOS, for the disabled label and the large disabled title.
    public static let iOSDisabled = Fixture("ios/link/disabled", size: CGSize(width: 320, height: 300)) { darkSamples() }
        .platform(.iOS)

    public static let all: [Fixture] = [basic, dark, iOSDark, iOSDisabled]
}
