import Foundation
import SwiftUI
import FixtureKit

public enum ButtonFixtures {
    public static let basic = Fixture("button/basic", size: CGSize(width: 300, height: 200)) {
        VStack(spacing: 12) {
            Button("OK") {}.probe("ok")
            Button("Increment") {}.probe("increment")
            Button(action: {}) { Text("Label").probe("labelText") }.probe("labelButton")
            HStack {
                Button("−") {}.probe("minus")
                Button("+") {}.probe("plus")
            }
            .probe("row")
        }
        .probe("stack")
    }

    public static let styles = Fixture("button/styles", size: CGSize(width: 300, height: 200)) {
        VStack(spacing: 12) {
            Button("Plain") {}.buttonStyle(.plain).probe("plain")
            Button("Bordered") {}.buttonStyle(.bordered).probe("bordered")
            Button("Borderless") {}.buttonStyle(.borderless).probe("borderless")
            Button("Prominent") {}.buttonStyle(.borderedProminent).probe("prominent")
            Button("Padded") {}.padding().probe("paddedOuter")
        }
    }

    /// Control sizes, roles and the disabled look (Docs/elements/Button.md); `ios/button/looks`
    /// carries the iOS ones.
    public static let looks = Fixture("button/looks", size: CGSize(width: 320, height: 300)) {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Button("Mini") {}.controlSize(.mini).probe("mini")
                Button("Small") {}.controlSize(.small).probe("small")
                Button("Regular") {}.probe("regular")
                Button("Large") {}.controlSize(.large).probe("large")
                Button("Extra") {}.controlSize(.extraLarge).probe("extraLarge")
            }
            .probe("sizesRow")
            HStack(spacing: 8) {
                Button("Delete", role: .destructive) {}.probe("destructiveBordered")
                Button("Delete", role: .destructive) {}.buttonStyle(.borderedProminent).probe("destructiveProminent")
                Button("Delete", role: .destructive) {}.buttonStyle(.borderless).probe("destructiveBorderless")
            }
            .probe("rolesRow")
            HStack(spacing: 8) {
                Button("Bordered") {}.disabled(true).probe("disabledBordered")
                Button("Prominent") {}.buttonStyle(.borderedProminent).disabled(true).probe("disabledProminent")
                Button("Plain") {}.buttonStyle(.plain).disabled(true).probe("disabledPlain")
            }
            .probe("disabledRow")
            Button("Large") {}.buttonStyle(.borderedProminent).controlSize(.large).probe("prominentLarge")
        }
        .probe("stack")
    }

    /// The styles without a filled bezel at rest (link, accessory bar), the accessory bar's action
    /// style and the borderless one by control size, disabled and tinted, and button toggles in
    /// every style (Docs/elements/Button.md "Link and accessory bar styles").
    @MainActor private static func kindSamples() -> some View {
        #if !os(iOS)   // macOS-only API (true on macOS, wasm and Linux); the iOS builds render only ios/ fixtures
        @ViewBuilder func row(_ name: String) -> some View {
            HStack(spacing: 8) {
                Button("Mini") {}.controlSize(.mini).probe("\(name)Mini")
                Button("Small") {}.controlSize(.small).probe("\(name)Small")
                Button("Regular") {}.probe("\(name)Regular")
                Button("Large") {}.controlSize(.large).probe("\(name)Large")
                Button("Plain") {}.disabled(true).probe("\(name)Disabled")
                Button("Tinted") {}.tint(.red).probe("\(name)Tinted")
                Button("Delete") {}.tint(.red).disabled(true).probe("\(name)TintedDisabled")
            }
        }
        @ViewBuilder func toggles(_ name: String) -> some View {
            Toggle("On", isOn: .constant(true)).probe("\(name)On")
            Toggle("Off", isOn: .constant(false)).probe("\(name)Off")
        }
        return VStack(alignment: .leading, spacing: 10) {
            row("link").buttonStyle(.link)
            row("bar").buttonStyle(.accessoryBar)
            row("action").buttonStyle(.accessoryBarAction)
            row("borderless").buttonStyle(.borderless)
            HStack(spacing: 8) {
                Toggle("Mini", isOn: .constant(true)).controlSize(.mini).probe("toggleMini")
                Toggle("Small", isOn: .constant(false)).controlSize(.small).probe("toggleSmall")
                Toggle("Large", isOn: .constant(true)).controlSize(.large).probe("toggleLarge")
                Toggle("Tinted", isOn: .constant(true)).tint(.red).probe("toggleTintedOn")
                Toggle("Delete", isOn: .constant(false)).tint(.red).probe("toggleTintedOff")
            }
            HStack(spacing: 8) {
                HStack(spacing: 8) { toggles("bar") }.buttonStyle(.accessoryBar)
                HStack(spacing: 8) { toggles("borderless") }.buttonStyle(.borderless)
                HStack(spacing: 8) { toggles("link") }.buttonStyle(.link)
                HStack(spacing: 8) { toggles("plain") }.buttonStyle(.plain)
            }
            HStack(spacing: 8) {
                HStack(spacing: 8) { toggles("action") }.buttonStyle(.accessoryBarAction)
                HStack(spacing: 8) { toggles("bordered") }.buttonStyle(.bordered)
                HStack(spacing: 8) { toggles("prominent") }.buttonStyle(.borderedProminent)
            }
            HStack(spacing: 8) {
                Link("Small", destination: URL(string: "https://example.com")!).controlSize(.small).probe("linkViewSmall")
                Link("Link", destination: URL(string: "https://example.com")!).probe("linkView")
                Toggle("On", isOn: .constant(true)).buttonStyle(.accessoryBar).disabled(true).probe("barOnDisabled")
                Toggle("On", isOn: .constant(true)).buttonStyle(.borderless).disabled(true).probe("borderlessOnDisabled")
            }
        }
        .toggleStyle(.button)
        .probe("stack")
        #else
        return EmptyView()
        #endif
    }

    public static let kinds = Fixture("button/kinds", size: CGSize(width: 460, height: 300)) { kindSamples() }
    public static let darkKinds = Fixture("dark/button-kinds", size: CGSize(width: 460, height: 300)) { kindSamples() }.colorScheme(.dark)

    public static let all: [Fixture] = [basic, styles, looks, kinds, darkKinds]
}
