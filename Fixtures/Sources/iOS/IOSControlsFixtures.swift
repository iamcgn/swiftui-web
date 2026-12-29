// More of the iOS profile: progress views, the bold trait of every text style, the spacing a
// `VStack` puts between controls, and list footers.
import SwiftUI
import FixtureKit

public enum IOSControlsFixtures {
    /// Linear bars (determinate, indeterminate, labelled) and the ring / spinner.
    public static let progress = Fixture("ios/progress/basic", size: CGSize(width: 320, height: 300)) {
        VStack(alignment: .leading, spacing: 12) {
            ProgressView(value: 0.4).probe("bar")
            ProgressView().progressViewStyle(.linear).probe("indeterminate")
            ProgressView(value: 0.4) { Text("Volume") }.probe("labelled")
            ProgressView(value: 0.4).frame(width: 120).probe("narrow")
            HStack(spacing: 12) {
                ProgressView().probe("spinner")
                ProgressView(value: 0.4).progressViewStyle(.circular).probe("ring")
                ProgressView { Text("Volume") }.probe("spinnerLabelled")
            }
            .probe("row")
        }
        .probe("stack")
    }.platform(.iOS)

    /// More forms (iOS 27.2): tint on the bar and the spinner, a value label under the bar,
    /// a total, values past the ends, and the control sizes of the spinner and the bar.
    public static let progressForms = Fixture("ios/progress/forms", size: CGSize(width: 320, height: 420)) {
        VStack(alignment: .leading, spacing: 12) {
            ProgressView(value: 0.4).tint(.red).probe("tinted")
            ProgressView(value: 0.4) { Text("Volume") } currentValueLabel: { Text("Volume") }.probe("valueLabel")
            ProgressView(value: 0.4, label: { EmptyView() }, currentValueLabel: { Text("Volume") }).probe("valueOnly")
            ProgressView(value: 3, total: 4).probe("total")
            ProgressView(value: 1.5).probe("over")
            ProgressView(value: 0).probe("zero")
            HStack(spacing: 12) {
                ProgressView().tint(.red).probe("spinnerTinted")
                ProgressView().controlSize(.mini).probe("mini")
                ProgressView().controlSize(.small).probe("small")
                ProgressView().controlSize(.large).probe("large")
                ProgressView().controlSize(.extraLarge).probe("extraLarge")
            }
            .probe("row")
            ProgressView(value: 0.4).controlSize(.small).probe("barSmall")
            ProgressView(value: 0.4).controlSize(.large).probe("barLarge")
            ProgressView { Text("Volume") }.controlSize(.large).probe("largeLabelled")
            ProgressView(value: 0.4) { Text("Volume") }.progressViewStyle(.circular).probe("ringLabelled")
        }
        .probe("stack")
    }.platform(.iOS)

    /// The bold trait on every text style.
    public static let boldTrait = Fixture("ios/text/bold-trait", size: CGSize(width: 320, height: 480)) {
        VStack(alignment: .leading, spacing: 0) {
            Text("Large Title").font(.largeTitle).bold().probe("largeTitle")
            Text("Title").font(.title).bold().probe("title")
            Text("Title 2").font(.title2).bold().probe("title2")
            Text("Title 3").font(.title3).bold().probe("title3")
            Text("Headline").font(.headline).bold().probe("headline")
            Text("Subheadline").font(.subheadline).bold().probe("subheadline")
            Text("Body").font(.body).bold().probe("body")
            Text("Callout").font(.callout).bold().probe("callout")
            Text("Footnote").font(.footnote).bold().probe("footnote")
            Text("Caption").font(.caption).bold().probe("caption")
            Text("Caption 2").font(.caption2).bold().probe("caption2")
        }
        .probe("stack")
    }.platform(.iOS)

    /// Default `VStack` spacing between controls and text.
    public static let controlSpacing = Fixture("ios/layout/controls", size: CGSize(width: 320, height: 480)) {
        VStack {
            Text("Hello").probe("text")
            Toggle("Enabled", isOn: .constant(true)).probe("toggle")
            Button("OK") {}.probe("plain")
            Button("Bordered") {}.buttonStyle(.bordered).probe("bordered")
            TextField("Placeholder", text: .constant("Hello")).probe("field")
            TextField("Placeholder", text: .constant("Hello")).textFieldStyle(.roundedBorder).probe("rounded")
            Slider(value: .constant(0.5)).probe("slider")
            Stepper("Quantity: 3", value: .constant(3)).probe("stepper")
            Picker("Size", selection: .constant(1)) { Text("Small").tag(1); Text("Medium").tag(2) }.pickerStyle(.segmented).probe("segmented")
            Text("Hello").probe("textBelow")
        }
        .probe("stack")
    }.platform(.iOS)

    /// Section footers in the grouped and plain looks.
    public static let listFooter = Fixture("ios/list/footer", size: CGSize(width: 320, height: 400)) {
        List {
            Section {
                Text("Apple").probe("row1")
            } header: {
                Text("Fruit").probe("header")
            } footer: {
                Text("Banana").probe("footer")
            }
            Section {
                Text("Cherry").probe("row2")
            } footer: {
                Text("Apple").probe("footer2")
            }
        }
        .probe("list")
    }.platform(.iOS)

    /// Control sizes, roles and the disabled look of bordered and prominent buttons
    /// (Docs/elements/Button.md, "iOS").
    public static let buttonLooks = Fixture("ios/button/looks", size: CGSize(width: 320, height: 520)) {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Button("Mini") {}.buttonStyle(.bordered).controlSize(.mini).probe("mini")
                Button("Small") {}.buttonStyle(.bordered).controlSize(.small).probe("small")
                Button("Regular") {}.buttonStyle(.bordered).probe("regular")
            }
            .probe("sizesRow")
            Button("Large") {}.buttonStyle(.bordered).controlSize(.large).probe("large")
            Button("Extra") {}.buttonStyle(.bordered).controlSize(.extraLarge).probe("extraLarge")
            Button("Prominent") {}.buttonStyle(.borderedProminent).controlSize(.large).probe("prominentLarge")
            Button("Delete", role: .destructive) {}.buttonStyle(.bordered).probe("destructiveBordered")
            Button("Delete", role: .destructive) {}.buttonStyle(.borderedProminent).probe("destructiveProminent")
            Button("Delete", role: .destructive) {}.buttonStyle(.borderless).probe("destructiveBorderless")
            Button("Prominent") {}.buttonStyle(.borderedProminent).disabled(true).probe("disabledProminent")
            Button("Plain") {}.buttonStyle(.plain).disabled(true).probe("disabledPlain")
            Button("Mini") {}.buttonStyle(.borderedProminent).controlSize(.mini).probe("prominentMini")
        }
        .probe("stack")
    }.platform(.iOS)

    public static let all: [Fixture] = [buttonLooks, progress, progressForms, boldTrait, controlSpacing, listFooter]
}
