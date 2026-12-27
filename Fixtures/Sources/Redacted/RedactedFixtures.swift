// `redacted(reason:)`: placeholders stand in for text and images; `privacySensitive` views hide
// under the privacy reason; `unredacted` opts out.
import SwiftUI
import FixtureKit

public enum RedactedFixtures {
    public static let placeholder = Fixture("redacted/placeholder", size: CGSize(width: 360, height: 360), content: {
        VStack(alignment: .leading, spacing: 12) {
            Text("Plain text stays").probe("plain")
            Group {
                Text("Redacted text").probe("text")
                Text("Two lines of redacted text that wrap around inside a narrow frame").frame(width: 200, alignment: .leading).probe("wrapped")
                Text("Title").font(.title).probe("title")
                HStack(spacing: 10) {
                    Image(systemName: "star").font(.title).probe("symbol")
                    Button("Button") {}.probe("button")
                    Toggle("Toggle", isOn: .constant(true)).probe("toggle")
                }
                .probe("controls")
                Color.blue.frame(width: 80, height: 20).probe("color")
                Circle().fill(Color.green).frame(width: 30, height: 30).probe("shape")
                Text("Unredacted inside").unredacted().probe("unredacted")
                Text("Secret").privacySensitive().probe("sensitive")
            }
            .redacted(reason: .placeholder)
        }
        .probe("stack")
    })

    public static let privacy = Fixture("redacted/privacy", size: CGSize(width: 360, height: 160), content: {
        VStack(alignment: .leading, spacing: 12) {
            Text("Visible under privacy").probe("visible")
            Text("Hidden secret").privacySensitive().probe("secret")
            HStack(spacing: 10) { Text("Balance:"); Text("$1,234").privacySensitive().probe("amount") }.probe("row")
            Text("Invalidated").probe("invalidated").redacted(reason: .invalidated)
        }
        .redacted(reason: .privacy)
        .probe("stack")
    })

    /// Placeholder widths: the same character counts in different glyphs and sizes.
    public static let widths = Fixture("redacted/widths", size: CGSize(width: 520, height: 420), content: {
        VStack(alignment: .leading, spacing: 6) {
            ForEach([11, 13, 17, 22, 26], id: \.self) { size in
                HStack(spacing: 12) {
                    Text("iiiiiiiiii").font(.system(size: CGFloat(size))).probe("i\(size)")
                    Text("MMMMMMMMMM").font(.system(size: CGFloat(size))).probe("M\(size)")
                    Text("a b c d e").font(.system(size: CGFloat(size))).probe("sp\(size)")
                    Text("12345").font(.system(size: CGFloat(size))).probe("d\(size)")
                }
                .probe("row\(size)")
            }
            Text("abcdefghijklmnopqrstuvwxyzabcdefghijklmn").frame(width: 100, alignment: .leading).probe("wrapNoSpace")
            Text("alpha beta gamma delta epsilon zeta eta").frame(width: 100, alignment: .leading).probe("wrapSpaces")
            Text("Redacted text").bold().probe("bold")
            Text("x").probe("one")
            HStack(spacing: 12) {
                ForEach([11, 13, 17, 22, 26, 34], id: \.self) { size in
                    Image(systemName: "star").font(.system(size: CGFloat(size))).probe("sym\(size)")
                }
                Image(systemName: "star").font(.largeTitle).probe("symLargeTitle")
                Image(systemName: "gear").probe("symGear")
                Image(systemName: "chevron.right").font(.title).probe("symChevron")
            }
            .probe("symbols")
        }
        .redacted(reason: .placeholder)
        .probe("stack")
    })

