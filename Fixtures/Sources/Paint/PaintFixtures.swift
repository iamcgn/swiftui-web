// Paint fixtures: background/overlay layout, shapes, and a colour swatch grid whose pixels
// give the macOS system colour table (sampled by scripts/sample-colors.py).
import SwiftUI
import FixtureKit

public enum PaintFixtures {
    public static let backgroundOverlay = Fixture("paint/background-overlay", size: CGSize(width: 300, height: 200)) {
        VStack(spacing: 20) {
            Color.red.frame(width: 100, height: 60).probe("content")
                .background(Color.blue.frame(width: 20, height: 20).probe("bg"), alignment: .bottomTrailing)
                .overlay(alignment: .topLeading) { Color.green.frame(width: 10, height: 10).probe("ov") }
                .probe("modified")
            Text("Hello").probe("text")
                .padding(4)
                .background(Color.yellow.probe("textBg"))
                .probe("padded")
            Color.red.frame(width: 40, height: 20).probe("small")
                .background { Color.blue.frame(width: 80, height: 40).probe("bigBg") }
                .probe("smallOuter")
        }
    }

    public static let shapes = Fixture("paint/shapes", size: CGSize(width: 300, height: 200)) {
        HStack(spacing: 10) {
            Circle().probe("circle")
            Rectangle().fill(Color.red).frame(width: 40).probe("rect")
            RoundedRectangle(cornerRadius: 8).fill(Color.blue).frame(width: 40, height: 40).probe("rounded")
            Capsule().fill(Color.green).frame(width: 60, height: 30).probe("capsule")
            Ellipse().frame(width: 50, height: 30).probe("ellipse")
        }
        .frame(height: 100)
        .probe("row")
    }

    public static let clipping = Fixture("paint/clipping", size: CGSize(width: 200, height: 200)) {
        VStack(spacing: 10) {
            Color.red.frame(width: 100, height: 60).probe("clipped").clipShape(RoundedRectangle(cornerRadius: 12))
            Color.blue.frame(width: 100, height: 60).probe("corner").clipShape(RoundedRectangle(cornerRadius: 20))
            Color.green.frame(width: 100, height: 40).opacity(0.5).probe("faded")
        }
        .probe("stack")
    }

