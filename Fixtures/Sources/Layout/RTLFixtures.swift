// Right-to-left layout fixtures (sw-rtl, Docs/elements/Layout.md): `layoutDirection` set on a
// subtree mirrors every container's placements (stacks, Spacer, padding, frame alignment,
// ZStack, grids, a custom Layout), a left-to-right island inside stays as written, text and
// labels align to the leading (right) edge, shapes follow their `layoutDirectionBehavior` and a
// horizontal scroll view starts at its trailing end. (Controls were measured on a macOS 26.6
// golden whose control sizes the clone does not model; RTLTests holds them.)
import SwiftUI
import FixtureKit

/// A triangle pointing to the trailing edge: mirrored in a right-to-left layout by default.
struct ArrowShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// The same triangle declaring that it never mirrors.
struct FixedArrowShape: Shape {
    func path(in rect: CGRect) -> Path { ArrowShape().path(in: rect) }
    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
}

public enum RTLFixtures {
    static func box(_ color: Color, _ w: CGFloat, _ h: CGFloat) -> some View { color.frame(width: w, height: h) }

    public static let stacks = Fixture("layout/rtl-stacks", size: CGSize(width: 320, height: 260)) {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                box(.red, 40, 30).probe("a")
                box(.blue, 60, 30).probe("b")
                Spacer()
                box(.green, 30, 30).probe("c")
            }
            .probe("hstack")
            box(.orange, 50, 20).padding(.leading, 30).probe("padded")
            box(.purple, 40, 20).frame(width: 120, alignment: .leading).probe("framed")
            ZStack(alignment: .topLeading) {
                box(.gray, 100, 40).probe("zback")
                box(.black, 20, 20).probe("zfront")
            }
            .probe("zstack")
            HStack {
                box(.red, 30, 20).probe("ltrA")
                box(.blue, 30, 20).probe("ltrB")
            }
            .environment(\.layoutDirection, .leftToRight)
            .probe("island")
            Text("One").probe("text")
            box(.cyan, 30, 20).alignmentGuide(.leading) { _ in -10 }.probe("guided")
        }
        .frame(width: 300, alignment: .leading)
        .probe("vstack")
        .environment(\.layoutDirection, .rightToLeft)
    }

    public static let grid = Fixture("layout/rtl-grid", size: CGSize(width: 320, height: 220)) {
        VStack(spacing: 16) {
            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                GridRow {
                    box(.red, 40, 30).probe("a")
                    box(.blue, 60, 30).probe("b")
                    box(.green, 30, 30).probe("c")
                }
                GridRow {
                    box(.orange, 100, 30).gridCellColumns(2).probe("d")
                    box(.purple, 30, 30).probe("e")
                }
                GridRow {
                    box(.gray, 40, 30).gridColumnAlignment(.trailing).probe("f")
                }
            }
            .probe("grid")
            LazyVGrid(columns: [GridItem(.fixed(40)), GridItem(.fixed(40)), GridItem(.fixed(40))], spacing: 8) {
                box(.red, 40, 20).probe("l0")
                box(.blue, 40, 20).probe("l1")
                box(.green, 40, 20).probe("l2")
                box(.orange, 40, 20).probe("l3")
                box(.purple, 40, 20).probe("l4")
            }
            .frame(width: 200)
            .probe("lazy")
        }
        .environment(\.layoutDirection, .rightToLeft)
    }

    public static let text = Fixture("layout/rtl-text", size: CGSize(width: 260, height: 300)) {
        VStack(alignment: .leading, spacing: 8) {
            Text(TextMetricsRequests.paragraph).frame(width: 150).probe("leading")
            Text(TextMetricsRequests.paragraph).multilineTextAlignment(.trailing).frame(width: 150).probe("trailing")
            Text(TextMetricsRequests.paragraph).multilineTextAlignment(.center).frame(width: 150).probe("center")
            Label("One", systemImage: "star").probe("label")
            Text("Two").frame(width: 100, alignment: .leading).probe("framedText")
        }
        .environment(\.layoutDirection, .rightToLeft)
    }

    public static let shapes = Fixture("layout/rtl-shapes", size: CGSize(width: 300, height: 200)) {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ArrowShape().fill(.red).frame(width: 40, height: 30).probe("arrow")
                FixedArrowShape().fill(.blue).frame(width: 40, height: 30).probe("fixedArrow")
                Image(systemName: "arrow.right").probe("image")
                Image(systemName: "arrow.right").flipsForRightToLeftLayoutDirection(true).probe("flippedImage")
            }
            .probe("row")
            LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing).frame(width: 120, height: 20).probe("gradient")
            ZStack(alignment: .topLeading) {
                Color.clear.frame(width: 160, height: 40).probe("positionBox")
                box(.green, 20, 20).position(x: 30, y: 20).probe("positioned")
            }
            .frame(width: 160, height: 40)
            box(.orange, 20, 20).offset(x: 40).probe("offset")
        }
        .environment(\.layoutDirection, .rightToLeft)
    }

    /// Effects under a right-to-left layout: which of them mirror.
    public static let effects = Fixture("layout/rtl-effects", size: CGSize(width: 320, height: 420)) {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 30) {
                box(.orange, 20, 20).offset(x: 12).probe("offsetX")
                box(.red, 20, 20).offset(CGSize(width: 12, height: 4)).probe("offsetSize")
                box(.blue, 20, 20).offset(x: -12, y: 4).probe("offsetNegative")
                box(.green, 20, 20).transformEffect(CGAffineTransform(translationX: 12, y: 0)).probe("transform")
            }
            HStack(spacing: 30) {
                box(.orange, 30, 12).rotationEffect(.degrees(30)).probe("rotation")
                box(.red, 30, 12).rotationEffect(.degrees(30), anchor: .leading).probe("rotationLeading")
                box(.blue, 20, 20).scaleEffect(x: 2, y: 1, anchor: .leading).probe("scaleLeading")
                box(.green, 20, 20).scaleEffect(x: 2, y: 1, anchor: UnitPoint(x: 0, y: 0.5)).probe("scaleUnit")
            }
            HStack(spacing: 30) {
                box(.orange, 20, 20).shadow(color: .black, radius: 0, x: 8, y: 0).probe("shadow")
                box(.red, 30, 20).overlay(alignment: .leading) { box(.black, 8, 8) }.probe("overlay")
                box(.blue, 30, 20).overlay { box(.black, 8, 8).offset(x: 8) }.probe("overlayOffset")
                box(.green, 30, 20).mask(alignment: .leading) { box(.black, 16, 20) }.probe("mask")
            }
            HStack(spacing: 30) {
                box(.orange, 30, 20).rotation3DEffect(.degrees(45), axis: (x: 0, y: 0, z: 1), anchor: .leading).probe("turnZ")
                box(.red, 30, 20).projectionEffect(ProjectionTransform(CGAffineTransform(translationX: 12, y: 0))).probe("projection")
                box(.blue, 30, 20).visualEffect { content, _ in content.offset(x: 12) }.probe("visualOffset")
                box(.green, 30, 20).alignmentGuide(.leading) { _ in 10 }.probe("guide")
            }
            HStack(spacing: 30) {
                Rectangle().fill(.orange).frame(width: 30, height: 20).clipShape(Rectangle().offset(x: 10)).probe("shapeOffset")
                Rectangle().fill(.red).frame(width: 20, height: 20).position(x: 30, y: 10).frame(width: 60, height: 20).probe("position")
                Path { $0.addRect(CGRect(x: 0, y: 0, width: 10, height: 20)) }.fill(.blue).frame(width: 30, height: 20).probe("path")
                Canvas { context, size in context.fill(Path(CGRect(x: 0, y: 0, width: 10, height: size.height)), with: .color(.green)) }.frame(width: 30, height: 20).probe("canvas")
            }
            HStack(spacing: 30) {
                box(.orange, 30, 20).padding(.leading, 10).background(Color.gray).probe("padding")
                box(.red, 20, 20).frame(width: 50, alignment: .leading).background(Color.gray).probe("frame")
                RoundedRectangle(cornerRadius: 0).fill(.blue).frame(width: 30, height: 20).clipShape(UnevenRoundedRectangle(topLeadingRadius: 10)).probe("uneven")
                Circle().trim(from: 0, to: 0.25).stroke(.green, lineWidth: 4).frame(width: 24, height: 24).probe("trim")
            }
            HStack(spacing: 30) {
                box(.orange, 30, 12).transformEffect(CGAffineTransform(rotationAngle: 0.4)).probe("transformTurn")
                box(.red, 30, 12).modifier(FixtureSlide()).probe("geometryEffect")
                box(.blue, 30, 30).rotation3DEffect(.degrees(50), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0).probe("turnY")
                Image(systemName: "arrow.right").rotationEffect(.degrees(45)).probe("imageTurn")
            }
            HStack(spacing: 30) {
                Rectangle().offset(x: 10).fill(.orange).frame(width: 30, height: 20).probe("fixedOffset")
                Rectangle().rotation(.degrees(20)).fill(.red).frame(width: 30, height: 12).probe("fixedRotation")
                Rectangle().scale(x: 0.5, anchor: .leading).fill(.blue).frame(width: 30, height: 20).probe("fixedScale")
                Capsule().trim(from: 0, to: 0.3).stroke(.green, lineWidth: 4).frame(width: 40, height: 20).probe("fixedTrim")
            }
            HStack(spacing: 30) {
                FixtureSlab().offset(x: 10).fill(.orange).frame(width: 30, height: 20).probe("mirroredOffset")
                FixtureSlab().rotation(.degrees(20)).fill(.red).frame(width: 30, height: 12).probe("mirroredRotation")
                AnyShape(Rectangle().offset(x: 10)).fill(.blue).frame(width: 30, height: 20).probe("erasedOffset")
                FixtureSlab().trim(from: 0, to: 0.3).stroke(.green, lineWidth: 4).frame(width: 40, height: 20).probe("mirroredTrim")
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }

    /// Perspective under a right-to-left layout, pictured by `ImageRenderer` as
    /// `transform/perspective` is: the turns and a projection mirror with the layout.
    public static let perspective = Fixture("layout/rtl-perspective", size: CGSize(width: 320, height: 130)) {
        HStack(spacing: 40) {
            RTLCard().rotation3DEffect(.degrees(50), axis: (x: 0, y: 1, z: 0), anchor: .leading, perspective: 0.6).probe("leading")
            RTLCard().rotation3DEffect(.degrees(40), axis: (x: 1, y: 1, z: 0)).probe("diagonal")
            RTLCard().projectionEffect(RTLFixtures.keystone).probe("projection")
        }
        .environment(\.layoutDirection, .rightToLeft)
    }
    .rendersOffscreen()

    /// A projection that narrows the view towards its trailing edge and moves it 6 pt along x.
    static var keystone: ProjectionTransform {
        var projection = ProjectionTransform(CGAffineTransform(translationX: 6, y: 0))
        projection.m13 = 0.006
        return projection
    }

    public static let scroll = Fixture("layout/rtl-scroll", size: CGSize(width: 200, height: 80)) {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                box(.red, 50, 40).probe("s0")
                box(.blue, 50, 40).probe("s1")
                box(.green, 50, 40).probe("s2")
                box(.orange, 50, 40).probe("s3")
                box(.purple, 50, 40).probe("s4")
                box(.gray, 50, 40).probe("s5")
            }
            .probe("content")
        }
        .frame(width: 180, height: 60)
        .probe("scroll")
        .environment(\.layoutDirection, .rightToLeft)
    }

    public static let custom = Fixture("layout/rtl-custom", size: CGSize(width: 300, height: 120)) {
        FlowLayout {
            box(.red, 60, 20).probe("c0")
            box(.blue, 90, 20).probe("c1")
            box(.green, 50, 20).probe("c2")
            box(.orange, 70, 20).probe("c3")
            box(.purple, 40, 20).probe("c4")
        }
        .frame(width: 200)
        .probe("flow")
        .environment(\.layoutDirection, .rightToLeft)
    }

    /// The controls under a right-to-left layout direction: which of them mirror, and how.
    public static let controls = Fixture("layout/rtl-controls", size: CGSize(width: 360, height: 420)) {
        VStack(alignment: .leading, spacing: 10) {
            Toggle("Enabled", isOn: .constant(true)).probe("checkbox")
            Toggle("Enabled", isOn: .constant(true)).toggleStyle(.switch).probe("switch")
            Toggle("Enabled", isOn: .constant(false)).toggleStyle(.switch).probe("switchOff")
            Slider(value: .constant(0.25)).frame(width: 200).probe("slider")
            Slider(value: .constant(0.25)) { Text("Volume") }.frame(width: 260).probe("labelledSlider")
            Stepper("Count", value: .constant(1)).probe("stepper")
            Picker("Fruit", selection: .constant(1)) { Text("Apple").tag(1); Text("Banana").tag(2) }.probe("picker")
            Picker("Fruit", selection: .constant(1)) { Text("Apple").tag(1); Text("Banana").tag(2) }.pickerStyle(.segmented).frame(width: 220).probe("segmented")
            ProgressView(value: 0.25).frame(width: 200).probe("progress")
            DisclosureGroup("Fruit") { Text("Apple") }.frame(width: 200).probe("disclosure")
            Button("Save") {}.probe("button")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.layoutDirection, .rightToLeft)
        .probe("stack")
    }

    /// macOS text fields and segmented controls right to left: every field style, a prompt,
    /// a secure field, and segments of two and three. Captured twice: with the environment's
    /// direction (the golden) and under the system's right-to-left setting (Docs/elements/Layout.md).
    public static let fields = Fixture("layout/rtl-fields", size: CGSize(width: 360, height: 360)) {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Name", text: .constant("Hello")).frame(width: 200).probe("automatic")
            TextField("Name", text: .constant("Hello")).textFieldStyle(.roundedBorder).frame(width: 200).probe("rounded")
            #if !os(iOS)   // macOS-only API; the iOS builds render only ios/ fixtures
            TextField("Name", text: .constant("Hello")).textFieldStyle(.squareBorder).frame(width: 200).probe("square")
            #endif
            TextField("Name", text: .constant("Hello")).textFieldStyle(.plain).frame(width: 200).probe("plain")
            TextField("Placeholder", text: .constant("")).textFieldStyle(.roundedBorder).frame(width: 200).probe("prompt")
            SecureField("Name", text: .constant("Hello")).frame(width: 200).probe("secure")
            Picker("Fruit", selection: .constant(1)) { Text("Apple").tag(1); Text("Banana").tag(2); Text("Cherry").tag(3) }
                .pickerStyle(.segmented).frame(width: 300).probe("three")
            Picker("Fruit", selection: .constant(3)) { Text("Apple").tag(1); Text("Banana").tag(2); Text("Cherry").tag(3) }
                .pickerStyle(.segmented).labelsHidden().probe("lastSelected")
            Picker("Fruit", selection: .constant(1)) { Text("Apple").tag(1); Text("Banana").tag(2) }
                .pickerStyle(.palette).labelsHidden().probe("palette")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.layoutDirection, .rightToLeft)
        .probe("stack")
    }

    /// A columns form right to left: the labels' column and the controls change sides.
    public static let form = Fixture("layout/rtl-form", size: CGSize(width: 360, height: 320)) {
        Form {
            TextField("Name", text: .constant("Hello")).probe("field")
            Toggle("Enabled", isOn: .constant(true)).probe("toggle")
            Picker("Fruit", selection: .constant(1)) { Text("Apple").tag(1); Text("Banana").tag(2) }.probe("picker")
            Slider(value: .constant(0.25)) { Text("Volume") }.probe("slider")
            Stepper("Count", value: .constant(1)).probe("stepper")
            Button("Save") {}.probe("button")
            Text("Plain").probe("text")
        }
        .environment(\.layoutDirection, .rightToLeft)
        .probe("form")
    }

    /// iOS right to left, dark so that the slider's thumb shows.
    public static let iOSControls = Fixture("ios/dark/rtl-controls", size: CGSize(width: 320, height: 480)) {
        VStack {
            Text("Hello").probe("text")
            Toggle("Enabled", isOn: .constant(true)).probe("toggle")
            Toggle("Enabled", isOn: .constant(false)).probe("toggleOff")
            Button("OK") {}.probe("plain")
            TextField("Placeholder", text: .constant("Hello")).textFieldStyle(.roundedBorder).probe("rounded")
            Slider(value: .constant(0.25)).probe("slider")
            Slider(value: .constant(1)).frame(width: 121).probe("narrowOne")
            Stepper("Quantity: 3", value: .constant(3)).probe("stepper")
            Picker("Size", selection: .constant(1)) { Text("Small").tag(1); Text("Medium").tag(2) }.pickerStyle(.segmented).probe("segmented")
            ProgressView(value: 0.25).probe("progress")
        }
        .padding(.horizontal, 20)
        .environment(\.layoutDirection, .rightToLeft)
        .probe("stack")
    }.platform(.iOS).colorScheme(.dark)

    /// A macOS list right to left: rows, a section header, a detail row and disclosure groups.
    public static let list = Fixture("layout/rtl-list", size: CGSize(width: 320, height: 320)) {
        List {
            Text("Apple").probe("row1")
            Text("Banana").probe("row2")
            Section("Fruit") {
                Text("Cherry").probe("row3")
                HStack { Text("Detail").probe("detailLabel"); Spacer(); Text("Value").foregroundStyle(.secondary).probe("detailValue") }.probe("detailRow")
                DisclosureGroup("Fruits", isExpanded: .constant(true)) { Text("Shown").probe("shown") }.probe("open")
                DisclosureGroup("Vegetables") { Text("Hidden") }.probe("closed")
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .probe("list")
    }

    /// The iOS inset grouped list right to left, with the same rows.
    public static let iOSList = Fixture("ios/list/rtl", size: CGSize(width: 320, height: 480)) {
        List {
            Text("Apple").probe("row1")
            Text("Banana").probe("row2")
            Section("Fruit") {
                Text("Cherry").probe("row3")
                HStack { Text("Detail").probe("detailLabel"); Spacer(); Text("Value").foregroundStyle(.secondary).probe("detailValue") }.probe("detailRow")
                DisclosureGroup("Open", isExpanded: .constant(true)) { Text("Shown").probe("shown") }.probe("open")
                DisclosureGroup("Closed") { Text("Hidden") }.probe("closed")
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
        .probe("list")
    }.platform(.iOS)

    /// An iOS navigation stack right to left: the large title, a link row's chevron, a plain row.
    public static let iOSNavigation = Fixture("ios/nav/rtl", size: CGSize(width: 320, height: 480)) {
        NavigationStack {
            List {
                NavigationLink("Detail") { Text("Pushed") }.probe("link")
                Text("Row").probe("row")
            }
            .navigationTitle("Settings")
            .probe("list")
        }
        .environment(\.layoutDirection, .rightToLeft)
        .probe("nav")
    }.platform(.iOS)

    /// `list/styles` right to left: the inset, plain, bordered and sidebar styles.
    /// Under them a plain and an inset list whose row runs from edge to edge, for the far end.
    public static let listStyles = Fixture("layout/rtl-list-styles", size: CGSize(width: 320, height: 420)) {
        VStack(spacing: 8) {
            ListFixtures.stylesBody()
            List { HStack { Text("Apple").probe("plainNear"); Spacer(); Text("Banana").probe("plainFar") } }
                .listStyle(.plain).frame(height: 40).probe("plainWide")
            List { HStack { Text("Apple").probe("insetNear"); Spacer(); Text("Banana").probe("insetFar") } }
                .listStyle(.inset).frame(height: 40).probe("insetWide")
        }
        .environment(\.layoutDirection, .rightToLeft)
    }

    /// `ios/nav/subtitle` right to left: the subtitle under the large title.
    public static let iOSSubtitle = Fixture("ios/nav/rtl-subtitle", size: CGSize(width: 320, height: 480)) {
        NavigationStack {
            List {
                Text("Row").probe("row")
            }
            .navigationTitle("Settings")
            .navigationSubtitle("3 unread")
            .probe("list")
        }
        .environment(\.layoutDirection, .rightToLeft)
        .probe("nav")
    }.platform(.iOS)

    /// `ios/nav/subtitle-inline` right to left.
    public static let iOSSubtitleInline = Fixture("ios/nav/rtl-subtitle-inline", size: CGSize(width: 320, height: 300)) {
        NavigationStack {
            List { Text("Row").probe("row") }
                .navigationTitle("Settings")
                .navigationSubtitle("3 unread")
                #if canImport(SwiftUIWebCore) || os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .probe("list")
        }
        .environment(\.layoutDirection, .rightToLeft)
        .probe("nav")
    }.platform(.iOS)

    /// A pushed iOS screen right to left: the back button and the inline title.
    public static let iOSPush = Fixture(
        "ios/nav/rtl-push", size: CGSize(width: 320, height: 480),
        model: { IOSNavigationModel() },
        steps: [FixtureStep("push") { $0.path = [1] }]
    ) { model in
        NavigationStack(path: Binding(get: { model.path }, set: { model.path = $0 })) {
            List {
                NavigationLink("Detail", value: 1).probe("link")
            }
            .navigationTitle("Settings")
            .navigationDestination(for: Int.self) { _ in
                VStack { Text("Pushed").probe("pushed") }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .navigationTitle("Detail")
                    #if canImport(SwiftUIWebCore) || os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    #endif
                    .probe("detail")
            }
            .probe("list")
        }
        .environment(\.layoutDirection, .rightToLeft)
        .probe("nav")
    }.platform(.iOS)

    /// An iOS bar's items right to left: the inline title, leading and trailing items, a bottom bar.
    public static let iOSToolbar = Fixture("ios/nav/rtl-toolbar", size: CGSize(width: 320, height: 300)) {
        NavigationStack {
            Text("Content").frame(maxWidth: .infinity, maxHeight: .infinity).probe("content")
                .navigationTitle("Settings")
                #if canImport(SwiftUIWebCore) || os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button("All") {} }
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button {} label: { Image(systemName: "plus") }
                        Button {} label: { Image(systemName: "gear") }
                    }
                    ToolbarItemGroup(placement: .bottomBar) {
                        Button("First") {}
                        Spacer()
                        Button("Second") {}
                    }
                }
                #endif
        }
        .environment(\.layoutDirection, .rightToLeft)
        .probe("nav")
    }.platform(.iOS)

    /// Stroked shapes right to left: `stroke(style:)` and `stroke(lineWidth:)` make shapes, which
    /// are filled; whether they mirror as their base does shows with a wedge pointing one way.
    public static let stroked = Fixture("layout/rtl-stroked", size: CGSize(width: 240, height: 60)) {
        HStack(spacing: 20) {
            FixtureWedge().stroke(style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)).foregroundStyle(.blue).frame(width: 30, height: 30).probe("style")
            FixtureWedge().stroke(lineWidth: 3).fill(.red).frame(width: 30, height: 30).probe("width")
            FixtureWedge().stroke(.green, lineWidth: 3).frame(width: 30, height: 30).probe("view")
            FixtureWedge().fill(.orange).frame(width: 30, height: 30).probe("fill")
        }
        .padding(15)
        .environment(\.layoutDirection, .rightToLeft)
    }

    /// A radio group right to left: the buttons on the right of their titles' column.
    public static let radio = Fixture("layout/rtl-radio", size: CGSize(width: 240, height: 150)) {
        VStack(alignment: .leading, spacing: 10) {
            #if !os(iOS)   // macOS-only API (true on macOS, wasm and Linux); the iOS builds render only ios/ fixtures
            Picker("Fruit", selection: .constant(1)) { Text("Apple").tag(1); Text("Banana").tag(2) }.pickerStyle(.radioGroup).probe("radio")
            Picker("Fruit", selection: .constant(2)) { Text("Apple").tag(1); Text("Banana").tag(2) }.pickerStyle(.radioGroup).labelsHidden().probe("hidden")
            #endif
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.layoutDirection, .rightToLeft)
        .probe("stack")
    }

    public static let all: [Fixture] = [stacks, grid, text, shapes, scroll, custom, effects, perspective, controls, form, iOSControls, stroked, radio, list, iOSList, iOSNavigation, iOSToolbar, iOSPush, iOSSubtitle, iOSSubtitleInline, listStyles, fields]
}

/// A translation and a turn as a custom geometry effect (`layout/rtl-effects`).
struct FixtureSlide: GeometryEffect {
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(rotationAngle: 0.4).concatenating(CGAffineTransform(translationX: 10, y: 0)))
    }
}

/// A rectangle as a custom shape, which mirrors in a right-to-left layout as custom shapes do.
struct FixtureSlab: Shape {
    func path(in rect: CGRect) -> Path { Path(rect) }
}

/// An open wedge whose point is at the right edge in a left-to-right layout.
struct FixtureWedge: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        return path
    }
}

/// A card with a different colour at each corner, so a mirrored projection shows.
struct RTLCard: View {
    var body: some View {
        ZStack {
            Color.blue
            VStack(spacing: 0) {
                HStack(spacing: 0) { Color.red.frame(width: 16, height: 16); Spacer(minLength: 0); Color.green.frame(width: 16, height: 16) }
                Spacer(minLength: 0)
                HStack(spacing: 0) { Color.orange.frame(width: 16, height: 16); Spacer(minLength: 0); Color.black.frame(width: 16, height: 16) }
            }
            .environment(\.layoutDirection, .leftToRight)
        }
        .frame(width: 60, height: 60)
    }
}