    /// What the rows above leave open: privacy on views that are not text, and placeholders
    /// for text in other fonts, labels and catalog images. (Toggles are left out: a checkbox in
    /// the harness's key window is the accent colour, which this renderer's checkbox is not.)
    public static let views = Fixture("redacted/views", size: CGSize(width: 420, height: 450), content: {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image("photo").privacySensitive().probe("pImage")
                    Image(systemName: "star").font(.title).privacySensitive().probe("pSymbol")
                    Button("Button") {}.privacySensitive().probe("pButton")
                }
                .probe("pRow1")
                HStack(spacing: 10) {
                    Color.blue.frame(width: 60, height: 20).privacySensitive().probe("pColor")
                    Circle().fill(Color.green).frame(width: 30, height: 30).privacySensitive().probe("pShape")
                    Label("Label", systemImage: "star").privacySensitive().probe("pLabel")
                    HStack(spacing: 4) { Text("In"); Text("stack") }.privacySensitive().probe("pStack")
                }
                .probe("pRow2")
            }
            .redacted(reason: .privacy)
            VStack(alignment: .leading, spacing: 6) {
                Text("Redacted text").font(.system(size: 17)).probe("system")
                Text("Redacted text").font(.custom("Abel-Regular", size: 17)).probe("abel")
                Text("Redacted text").font(.system(size: 17, design: .monospaced)).probe("mono")
                Text("Redacted text").font(.system(size: 17, design: .serif)).probe("serif")
                Text("Redacted text").font(.system(size: 17, design: .rounded)).probe("rounded")
                Text("Placeholder").probe("eleven")
                Text("Two lines of redacted text that wrap").font(.system(size: 17, design: .serif)).frame(width: 150, alignment: .leading).probe("serifWrapped")
                HStack(spacing: 10) {
                    Label("Label", systemImage: "star").probe("label")
                    Image("photo").probe("image")
                    Image("photo").resizable().frame(width: 50, height: 30).probe("resized")
                    Image("photo").clipShape(Circle()).probe("clipped")
                }
                .probe("row")
            }
            .redacted(reason: .placeholder)
        }
        .probe("stack")
    })

    /// The placeholder advance in fonts that are not the system's default design: ten
    /// characters per text, by design or family and point size. Abel is the bundled fixture
    /// font, so every engine has it; Menlo, Georgia and Helvetica measured the same widths.
    public static let fonts = Fixture("redacted/fonts", size: CGSize(width: 780, height: 300), content: {
        VStack(alignment: .leading, spacing: 6) {
            ForEach([11, 13, 17, 22, 26], id: \.self) { size in
                HStack(spacing: 12) {
                    Text("MMMMMMMMMM").font(.system(size: CGFloat(size), design: .monospaced)).probe("mono\(size)")
                    Text("MMMMMMMMMM").font(.system(size: CGFloat(size), design: .serif)).probe("serif\(size)")
                    Text("MMMMMMMMMM").font(.system(size: CGFloat(size), design: .rounded)).probe("rounded\(size)")
                    Text("MMMMMMMMMM").font(.custom("Abel-Regular", size: CGFloat(size))).probe("abel\(size)")
                }
                .probe("row\(size)")
            }
            HStack(spacing: 12) {
                Text("MMMMMMMMMM").font(.system(size: 17, weight: .bold, design: .rounded)).probe("roundedBold")
                Text("MMMMMMMMMM").font(.system(size: 17, design: .monospaced)).italic().probe("monoItalic")
            }
            .probe("families")
        }
        .redacted(reason: .placeholder)
        .probe("stack")
    })

    /// Every control under a redaction: what each keeps and what it hides.
    @MainActor @ViewBuilder public static func controlSamples() -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 16) {
                Toggle("Toggle", isOn: .constant(true)).probe("toggleOn")
                Toggle("Toggle", isOn: .constant(false)).probe("toggleOff")
            }
            Toggle("Switch", isOn: .constant(true)).toggleStyle(.switch).probe("switchOn")
            Toggle("Switch", isOn: .constant(false)).toggleStyle(.switch).probe("switchOff")
            HStack(spacing: 8) {
                Button("Prominent") {}.buttonStyle(.borderedProminent).probe("prominent")
                Button("Bordered") {}.buttonStyle(.bordered).probe("bordered")
            }
            Slider(value: .constant(0.5)).probe("slider")
            Picker("Pick", selection: .constant(1)) { Text("One").tag(1); Text("Two").tag(2) }.pickerStyle(.segmented).labelsHidden().probe("segmented")
            Picker("Fruit", selection: .constant(1)) { Text("Apple").tag(1); Text("Banana").tag(2) }.labelsHidden().probe("menu")
            Stepper("Quantity: 3", value: .constant(3)).probe("stepper")
            ProgressView(value: 0.5).probe("progress")
            TextField("Placeholder", text: .constant("Hello")).textFieldStyle(.roundedBorder).probe("field")
        }
        .padding(16)
    }

    public static let controls = Fixture("redacted/controls", size: CGSize(width: 320, height: 400)) { controlSamples().redacted(reason: .placeholder) }
    public static let controlsPrivacy = Fixture("redacted/controls-privacy", size: CGSize(width: 320, height: 400)) {
        controlSamples().privacySensitive().redacted(reason: .privacy)
    }
    public static let iOSControls = Fixture("ios/redacted/controls", size: CGSize(width: 320, height: 520)) { controlSamples().redacted(reason: .placeholder) }.platform(.iOS)
    public static let iOSControlsPrivacy = Fixture("ios/redacted/controls-privacy", size: CGSize(width: 320, height: 520)) {
        controlSamples().privacySensitive().redacted(reason: .privacy)
    }.platform(.iOS)

    public static let all: [Fixture] = [placeholder, privacy, widths, views, fonts, controls, controlsPrivacy, iOSControls, iOSControlsPrivacy]
}