    public static let systemColors = Fixture("paint/system-colors", size: CGSize(width: 400, height: 240)) {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Color.red.probe("red"); Color.orange.probe("orange"); Color.yellow.probe("yellow"); Color.green.probe("green")
                Color.mint.probe("mint"); Color.teal.probe("teal"); Color.cyan.probe("cyan"); Color.blue.probe("blue")
            }
            HStack(spacing: 0) {
                Color.indigo.probe("indigo"); Color.purple.probe("purple"); Color.pink.probe("pink"); Color.brown.probe("brown")
                Color.white.probe("white"); Color.gray.probe("gray"); Color.black.probe("black"); Color.clear.probe("clear")
            }
            HStack(spacing: 0) {
                Color.primary.probe("primary"); Color.secondary.probe("secondary"); Color.accentColor.probe("accentColor")
                Color(red: 0.2, green: 0.4, blue: 0.6).probe("rgb"); Color(white: 0.5).probe("white50")
                Color.red.opacity(0.5).probe("redHalf"); Color(red: 1, green: 0, blue: 0, opacity: 0.25).probe("redQuarter")
                Rectangle().probe("shapeDefault")
            }
        }
    }

    /// What paints the accent: the colour as a view, the tint style, and the controls that fill
    /// with it, beside `Color.blue`. `radio` adds macOS's radio group.
    @MainActor @ViewBuilder public static func accentSamples(radio: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 0) {
                Color.accentColor.probe("accentColor")
                Rectangle().fill(.tint).probe("tint")
                Rectangle().fill(Color.accentColor).probe("accentFill")
                Color.blue.probe("blue")
            }
            .frame(height: 40)
            Button("Prominent") {}.buttonStyle(.borderedProminent).probe("prominent")
            Toggle("Toggle", isOn: .constant(true)).probe("toggle")
            Toggle("Switch", isOn: .constant(true)).toggleStyle(.switch).probe("switch")
            Slider(value: .constant(0.5)).probe("slider")
            Picker("Pick", selection: .constant(1)) { Text("One").tag(1); Text("Two").tag(2) }.pickerStyle(.segmented).labelsHidden().probe("segmented")
            if radio {
                Picker("Radio", selection: .constant(1)) { Text("One").tag(1); Text("Two").tag(2) }.pickerStyle(.inline).labelsHidden().probe("radio")
            }
            ProgressView(value: 0.5).probe("progress")
        }
        .padding(16)
    }

    /// The controls under `tint(.red)`: which of them take a tint on each platform.
    @MainActor @ViewBuilder public static func tintSamples(radio: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 0) {
                Color.accentColor.probe("accentColor")
                Rectangle().fill(.tint).probe("tint")
            }
            .frame(height: 30)
            HStack(spacing: 8) {
                Button("Prominent") {}.buttonStyle(.borderedProminent).probe("prominent")
                Button("Bordered") {}.buttonStyle(.bordered).probe("bordered")
                Button("Plain") {}.probe("plain")
            }
            Toggle("Toggle", isOn: .constant(true)).probe("toggle")
            Toggle("Switch", isOn: .constant(true)).toggleStyle(.switch).probe("switch")
            Slider(value: .constant(0.5)).probe("slider")
            Picker("Pick", selection: .constant(1)) { Text("One").tag(1); Text("Two").tag(2) }.pickerStyle(.segmented).labelsHidden().probe("segmented")
            if radio {
                Picker("Radio", selection: .constant(1)) { Text("One").tag(1); Text("Two").tag(2) }.pickerStyle(.inline).labelsHidden().probe("radio")
            }
            Picker("Fruit", selection: .constant(1)) { Text("Apple").tag(1); Text("Banana").tag(2) }.labelsHidden().probe("menu")
            ProgressView(value: 0.5).probe("progress")
        }
        .padding(16)
        .tint(.red)
    }

    /// Disabled and destructive buttons under a tint, and one tinted itself inside it.
    @MainActor @ViewBuilder public static func tintStateSamples(tintSpacing: CGFloat = 8) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button("Prominent") {}.buttonStyle(.borderedProminent).probe("prominentDisabled")
                Button("Bordered") {}.buttonStyle(.bordered).probe("borderedDisabled")
                Button("Plain") {}.probe("plainDisabled")
            }
            .disabled(true)
            // Destructive under a green tint, so the role's red and the tint tell apart.
            HStack(spacing: 8) {
                Button("Prominent", role: .destructive) {}.buttonStyle(.borderedProminent).probe("prominentDestructive")
                Button("Bordered", role: .destructive) {}.buttonStyle(.bordered).probe("borderedDestructive")
                Button("Plain", role: .destructive) {}.probe("plainDestructive")
            }
            .tint(.green)
            HStack(spacing: 8) {
                Button("Prominent", role: .destructive) {}.buttonStyle(.borderedProminent).probe("prominentDestructiveDisabled")
                Button("Bordered", role: .destructive) {}.buttonStyle(.bordered).probe("borderedDestructiveDisabled")
                Button("Plain", role: .destructive) {}.probe("plainDestructiveDisabled")
            }
            .tint(.green)
            .disabled(true)
            // The bordered fill for other tints (closer together on iOS, where five do not fit).
            HStack(spacing: tintSpacing) {
                Button("One") {}.tint(.blue).probe("blue")
                Button("One") {}.tint(.orange).probe("orange")
                Button("One") {}.tint(.yellow).probe("yellow")
                Button("One") {}.tint(.purple).probe("purple")
                Button("One") {}.tint(.gray).probe("gray")
            }
            .buttonStyle(.bordered)
            HStack(spacing: 8) {
                Button("Prominent") {}.buttonStyle(.borderedProminent).probe("prominentOwn")
                Button("Bordered") {}.buttonStyle(.bordered).probe("borderedOwn")
                Button("Plain") {}.probe("plainOwn")
            }
            .tint(.green)
            Toggle("Toggle", isOn: .constant(true)).disabled(true).probe("toggleDisabled")
            Slider(value: .constant(0.5)).disabled(true).probe("sliderDisabled")
        }
        .padding(16)
        .tint(.red)
    }

    public static let tintStates = Fixture("paint/tint-states", size: CGSize(width: 320, height: 300)) { tintStateSamples() }
    public static let darkTintStates = Fixture("dark/tint-states", size: CGSize(width: 320, height: 300)) { tintStateSamples() }.colorScheme(.dark)
    public static let iOSTintStates = Fixture("ios/color/tint-states", size: CGSize(width: 320, height: 390)) { tintStateSamples(tintSpacing: 2) }.platform(.iOS)
    public static let iOSDarkTintStates = Fixture("ios/dark/tint-states", size: CGSize(width: 320, height: 390)) { tintStateSamples(tintSpacing: 2) }
        .platform(.iOS).colorScheme(.dark)

    public static let tint = Fixture("paint/tint", size: CGSize(width: 320, height: 400)) { tintSamples(radio: true) }

    public static let accent = Fixture("paint/accent", size: CGSize(width: 320, height: 380)) { accentSamples(radio: true) }
    /// The same in a window that is on screen and key (`capturesWindow`).
    public static let accentKey = Fixture("paint/accent-key", size: CGSize(width: 320, height: 380)) { accentSamples(radio: true) }.capturesWindow()

    public static let clippingForms = Fixture("paint/clipping-forms", size: CGSize(width: 480, height: 190)) {
        let overlap = ZStack {
            Color.red.frame(width: 50, height: 40).offset(x: -12)
            Color.blue.frame(width: 50, height: 40).offset(x: 12)
        }
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                // The even-odd rule: the inner square is a hole.
                Color.red.frame(width: 70, height: 50)
                    .clipShape(Path { $0.addRect(CGRect(x: 0, y: 0, width: 70, height: 50)); $0.addRect(CGRect(x: 20, y: 12, width: 30, height: 26)) }, style: FillStyle(eoFill: true))
                Color.red.frame(width: 70, height: 50).modifier(LegacyCorner(radius: 12)).probe("corner")
                Color.red.frame(width: 70, height: 50).modifier(LegacyCorner(radius: 12, antialiased: false))
                // A radius past half the height.
                Color.red.frame(width: 70, height: 30).modifier(LegacyCorner(radius: 40))
                Color.red.frame(width: 70, height: 50).clipShape(Circle())
                Color.red.frame(width: 70, height: 30).clipShape(Capsule(style: .continuous))
            }
            HStack(spacing: 10) {
                // Content wider than its frame, clipped to it and not.
                Color.green.frame(width: 100, height: 60).frame(width: 60, height: 40).clipped().probe("clipped")
                Color.green.frame(width: 70, height: 50).clipShape(RoundedRectangle(cornerRadius: 16, style: .circular))
                    .shadow(color: .black, radius: 3, x: 5, y: 0)
                // One fade over two overlapping views, and each faded on its own.
                overlap.opacity(0.5).frame(width: 80, height: 50)
                ZStack {
                    Color.red.frame(width: 50, height: 40).opacity(0.5).offset(x: -12)
                    Color.blue.frame(width: 50, height: 40).opacity(0.5).offset(x: 12)
                }
                .frame(width: 80, height: 50)
                overlap.opacity(0.5).opacity(0.5).frame(width: 80, height: 50)
            }
            HStack(spacing: 10) {
                // A clip inside a clip, a clip that takes in an overlay, and a clipped stroke.
                Color.orange.frame(width: 70, height: 40).clipShape(Circle()).frame(width: 90, height: 40).background(Color.gray).clipShape(Capsule())
                Color.orange.frame(width: 70, height: 40).overlay(alignment: .topLeading) { Color.blue.frame(width: 30, height: 30).offset(x: -10, y: -10) }.modifier(LegacyCorner(radius: 10))
                Circle().stroke(Color.purple, lineWidth: 12).frame(width: 40, height: 40).clipped()
                Color.orange.frame(width: 70, height: 40).opacity(0)
                Color.orange.frame(width: 70, height: 40).opacity(1.5).clipShape(Rectangle().offset(x: 20))
            }
        }
        .probe("stack")
    }

    /// Background, overlay and border forms: several views in one layer, a layer larger than
    /// its content, alignment guides inside a layer, styles in shapes, and borders of every width.
    public static let layerForms = Fixture("paint/layer-forms", size: CGSize(width: 520, height: 260)) { layerFormsBody() }

    @MainActor static func layerFormsBody() -> some View {
        let hole = Path { $0.addRect(CGRect(x: 0, y: 0, width: 70, height: 40)); $0.addRect(CGRect(x: 20, y: 10, width: 30, height: 20)) }
        return VStack(spacing: 14) {
            HStack(spacing: 14) {
                Color.red.frame(width: 70, height: 40).probe("many")
                    .background(alignment: .bottomTrailing) {
                        Color.blue.frame(width: 90, height: 30).probe("manyWide")
                        Color.green.frame(width: 20, height: 50).probe("manyTall")
                    }
                Color.red.frame(width: 70, height: 40)
                    .overlay(alignment: .topLeading) {
                        Color.blue.frame(width: 30, height: 10).probe("overA")
                        Color.green.frame(width: 10, height: 30).probe("overB")
                    }
                Color.red.frame(width: 40, height: 20).probe("small")
                    .background(alignment: .topLeading) { Color.blue.frame(width: 70, height: 40).probe("bigTopLeading") }
                    .frame(width: 70, height: 40)
                Color.red.frame(width: 70, height: 40)
                    .overlay(alignment: .top) { Color.blue.frame(width: 20, height: 10).alignmentGuide(.top) { _ in -6 }.alignmentGuide(HorizontalAlignment.center) { _ in 0 }.probe("guided") }
                Color.red.frame(width: 50, height: 24).background(Color.blue.padding(-8).probe("grown")).frame(width: 70, height: 40)
            }
            HStack(spacing: 14) {
                Color.yellow.frame(width: 70, height: 40).border(Color.red)
                Color.yellow.frame(width: 70, height: 40).border(Color.red, width: 6)
                Color.yellow.frame(width: 70, height: 40).border(Color.red.opacity(0.5), width: 6)
                Color.yellow.frame(width: 70, height: 40).border(Color.red, width: 30)
                Color.yellow.frame(width: 70, height: 40).border(Color.red, width: 0)
                Color.yellow.frame(width: 60, height: 30).border(Color.red, width: -5).frame(width: 70, height: 40)
            }
            HStack(spacing: 14) {
                Color.clear.frame(width: 70, height: 40).background(Color.red, in: hole, fillStyle: FillStyle(eoFill: true))
                Color.yellow.frame(width: 70, height: 40).overlay(Color.blue.opacity(0.5), in: Circle())
                Color.clear.frame(width: 70, height: 40).background(in: Capsule()).backgroundStyle(Color.orange)
                Color.clear.frame(width: 70, height: 40).background().backgroundStyle(Color.purple)
                Color.yellow.frame(width: 70, height: 40).overlay(Color.blue.opacity(0.5))
                    .border(LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing), width: 5)
            }
            HStack(spacing: 14) {
                // Guides set inside a layer: on the one view of the view form, on the leading edge
                // of a builder's view, and two views with different top guides.
                Color.red.frame(width: 70, height: 40)
                    .overlay(Color.blue.frame(width: 20, height: 10).alignmentGuide(HorizontalAlignment.center) { _ in 0 }.probe("guidedView"), alignment: .top)
                Color.red.frame(width: 70, height: 40)
                    .overlay(alignment: .topLeading) { Color.blue.frame(width: 20, height: 10).alignmentGuide(.leading) { _ in -8 }.probe("guidedLeading") }
                Color.red.frame(width: 70, height: 40)
                    .overlay(alignment: .top) {
                        Color.blue.frame(width: 30, height: 10).alignmentGuide(.top) { _ in -4 }.probe("mergeA")
                        Color.green.frame(width: 10, height: 20).alignmentGuide(.top) { _ in -12 }.probe("mergeB")
                    }
                Color.red.frame(width: 70, height: 40)
                    .background(alignment: .bottomLeading) {
                        Color.blue.frame(width: 30, height: 10).alignmentGuide(.bottom) { _ in 0 }.probe("oneGuideA")
                        Color.green.frame(width: 10, height: 20).probe("oneGuideB")
                    }
                Color.red.frame(width: 70, height: 40)
                    .overlay(alignment: .center) { Color.blue.frame(width: 20, height: 10).alignmentGuide(VerticalAlignment.center) { _ in 0 }.probe("guidedCenter") }
            }
        }
        .probe("stack")
    }

    /// Centre guides inside a layer of several views, and a guide of the app's own asked for by
    /// a layer (`paint/layer-guides`). Row 0: a background of two views, one with a horizontal
    /// centre guide; an overlay with a vertical one; both views guided; under `.topLeading`;
    /// the same two views in a `ZStack` for reference. Row 1: an overlay aligned on a custom
    /// guide: neither side sets it, the content sets it, the layer sets it, both set it; a
    /// background of two views aligned on it.
    public static let layerGuides = Fixture("paint/layer-guides", size: CGSize(width: 520, height: 180)) { layerGuidesBody() }

    @MainActor static func layerGuidesBody() -> some View {
        let mine = Alignment(horizontal: LayerGuide.column, vertical: .center)
        return VStack(spacing: 24) {
            HStack(spacing: 20) {
                Color.red.frame(width: 70, height: 40).probe("c0")
                    .background {
                        Color.blue.frame(width: 60, height: 20).alignmentGuide(HorizontalAlignment.center) { _ in 0 }.probe("hA")
                        Color.green.frame(width: 20, height: 50).probe("hB")
                    }
                Color.red.frame(width: 70, height: 40)
                    .overlay {
                        Color.blue.frame(width: 60, height: 20).alignmentGuide(VerticalAlignment.center) { _ in 0 }.probe("vA")
                        Color.green.frame(width: 20, height: 50).probe("vB")
                    }
                Color.red.frame(width: 70, height: 40)
                    .overlay {
                        Color.blue.frame(width: 40, height: 20).alignmentGuide(HorizontalAlignment.center) { _ in 0 }.probe("bothA")
                        Color.green.frame(width: 20, height: 30).alignmentGuide(HorizontalAlignment.center) { d in d.width }.probe("bothB")
                    }
                Color.red.frame(width: 70, height: 40)
                    .background(alignment: .topLeading) {
                        Color.blue.frame(width: 60, height: 20).alignmentGuide(HorizontalAlignment.center) { _ in 0 }.probe("cornerA")
                        Color.green.frame(width: 20, height: 50).probe("cornerB")
                    }
                ZStack {
                    Color.blue.frame(width: 60, height: 20).alignmentGuide(HorizontalAlignment.center) { _ in 0 }.probe("zA")
                    Color.green.frame(width: 20, height: 50).probe("zB")
                }
                .probe("z")
            }
            HStack(spacing: 20) {
                Color.red.frame(width: 70, height: 40)
                    .overlay(alignment: mine) { Color.blue.frame(width: 20, height: 10).probe("none") }
                Color.red.frame(width: 70, height: 40).alignmentGuide(LayerGuide.column) { _ in 10 }
                    .overlay(alignment: mine) { Color.blue.frame(width: 20, height: 10).probe("content") }
                Color.red.frame(width: 70, height: 40)
                    .overlay(alignment: mine) { Color.blue.frame(width: 20, height: 10).alignmentGuide(LayerGuide.column) { _ in 0 }.probe("layer") }
                Color.red.frame(width: 70, height: 40).alignmentGuide(LayerGuide.column) { _ in 10 }
                    .overlay(alignment: mine) { Color.blue.frame(width: 20, height: 10).alignmentGuide(LayerGuide.column) { _ in 0 }.probe("both") }
                Color.red.frame(width: 70, height: 40).alignmentGuide(LayerGuide.column) { _ in 10 }
                    .background(alignment: mine) {
                        Color.blue.frame(width: 30, height: 10).alignmentGuide(LayerGuide.column) { _ in 0 }.probe("groupA")
                        Color.green.frame(width: 10, height: 50).probe("groupB")
                    }
            }
        }
        .probe("stack")
    }

/// The semantic shape styles and their levels (`paint/semantic-styles`), in the light
    /// appearance over white and in the dark one over black. Row 0: foreground, background,
    /// tint, fill, separator, link, placeholder, primary, windowBackground. Row 1: the
    /// secondary level of each (the fifth level in primary's place). The selection style is left
    /// out: off screen it is the grey of a window that is not key (220, and 70 in the dark). Row 2: tint's third and fourth levels and half opacity, fill's
    /// third and fourth, background's third, foreground's third, fourth and fifth.
    public static let semanticStyles = Fixture("paint/semantic-styles", size: CGSize(width: 400, height: 200)) {
        VStack(spacing: 0) {
            SemanticStyleGrid().background(Color.white)
            SemanticStyleGrid().background(Color.black).environment(\.colorScheme, .dark)
        }
        .probe("halves")
    }

    /// The levels `paint/semantic-styles` leaves out (`paint/style-levels`), light over white
    /// and dark over black. Row 0: background's fourth and fifth, fill's fifth, separator's
    /// third to fifth, link's third to fifth. Row 1: placeholder's third, windowBackground's
    /// third and fifth; background and its second and third levels under
    /// `backgroundStyle(.blue)`; foreground and its second and fifth under `foregroundStyle(.red)`.
    public static let styleLevels = Fixture("paint/style-levels", size: CGSize(width: 400, height: 140)) {
        VStack(spacing: 0) {
            StyleLevelGrid().background(Color.white)
            StyleLevelGrid().background(Color.black).environment(\.colorScheme, .dark)
        }
        .probe("halves")
    }

    /// Shadows of a style (`paint/shadow-styles`). Row 0: a drop shadow as it comes, one in
    /// red moved 4 pt, an inner shadow as it comes, one in black moved 3 pt. Row 1: a stroke
    /// with a drop shadow, a gradient with an inner shadow, the foreground style with a drop
    /// shadow as a background, a drop and an inner shadow together.
    public static let shadowStyles = Fixture("paint/shadow-styles", size: CGSize(width: 420, height: 180)) {
        VStack(spacing: 20) {
            HStack(spacing: 20) { shadowStyleSamples(0..<4) }
            HStack(spacing: 20) { shadowStyleSamples(4..<8) }
        }
        .frame(width: 420, height: 180)
        .background(Color.white)
    }

    /// The same on iOS, two to a row (`ios/drawing/shadow-styles`).
    public static let iOSShadowStyles = Fixture("ios/drawing/shadow-styles", size: CGSize(width: 220, height: 340)) {
        VStack(spacing: 20) {
            ForEach(0..<4, id: \.self) { row in
                HStack(spacing: 20) { shadowStyleSamples(row * 2..<row * 2 + 2) }
            }
        }
        .frame(width: 220, height: 340)
        .background(Color.white)
    }.platform(.iOS)

    @MainActor @ViewBuilder static func shadowStyleSamples(_ range: Range<Int>) -> some View {
        ForEach(Array(range), id: \.self) { index in
            switch index {
            case 0: RoundedRectangle(cornerRadius: 10).fill(Color.blue.shadow(.drop(radius: 4))).frame(width: 80, height: 60).probe("drop")
            case 1: RoundedRectangle(cornerRadius: 10).fill(Color.blue.shadow(.drop(color: .red, radius: 3, x: 4, y: 4))).frame(width: 80, height: 60).probe("dropMoved")
            case 2: RoundedRectangle(cornerRadius: 10).fill(Color.blue.shadow(.inner(radius: 4))).frame(width: 80, height: 60).probe("inner")
            case 3: RoundedRectangle(cornerRadius: 10).fill(Color.yellow.shadow(.inner(color: .black, radius: 3, x: 3, y: 3))).frame(width: 80, height: 60).probe("innerMoved")
            case 4: Circle().stroke(Color.green.shadow(.drop(radius: 3, y: 3)), lineWidth: 8).frame(width: 52, height: 52).frame(width: 80, height: 60).probe("stroke")
            case 5: Capsule().fill(LinearGradient(colors: [.orange, .pink], startPoint: .leading, endPoint: .trailing).shadow(.inner(radius: 6))).frame(width: 80, height: 60).probe("gradient")
            case 6: Color.clear.frame(width: 80, height: 60).background(.shadow(.drop(radius: 5)), in: RoundedRectangle(cornerRadius: 10)).foregroundStyle(.orange).probe("foreground")
            default: RoundedRectangle(cornerRadius: 10).fill(Color.teal.shadow(.drop(radius: 3, y: 2)).shadow(.inner(color: .white, radius: 2, y: 2))).frame(width: 80, height: 60).probe("both")
            }
        }
    }

    /// Blend modes of a style (`paint/style-blends`), each over a yellow and a cyan half.
    /// Row 0: a fill in red multiplied, in red screened, a gradient in difference, a stroke
    /// in blue multiplied. Row 1: a multiplied red at half opacity, a background style in
    /// overlay, the foreground style multiplied, a multiplied red with a drop shadow.
    public static let styleBlends = Fixture("paint/style-blends", size: CGSize(width: 420, height: 180)) {
        VStack(spacing: 20) {
            HStack(spacing: 20) {
                StyleBlendCell { Circle().fill(Color.red.blendMode(.multiply)) }.probe("multiply")
                StyleBlendCell { Circle().fill(Color.red.blendMode(.screen)) }.probe("screen")
                StyleBlendCell { Circle().fill(LinearGradient(colors: [.white, .purple], startPoint: .top, endPoint: .bottom).blendMode(.difference)) }.probe("gradient")
                StyleBlendCell { Circle().stroke(Color.blue.blendMode(.multiply), lineWidth: 10).padding(5) }.probe("stroke")
            }
            HStack(spacing: 20) {
                StyleBlendCell { Circle().fill(Color.red.blendMode(.multiply).opacity(0.5)) }.probe("faded")
                StyleBlendCell { Color.clear.background(Color.green.blendMode(.overlay), in: Circle()) }.probe("background")
                StyleBlendCell { Circle().foregroundStyle(Color.red.blendMode(.multiply)) }.probe("foreground")
                StyleBlendCell { Circle().fill(Color.red.blendMode(.multiply).shadow(.drop(radius: 3))) }.probe("shadowed")
            }
        }
        .frame(width: 420, height: 180)
        .background(Color.white)
    }

    /// What a shadow style is put on, and two of a kind (`paint/shadow-targets`). Row 0: a
    /// symbol with a drop shadow, a symbol with an inner shadow, two drop shadows to the
    /// sides, two inner shadows to the sides. Row 1: a canvas shading with a drop shadow,
    /// one with an inner shadow, an inner shadow under a drop shadow, a stroked border
    /// with an inner shadow.
    public static let shadowTargets = Fixture("paint/shadow-targets", size: CGSize(width: 420, height: 180)) {
        VStack(spacing: 20) {
            HStack(spacing: 20) { shadowTargetSamples(0..<4) }
            HStack(spacing: 20) { shadowTargetSamples(4..<8) }
        }
        .frame(width: 420, height: 180)
        .background(Color.white)
    }

    /// Shadow styles on bases that are not one colour, and three of them
    /// (`paint/shadow-bases`). Row 0: a gradient with a drop shadow, a gradient with an inner
    /// shadow, a stroked gradient with a drop shadow, three shadows (drop, inner, drop).
    /// Row 1: a canvas shading of a gradient with a drop shadow, one with an inner shadow, a
    /// hierarchical level with a drop shadow, a translucent colour with a drop shadow.
    public static let shadowBases = Fixture("paint/shadow-bases", size: CGSize(width: 420, height: 180)) {
        VStack(spacing: 20) {
            HStack(spacing: 20) { shadowBaseSamples(0..<4) }
            HStack(spacing: 20) { shadowBaseSamples(4..<8) }
        }
        .frame(width: 420, height: 180)
        .background(Color.white)
    }

    @MainActor @ViewBuilder static func shadowBaseSamples(_ range: Range<Int>) -> some View {
        let gradient = LinearGradient(colors: [.yellow, .red], startPoint: .leading, endPoint: .trailing)
        ForEach(Array(range), id: \.self) { index in
            switch index {
            case 0: RoundedRectangle(cornerRadius: 10).fill(gradient.shadow(.drop(radius: 3, y: 4))).frame(width: 60, height: 40).frame(width: 80, height: 60).probe("gradientDrop")
            case 1: RoundedRectangle(cornerRadius: 10).fill(gradient.shadow(.inner(radius: 4, y: 4))).frame(width: 80, height: 60).probe("gradientInner")
            case 2: Capsule().stroke(gradient.shadow(.drop(radius: 2, y: 3)), lineWidth: 8).frame(width: 56, height: 36).frame(width: 80, height: 60).probe("gradientStroke")
            case 3: RoundedRectangle(cornerRadius: 10).fill(Color.teal.shadow(.drop(color: .red, radius: 2, x: -5)).shadow(.inner(color: .white, radius: 2, y: 3)).shadow(.drop(color: .green, radius: 2, x: 5))).frame(width: 56, height: 44).frame(width: 80, height: 60).probe("three")
            case 4:
                Canvas { context, size in
                    context.fill(Path(roundedRect: CGRect(x: 10, y: 8, width: 60, height: 40), cornerRadius: 8), with: .style(gradient.shadow(.drop(radius: 3, y: 4))))
                }.frame(width: 80, height: 60).probe("canvasGradientDrop")
            case 5:
                Canvas { context, size in
                    context.fill(Path(roundedRect: CGRect(x: 10, y: 10, width: 60, height: 40), cornerRadius: 8), with: .style(gradient.shadow(.inner(radius: 4, y: 3))))
                }.frame(width: 80, height: 60).probe("canvasGradientInner")
            case 6: RoundedRectangle(cornerRadius: 10).fill(.secondary.shadow(.drop(radius: 3, y: 4))).frame(width: 60, height: 40).frame(width: 80, height: 60).foregroundStyle(.blue).probe("levelDrop")
            default: RoundedRectangle(cornerRadius: 10).fill(Color.blue.opacity(0.4).shadow(.drop(radius: 3, y: 4))).frame(width: 60, height: 40).frame(width: 80, height: 60).probe("translucentDrop")
            }
        }
    }

    /// The same on iOS, two to a row (`ios/drawing/shadow-targets`).
    public static let iOSShadowTargets = Fixture("ios/drawing/shadow-targets", size: CGSize(width: 220, height: 340)) {
        VStack(spacing: 20) {
            ForEach(0..<4, id: \.self) { row in
                HStack(spacing: 20) { shadowTargetSamples(row * 2..<row * 2 + 2) }
            }
        }
        .frame(width: 220, height: 340)
        .background(Color.white)
    }.platform(.iOS)

    @MainActor @ViewBuilder static func shadowTargetSamples(_ range: Range<Int>) -> some View {
        ForEach(Array(range), id: \.self) { index in
            switch index {
            case 0: Image(systemName: "star.fill").font(.system(size: 40)).foregroundStyle(Color.blue.shadow(.drop(radius: 3, y: 3))).frame(width: 80, height: 60).probe("symbolDrop")
            case 1: Image(systemName: "heart.fill").font(.system(size: 40)).foregroundStyle(Color.red.shadow(.inner(radius: 3, y: 3))).frame(width: 80, height: 60).probe("symbolInner")
            case 2: RoundedRectangle(cornerRadius: 10).fill(Color.blue.shadow(.drop(color: .red, radius: 2, x: -5)).shadow(.drop(color: .green, radius: 2, x: 5))).frame(width: 60, height: 50).frame(width: 80, height: 60).probe("twoDrops")
            case 3: RoundedRectangle(cornerRadius: 10).fill(Color.yellow.shadow(.inner(color: .red, radius: 2, x: 4)).shadow(.inner(color: .blue, radius: 2, x: -4))).frame(width: 80, height: 60).probe("twoInner")
            case 4:
                Canvas { context, size in
                    context.fill(Path(roundedRect: CGRect(x: 10, y: 10, width: 60, height: 40), cornerRadius: 8), with: .style(Color.teal.shadow(.drop(radius: 3, y: 4))))
                }.frame(width: 80, height: 60).probe("canvasDrop")
            case 5:
                Canvas { context, size in
                    context.fill(Path(roundedRect: CGRect(x: 10, y: 10, width: 60, height: 40), cornerRadius: 8), with: .style(Color.orange.shadow(.inner(radius: 4, y: 3))))
                }.frame(width: 80, height: 60).probe("canvasInner")
            case 6: RoundedRectangle(cornerRadius: 10).fill(Color.teal.shadow(.inner(color: .white, radius: 2, y: 2)).shadow(.drop(radius: 3, y: 2))).frame(width: 60, height: 44).frame(width: 80, height: 60).probe("innerThenDrop")
            default: Capsule().strokeBorder(Color.indigo.shadow(.inner(radius: 2, y: 2)), lineWidth: 12).frame(width: 80, height: 60).probe("border")
            }
        }
    }

    /// Shadow styles as a text's foreground (`paint/shadow-text`): drops, inner shadows, both,
    /// a gradient under a drop, the foreground itself with a shadow, translucent bases.
    public static let shadowText = Fixture("paint/shadow-text", size: CGSize(width: 520, height: 160)) {
        VStack(spacing: 10) {
            HStack(spacing: 10) { shadowTextSamples(0..<4) }
            HStack(spacing: 10) { shadowTextSamples(4..<8) }
        }
        .frame(width: 520, height: 160)
        .background(Color.white)
    }

    /// Shadow styles a text takes from the view's foreground style (`paint/shadow-text-view`):
    /// a drop under six colours, under a gradient, and an inner shadow.
    public static let shadowTextView = Fixture("paint/shadow-text-view", size: CGSize(width: 520, height: 160)) {
        let gradient = LinearGradient(colors: [.yellow, .red], startPoint: .leading, endPoint: .trailing)
        let text = Group { Text("Mask").font(.system(size: 40, weight: .bold)) }
        let colors: [Color] = [.blue, .red, .green, .orange, Color(white: 0.5), Color(red: 0.2, green: 0.4, blue: 0.6)]
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                ForEach(0..<4, id: \.self) { index in
                    text.foregroundStyle(colors[index].shadow(.drop(radius: 3, y: 4))).frame(width: 120, height: 70).probe("drop\(index)")
                }
            }
            HStack(spacing: 10) {
                ForEach(4..<6, id: \.self) { index in
                    text.foregroundStyle(colors[index].shadow(.drop(radius: 3, y: 4))).frame(width: 120, height: 70).probe("drop\(index)")
                }
                text.foregroundStyle(gradient.shadow(.drop(radius: 3, y: 4))).frame(width: 120, height: 70).probe("gradient")
                text.foregroundStyle(Color.blue.shadow(.inner(color: .white, radius: 1, y: 2))).frame(width: 120, height: 70).probe("inner")
            }
        }
        .frame(width: 520, height: 160)
        .background(Color.white)
    }

    /// The view's style with shadows on an iPhone (`ios/drawing/shadow-text-view`): the
    /// cells of `paint/shadow-text-view`, two to a row.
    public static let iOSShadowTextView = Fixture("ios/drawing/shadow-text-view", size: CGSize(width: 270, height: 330)) {
        let gradient = LinearGradient(colors: [.yellow, .red], startPoint: .leading, endPoint: .trailing)
        let text = Group { Text("Mask").font(.system(size: 40, weight: .bold)) }
        let colors: [Color] = [.blue, .red, .green, .orange, Color(white: 0.5), Color(red: 0.2, green: 0.4, blue: 0.6)]
        return VStack(spacing: 10) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 10) {
                    ForEach(row * 2..<row * 2 + 2, id: \.self) { index in
                        text.foregroundStyle(colors[index].shadow(.drop(radius: 3, y: 4))).frame(width: 120, height: 70).probe("drop\(index)")
                    }
                }
            }
            HStack(spacing: 10) {
                text.foregroundStyle(gradient.shadow(.drop(radius: 3, y: 4))).frame(width: 120, height: 70).probe("gradient")
                text.foregroundStyle(Color.blue.shadow(.inner(color: .white, radius: 1, y: 2))).frame(width: 120, height: 70).probe("inner")
            }
        }
        .frame(width: 270, height: 330)
        .background(Color.white)
    }.platform(.iOS)

    /// The same on an iPhone (`ios/drawing/shadow-text`).
    public static let iOSShadowText = Fixture("ios/drawing/shadow-text", size: CGSize(width: 270, height: 330)) {
        VStack(spacing: 10) {
            ForEach(0..<4, id: \.self) { row in
                HStack(spacing: 10) { shadowTextSamples(row * 2..<row * 2 + 2) }
            }
        }
        .frame(width: 270, height: 330)
        .background(Color.white)
    }.platform(.iOS)

    @MainActor @ViewBuilder static func shadowTextSamples(_ range: Range<Int>) -> some View {
        let gradient = LinearGradient(colors: [.yellow, .red], startPoint: .leading, endPoint: .trailing)
        let text = Text("Mask").font(.system(size: 40, weight: .bold))
        ForEach(Array(range), id: \.self) { index in
            Group {
                switch index {
                case 0: text.foregroundStyle(Color.blue.shadow(.drop(radius: 3, y: 4)))
                case 1: text.foregroundStyle(Color.blue.shadow(.inner(radius: 2, y: 2)))
                case 2: text.foregroundStyle(Color.blue.shadow(.drop(color: .red, radius: 0, x: 3, y: 3)))
                case 3: text.foregroundStyle(gradient.shadow(.drop(radius: 3, y: 4)))
                case 4: text.foregroundStyle(.shadow(.inner(color: .white, radius: 1, y: 2)))
                case 5: text.foregroundStyle(Color.teal.shadow(.inner(radius: 2, y: 2)).shadow(.drop(radius: 3, y: 4)))
                case 6: text.foregroundStyle(.secondary.shadow(.drop(radius: 3, y: 4)))
                default: text.foregroundStyle(Color.blue.opacity(0.4).shadow(.drop(radius: 3, y: 4)))
                }
            }
            .frame(width: 120, height: 70)
            .probe("text\(index)")
        }
    }

    public static let all: [Fixture] = [backgroundOverlay, shapes, clipping, systemColors, accent, accentKey, tint, tintStates, darkTintStates, iOSTintStates, iOSDarkTintStates, clippingForms, semanticStyles, styleLevels, layerForms, layerGuides, shadowStyles, iOSShadowStyles, styleBlends, shadowTargets, shadowBases, shadowText, shadowTextView, iOSShadowTargets, iOSShadowText, iOSShadowTextView]
}

/// A cell of `paint/style-blends`: the content, inset 6 pt, over a yellow and a cyan half.
private struct StyleBlendCell<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ZStack {
            HStack(spacing: 0) { Color.yellow; Color.cyan }
            content.padding(6)
        }
        .frame(width: 80, height: 60)
    }
}

/// A guide of the app's own for `paint/layer-guides`: a view's leading edge by default.
private enum LayerGuideColumn: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { context[.leading] }
}

private enum LayerGuide {
    static let column = HorizontalAlignment(LayerGuideColumn.self)
}

/// `cornerRadius(_:antialiased:)`, deprecated on Apple's side: reached through a protocol so the
/// fixtures build without the deprecation's diagnostic.
private protocol CornerClipping {
    func clip(_ content: AnyView, radius: CGFloat, antialiased: Bool) -> AnyView
}

private struct DeprecatedCornerClipping: CornerClipping {
    @available(*, deprecated)
    func clip(_ content: AnyView, radius: CGFloat, antialiased: Bool) -> AnyView {
        AnyView(content.cornerRadius(radius, antialiased: antialiased))
    }
}

private struct LegacyCorner: ViewModifier {
    var radius: CGFloat
    var antialiased = true
    func body(content: Content) -> some View {
        (DeprecatedCornerClipping() as any CornerClipping).clip(AnyView(content), radius: radius, antialiased: antialiased)
    }
}

/// One appearance's half of `paint/semantic-styles`.
private struct StyleLevelGrid: View {
    private var first: [AnyShapeStyle] {
        [AnyShapeStyle(.background.quaternary), AnyShapeStyle(.background.quinary), AnyShapeStyle(.fill.quinary), AnyShapeStyle(.separator.tertiary),
         AnyShapeStyle(.separator.quaternary), AnyShapeStyle(.separator.quinary), AnyShapeStyle(.link.tertiary), AnyShapeStyle(.link.quaternary),
         AnyShapeStyle(.link.quinary)]
    }
    private var plain: [AnyShapeStyle] {
        [AnyShapeStyle(.placeholder.tertiary), AnyShapeStyle(.windowBackground.tertiary), AnyShapeStyle(.windowBackground.quinary)]
    }
    private var grounds: [AnyShapeStyle] {
        [AnyShapeStyle(.background), AnyShapeStyle(.background.secondary), AnyShapeStyle(.background.tertiary)]
    }
    private var inks: [AnyShapeStyle] {
        [AnyShapeStyle(.foreground), AnyShapeStyle(.foreground.secondary), AnyShapeStyle(.foreground.quinary)]
    }

    private func cells(_ styles: [AnyShapeStyle]) -> some View {
        ForEach(0..<styles.count, id: \.self) { index in
            Rectangle().fill(styles[index]).frame(width: 36, height: 22)
        }
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) { cells(first) }
            HStack(spacing: 6) {
                cells(plain)
                HStack(spacing: 6) { cells(grounds) }.backgroundStyle(.blue)
                HStack(spacing: 6) { cells(inks) }.foregroundStyle(.red)
            }
        }
        .frame(width: 400, height: 70)
    }
}

private struct SemanticStyleGrid: View {
    private var rows: [[AnyShapeStyle]] {
        [
            [AnyShapeStyle(.foreground), AnyShapeStyle(.background), AnyShapeStyle(.tint), AnyShapeStyle(.fill), AnyShapeStyle(.separator),
             AnyShapeStyle(.link), AnyShapeStyle(.placeholder), AnyShapeStyle(.primary), AnyShapeStyle(.windowBackground)],
            [AnyShapeStyle(.foreground.secondary), AnyShapeStyle(.background.secondary), AnyShapeStyle(.tint.secondary), AnyShapeStyle(.fill.secondary),
             AnyShapeStyle(.separator.secondary), AnyShapeStyle(.link.secondary), AnyShapeStyle(.placeholder.secondary), AnyShapeStyle(.quinary),
             AnyShapeStyle(.windowBackground.secondary)],
            [AnyShapeStyle(.tint.tertiary), AnyShapeStyle(.tint.quaternary), AnyShapeStyle(.tint.opacity(0.5)), AnyShapeStyle(.fill.tertiary),
             AnyShapeStyle(.fill.quaternary), AnyShapeStyle(.background.tertiary), AnyShapeStyle(.foreground.tertiary), AnyShapeStyle(.foreground.quaternary),
             AnyShapeStyle(.foreground.quinary)],
        ]
    }

    var body: some View {
        VStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach(0..<9, id: \.self) { column in
                        Rectangle().fill(rows[row][column]).frame(width: 36, height: 22)
                    }
                }
            }
        }
        .frame(width: 400, height: 100)
    }
}
