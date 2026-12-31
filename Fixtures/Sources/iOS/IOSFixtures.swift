// iOS fixtures (`ios/…`): rendered by Apple's SwiftUI in a UIKit window on Mac Catalyst
// (scripts/gen-goldens-ios.sh, decision 0013) and reproduced by the runtime's iOS platform
// profile. The iPad idiom shares its text styles and controls with iPhone.
import SwiftUI
import FixtureKit

public enum IOSFixtures {
    /// Every text style, the default font and the bold trait.
    public static let textStyles = Fixture("ios/text/styles", size: CGSize(width: 400, height: 460)) {
        VStack(alignment: .leading, spacing: 8) {
            Text("Hello").probe("default")
            Text("Large Title").font(.largeTitle).probe("largeTitle")
            Text("Title").font(.title).probe("title")
            Text("Title 2").font(.title2).probe("title2")
            Text("Title 3").font(.title3).probe("title3")
            Text("Headline").font(.headline).probe("headline")
            Text("Subheadline").font(.subheadline).probe("subheadline")
            Text("Body").font(.body).probe("body")
            Text("Callout").font(.callout).probe("callout")
            Text("Footnote").font(.footnote).probe("footnote")
            Text("Caption").font(.caption).probe("caption")
            Text("Caption 2").font(.caption2).probe("caption2")
            Text("Bold").bold().probe("bold")
        }
        .probe("stack")
    }.platform(.iOS)

    /// Default padding, stack spacing between texts and to plain views, the divider.
    public static let layoutBasics = Fixture("ios/layout/basics", size: CGSize(width: 320, height: 300)) {
        VStack(alignment: .leading, spacing: 0) {
            Text("Hello").probe("paddedText").padding().probe("padded")
            VStack { Text("One").probe("one"); Text("Two").probe("two") }.probe("textStack")
            VStack { Text("Hello").probe("textAboveBox"); Color.blue.frame(width: 40, height: 10).probe("box") }.probe("mixedStack")
            HStack { Text("One").probe("hOne"); Text("Two").probe("hTwo"); Color.red.frame(width: 10, height: 10).probe("hBox") }.probe("hStack")
            Divider().probe("divider")
        }
        .probe("stack")
    }.platform(.iOS)

    /// The switch: on, off, custom label, baseline next to plain text, hidden label, disabled.
    public static let toggle = Fixture("ios/toggle/basic", size: CGSize(width: 320, height: 300)) {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Enabled", isOn: .constant(true)).probe("on")
            Toggle("Enabled", isOn: .constant(false)).probe("off")
            Toggle(isOn: .constant(true)) { Text("Hg").probe("customText") }.probe("custom")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Toggle("Hg", isOn: .constant(true)).probe("baselineToggle")
                Text("Hg").probe("baselineText")
            }
            .probe("baselineRow")
            Toggle("Enabled", isOn: .constant(true)).labelsHidden().probe("hidden")
            Toggle("Enabled", isOn: .constant(true)).disabled(true).probe("disabled")
        }
        .probe("stack")
    }.platform(.iOS)

    /// Button styles: the plain default, bordered, prominent, borderless, disabled, destructive.
    /// ContentUnavailableView on an iPhone (sw-content-unavailable): the symbol above the
    /// title, the column centred vertically; inside a list and a navigation stack too.
    public static let unavailable = Fixture("ios/unavailable/basic", size: CGSize(width: 320, height: 568)) {
        VStack(spacing: 0) {
            ContentUnavailableView("No Mail", systemImage: "tray", description: Text("Try again later.")).frame(height: 260).probe("titled")
            List {
                ContentUnavailableView("No Items", systemImage: "tray").probe("inList")
            }
            .frame(height: 150)
            .probe("list")
            ContentUnavailableView.search.frame(height: 158).probe("search")
        }
    }.platform(.iOS)

    /// ContentUnavailableView's own sizes on an iPhone (2026-12-23): each column at its ideal
    /// height, with the icon, title, description and action probed.
    public static let unavailableSizes = Fixture("ios/unavailable/sizes", size: CGSize(width: 320, height: 640)) {
        VStack(spacing: 0) {
            ContentUnavailableView {
                Label { Text("No Items").probe("labelTitle") } icon: { Image(systemName: "tray").probe("labelIcon") }
            }
            .fixedSize(horizontal: false, vertical: true).probe("label")
            ContentUnavailableView {
                Label { Text("No Mail").probe("describedTitle") } icon: { Image(systemName: "tray").probe("describedIcon") }
            } description: {
                Text("Try again later.").probe("describedDescription")
            }
            .fixedSize(horizontal: false, vertical: true).probe("described")
            ContentUnavailableView {
                Label { Text("Nothing Here").probe("actionsTitle") } icon: { Image(systemName: "tray").probe("actionsIcon") }
            } description: {
                Text("Add one.").probe("actionsDescription")
            } actions: {
                Button("Retry") {}.probe("actionsButton")
            }
            .fixedSize(horizontal: false, vertical: true).probe("actions")
            Spacer(minLength: 0)
        }
        .probe("stack")
    }.platform(.iOS)

    public static let button = Fixture("ios/button/basic", size: CGSize(width: 320, height: 320)) {
        VStack(alignment: .leading, spacing: 12) {
            Button("OK") {}.probe("plain")
            Button("Bordered") {}.buttonStyle(.bordered).probe("bordered")
            Button("Prominent") {}.buttonStyle(.borderedProminent).probe("prominent")
            Button("Borderless") {}.buttonStyle(.borderless).probe("borderless")
            Button("Disabled") {}.buttonStyle(.bordered).disabled(true).probe("disabled")
            Button("Delete", role: .destructive) {}.probe("destructive")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Button("OK") {}.probe("rowButton")
                Text("Hg").probe("rowText")
            }
            .probe("row")
        }
        .probe("stack")
    }.platform(.iOS)

    /// Slider: plain, with a label, stepped, disabled.
    public static let slider = Fixture("ios/slider/basic", size: CGSize(width: 320, height: 220)) {
        VStack(alignment: .leading, spacing: 12) {
            Slider(value: .constant(0.5)).probe("half")
            Slider(value: .constant(0)).probe("zero")
            Slider(value: .constant(0.5)) { Text("Volume") }.probe("labelled")
            Slider(value: .constant(50), in: 0...100, step: 10).probe("stepped")
            Slider(value: .constant(0.5)).disabled(true).probe("disabled")
            Slider(value: .constant(0.5)).frame(width: 120).probe("narrow")
        }
        .probe("stack")
    }.platform(.iOS)

    /// Stepper: labelled, hidden label, disabled, next to text.
    public static let stepper = Fixture("ios/stepper/basic", size: CGSize(width: 320, height: 200)) {
        VStack(alignment: .leading, spacing: 12) {
            Stepper("Quantity: 3", value: .constant(3)).probe("labelled")
            Stepper("Quantity: 3", value: .constant(3)).labelsHidden().probe("hidden")
            Stepper("Quantity: 3", value: .constant(3)).disabled(true).probe("disabled")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Hg").probe("rowText")
                Stepper("Hg", value: .constant(3)).probe("rowStepper")
            }
            .probe("row")
        }
        .probe("stack")
    }.platform(.iOS)

    /// TextField: the plain default, rounded border, empty with placeholder, secure, in a row.
    public static let textField = Fixture("ios/textfield/basic", size: CGSize(width: 320, height: 240)) {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Placeholder", text: .constant("Hello")).probe("plain")
            TextField("Placeholder", text: .constant("Hello")).textFieldStyle(.roundedBorder).probe("rounded")
            TextField("Placeholder", text: .constant("")).textFieldStyle(.roundedBorder).probe("roundedEmpty")
            SecureField("Password", text: .constant("secret")).textFieldStyle(.roundedBorder).probe("secure")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Name").probe("rowLabel")
                TextField("Placeholder", text: .constant("Hello")).textFieldStyle(.roundedBorder).probe("rowField")
            }
            .probe("row")
        }
        .probe("stack")
    }.platform(.iOS)

    /// The palette style outside a menu (iOS 27.2), beside the segmented style with the same options.
    public static let pickerPalette = Fixture("ios/picker/palette", size: CGSize(width: 320, height: 200)) {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Size", selection: .constant(2)) {
                Text("Small").tag(1); Text("Medium").tag(2); Text("Large").tag(3)
            }
            .pickerStyle(.palette)
            .probe("palette")
            Picker("Size", selection: .constant(1)) {
                Text("Small").tag(1); Text("Medium").tag(2)
            }
            .pickerStyle(.palette)
            .frame(width: 160)
            .probe("paletteNarrow")
            Picker("Size", selection: .constant(2)) {
                Text("Small").tag(1); Text("Medium").tag(2); Text("Large").tag(3)
            }
            .pickerStyle(.segmented)
            .probe("segmented")
        }
        .probe("stack")
    }.platform(.iOS)

    /// Picker: the menu default, segmented, hidden label.
    public static let picker = Fixture("ios/picker/basic", size: CGSize(width: 320, height: 240)) {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Fruit", selection: .constant(1)) {
                Text("Apple").tag(1); Text("Banana").tag(2); Text("Cherry").tag(3)
            }
            .probe("menu")
            Picker("Fruit", selection: .constant(2)) {
                Text("Apple").tag(1); Text("Banana").tag(2); Text("Cherry").tag(3)
            }
            .labelsHidden()
            .probe("menuHidden")
            Picker("Size", selection: .constant(2)) {
                Text("Small").tag(1); Text("Medium").tag(2); Text("Large").tag(3)   // segment titles are not views on iOS: no probes
            }
            .pickerStyle(.segmented)
            .probe("segmented")
            Picker("Size", selection: .constant(1)) {
                Text("Small").tag(1); Text("Medium").tag(2)
            }
            .pickerStyle(.segmented)
            .frame(width: 160)
            .probe("segmentedNarrow")
        }
        .probe("stack")
    }.platform(.iOS)

    /// A settings screen: the controls the landing page demonstrates in the iOS look.
    public static let settings = Fixture("ios/controls/settings", size: CGSize(width: 320, height: 480)) {
        VStack(alignment: .leading, spacing: 16) {
            Text("Settings").font(.largeTitle).bold().probe("title")
            Toggle("Wi-Fi", isOn: .constant(true)).probe("wifi")
            Toggle("Bluetooth", isOn: .constant(false)).probe("bluetooth")
            VStack(alignment: .leading, spacing: 4) {
                Text("Volume").font(.subheadline).probe("volumeLabel")
                Slider(value: .constant(0.6)).probe("volume")
            }
            Stepper("Quantity: 3", value: .constant(3)).probe("quantity")
            Picker("Size", selection: .constant(2)) { Text("Small").tag(1); Text("Medium").tag(2); Text("Large").tag(3) }
                .pickerStyle(.segmented)
                .probe("size")
            TextField("Name", text: .constant("")).textFieldStyle(.roundedBorder).probe("name")
            Button("Save") {}.buttonStyle(.borderedProminent).probe("save")
        }
        .padding()
        .probe("screen")
    }.platform(.iOS)

    /// A grouped form: sections with headers, the rows the settings screen uses.
    public static let form = Fixture("ios/form/basic", size: CGSize(width: 320, height: 520)) {
        Form {
            Section("Account") {
                TextField("Name", text: .constant("Ada")).probe("name")
                Toggle("Notifications", isOn: .constant(true)).probe("toggle")
            }
            Section("Preferences") {
                Picker("Flavour", selection: .constant("Vanilla")) {
                    Text("Vanilla").tag("Vanilla"); Text("Chocolate").tag("Chocolate")
                }
                .probe("picker")
                Stepper("Quantity: 3", value: .constant(3)).probe("stepper")
                Slider(value: .constant(0.5)) { Text("Volume") }.probe("slider")
                Button("Save") {}.probe("button")
            }
        }
        .probe("form")
    }.platform(.iOS)

    /// A list: plain rows, a section with a header, a row with a detail on the right.
    public static let list = Fixture("ios/list/basic", size: CGSize(width: 320, height: 400)) {
        List {
            Text("Apple").probe("row1")
            Text("Banana").probe("row2")
            Section("Fruit") {
                Text("Cherry").probe("row3")
                HStack { Text("Detail").probe("detailLabel"); Spacer(); Text("Value").foregroundStyle(.secondary).probe("detailValue") }.probe("detailRow")
            }
        }
        .probe("list")
    }.platform(.iOS)

    /// The same rows in the plain list style.
    public static let listPlain = Fixture("ios/list/plain", size: CGSize(width: 320, height: 300)) {
        List {
            Text("Apple").probe("row1")
            Text("Banana").probe("row2")
            Section("Fruit") { Text("Cherry").probe("row3") }
        }
        .listStyle(.plain)
        .probe("list")
    }.platform(.iOS)

    /// A navigation stack with a large title over a list.
    public static let navigation = Fixture("ios/nav/basic", size: CGSize(width: 320, height: 480)) {
        NavigationStack {
            List {
                NavigationLink("Detail") { Text("Pushed") }.probe("link")
                Text("Row").probe("row")
            }
            .navigationTitle("Settings")
            .probe("list")
        }
        .probe("nav")
    }.platform(.iOS)

    /// The same with an inline title.
    public static let navigationInline = Fixture("ios/nav/inline", size: CGSize(width: 320, height: 300)) {
        NavigationStack {
            List { Text("Row").probe("row") }
                .navigationTitle("Settings")
                #if canImport(SwiftUIWebCore) || os(iOS)   // iOS-only API: Apple's macOS SwiftUI lacks it
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .probe("list")
        }
        .probe("nav")
    }.platform(.iOS)

    /// Behaviour: a push through the path binding shows the detail under its own bar with a
    /// back button carrying the previous title; a pop returns to the root.
    public static let navigationPush = Fixture(
        "ios/nav/push", size: CGSize(width: 320, height: 480),
        model: { IOSNavigationModel() },
        steps: [FixtureStep("push") { $0.path = [1] }, FixtureStep("pop") { $0.path = [] }]
    ) { model in
        NavigationStack(path: Binding(get: { model.path }, set: { model.path = $0 })) {
            List {
                NavigationLink("Detail", value: 1).probe("link")
                Text("Row").probe("row")
            }
            .navigationTitle("Settings")
            .navigationDestination(for: Int.self) { _ in
                List { Text("Pushed").probe("pushed") }
                    .navigationTitle("Detail")
                    .probe("detail")
            }
            .probe("list")
        }
        .probe("nav")
    }.platform(.iOS)

    /// A stack that starts with a path: the pushed screen, its bar and back button from the first frame.
    public static let navigationStartPath = Fixture(
        "ios/nav/start-path", size: CGSize(width: 320, height: 480),
        model: { () -> IOSNavigationModel in let model = IOSNavigationModel(); model.path = [1]; return model },
        steps: [FixtureStep("pop") { $0.path = [] }]
    ) { model in
        NavigationStack(path: Binding(get: { model.path }, set: { model.path = $0 })) {
            List {
                NavigationLink("Detail", value: 1)
                Text("Row")
            }
            .navigationTitle("Settings")
            .navigationDestination(for: Int.self) { _ in
                List { Text("Pushed").probe("pushed") }
                    .navigationTitle("Detail")
                    .probe("detail")
            }   // no probes: a covered root that was never shown has no frame or rows yet, ours has
        }
        .probe("nav")
    }.platform(.iOS)

    /// The pushed screen with an inline title over plain content.
    public static let navigationPushInline = Fixture(
        "ios/nav/push-inline", size: CGSize(width: 320, height: 480),
        model: { IOSNavigationModel() },
        steps: [FixtureStep("push") { $0.path = [1] }, FixtureStep("pop") { $0.path = [] }]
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
        .probe("nav")
    }.platform(.iOS)

    /// The pushed screen hides its back button and has no title of its own.
    public static let navigationPushNoBack = Fixture(
        "ios/nav/push-noback", size: CGSize(width: 320, height: 480),
        model: { IOSNavigationModel() },
        steps: [FixtureStep("push") { $0.path = [1] }, FixtureStep("pop") { $0.path = [] }]
    ) { model in
        NavigationStack(path: Binding(get: { model.path }, set: { model.path = $0 })) {
            List {
                NavigationLink("Detail", value: 1).probe("link")
            }
            .navigationTitle("Settings")
            .navigationDestination(for: Int.self) { _ in
                VStack { Text("Pushed").probe("pushed") }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .navigationBarBackButtonHidden()
                    .probe("detail")
            }
            .probe("list")
        }
        .probe("nav")
    }.platform(.iOS)

    /// Sizing: a stack with a small root and no title, next to plain text.
    public static let navigationSizing = Fixture("ios/nav/sizing", size: CGSize(width: 320, height: 300)) {
        VStack(spacing: 8) {
            NavigationStack { Text("Small").probe("small") }.probe("navText")
            Text("Row").probe("below")
        }
        .probe("stack")
    }.platform(.iOS)

    /// Behaviour: scrolling under a large title collapses the bar (a plain scroll view of rows).
    public static let navigationScroll = Fixture(
        "ios/nav/scroll", size: CGSize(width: 320, height: 400),
        model: { IOSScrollModel() },
        steps: [
            FixtureStep("row1") { $0.target = 1 },       // 40 pt: the bar stays large, the content slides under it
            FixtureStep("row8") { $0.target = 8 },       // far: the bar collapses to the inline one and the content grows
        ]
    ) { model in
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(0..<20, id: \.self) { index in
                            Text("Row").frame(maxWidth: .infinity, alignment: .leading).frame(height: 40).probe("row\(index)").id(index)
                        }
                    }
                    .probe("content")
                }
                .navigationTitle("Settings")
                .probe("scroll")
                .onChange(of: model.target) { _, target in
                    if let target { withAnimation { proxy.scrollTo(target, anchor: .top) } }
                }
            }
        }
        .probe("nav")
    }.platform(.iOS)

    /// Behaviour: a `List` under a large title scrolls under the bar and collapses it.
    public static let navigationListScroll = Fixture(
        "ios/nav/list-scroll", size: CGSize(width: 320, height: 400),
        model: { IOSScrollModel() },
        steps: [
            FixtureStep("row1") { $0.target = 1 },
            FixtureStep("row8") { $0.target = 8 },
        ]
    ) { model in
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    ForEach(0..<20, id: \.self) { index in
                        Text("Row").probe("row\(index)").id(index)
                    }
                }
                .navigationTitle("Settings")
                .probe("list")
                .onChange(of: model.target) { _, target in
                    if let target { withAnimation { proxy.scrollTo(target, anchor: .top) } }
                }
            }
        }
        .probe("nav")
    }.platform(.iOS)

    /// A list's scrollTo from the expanded large title: the row's cell lands under the collapsed bar.
    public static let navigationListScrollFar = Fixture(
        "ios/nav/list-scroll-far", size: CGSize(width: 320, height: 400),
        model: { IOSScrollModel() },
        steps: [FixtureStep("row3") { $0.target = 3 }]
    ) { model in
        NavigationStack {
            ScrollViewReader { proxy in
                List {
                    ForEach(0..<20, id: \.self) { index in
                        Text("Row").probe("row\(index)").id(index)
                    }
                }
                .navigationTitle("Settings")
                .probe("list")
                .onChange(of: model.target) { _, target in
                    if let target { withAnimation { proxy.scrollTo(target, anchor: .top) } }
                }
            }
        }
        .probe("nav")
    }.platform(.iOS)

    /// Behaviour: a scroll view ignoring the top safe area under a large title fills the whole
    /// stack, its content starting under the bar.
    public static let navigationIgnores = Fixture(
        "ios/nav/ignores", size: CGSize(width: 320, height: 400),
        model: { IOSScrollModel() },
        steps: [FixtureStep("row8") { $0.target = 8 }]
    ) { model in
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(0..<20, id: \.self) { index in
                            Text("Row").frame(maxWidth: .infinity, alignment: .leading).frame(height: 40).probe("row\(index)").id(index)
                        }
                    }
                    .probe("content")
                }
                .ignoresSafeArea(edges: .top)
                .navigationTitle("Settings")
                .probe("scroll")
                .onChange(of: model.target) { _, target in
                    if let target { withAnimation { proxy.scrollTo(target, anchor: .top) } }
                }
            }
        }
        .probe("nav")
    }.platform(.iOS)

    /// `navigationSubtitle` under a large title, over a list: the bar grows by the subtitle's line.
    public static let navigationSubtitle = Fixture("ios/nav/subtitle", size: CGSize(width: 320, height: 480)) {
        NavigationStack {
            List {
                Text("Row").probe("row")
            }
            .navigationTitle("Settings")
            .navigationSubtitle("3 unread")
            .probe("list")
        }
        .probe("nav")
    }.platform(.iOS)

    /// `navigationSubtitle` under an inline title.
    public static let navigationSubtitleInline = Fixture("ios/nav/subtitle-inline", size: CGSize(width: 320, height: 300)) {
        NavigationStack {
            List { Text("Row").probe("row") }
                .navigationTitle("Settings")
                .navigationSubtitle("3 unread")
                #if canImport(SwiftUIWebCore) || os(iOS)   // iOS-only API: Apple's macOS SwiftUI lacks it
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .probe("list")
        }
        .probe("nav")
    }.platform(.iOS)

    /// Behaviour: scrolling under a large title with a subtitle collapses both into the inline bar.
    public static let navigationSubtitleScroll = Fixture(
        "ios/nav/subtitle-scroll", size: CGSize(width: 320, height: 400),
        model: { IOSScrollModel() },
        steps: [
            FixtureStep("row1") { $0.target = 1 },
            FixtureStep("row2") { $0.target = 2 },
            FixtureStep("row8") { $0.target = 8 },
        ]
    ) { model in
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(0..<20, id: \.self) { index in
                            Text("Row").frame(maxWidth: .infinity, alignment: .leading).frame(height: 40).probe("row\(index)").id(index)
                        }
                    }
                    .probe("content")
                }
                .navigationTitle("Settings")
                .navigationSubtitle("3 unread")
                .probe("scroll")
                .onChange(of: model.target) { _, target in
                    if let target { withAnimation { proxy.scrollTo(target, anchor: .top) } }
                }
            }
        }
        .probe("nav")
    }.platform(.iOS)

    /// Section separators in the plain style: default, hidden, tinted, tinted on the bottom edge.
    public static let listSectionSeparators = Fixture("ios/list/section-separators", size: CGSize(width: 320, height: 600)) {
        List {
            Section("Fruit") { Text("Apple").probe("a1"); Text("Apple").probe("a2") }
            Section("Fruit") { Text("Apple").probe("b1") }
                .listSectionSeparator(.hidden)
            Section("Fruit") { Text("Apple").probe("c1") }
                .listSectionSeparatorTint(Color.red)
            Section("Fruit") { Text("Apple").probe("d1") }
                .listSectionSeparatorTint(Color.blue, edges: .bottom)
        }
        .listStyle(.plain)
        .probe("list")
    }.platform(.iOS)

    /// Hidden on one edge, and a tint on the top edge.
    public static let listSectionSeparatorEdges = Fixture("ios/list/section-separator-edges", size: CGSize(width: 320, height: 600)) {
        List {
            Section("Fruit") { Text("Apple").probe("e1") }
                .listSectionSeparator(.hidden, edges: .top)
            Section("Fruit") { Text("Apple").probe("f1") }
                .listSectionSeparator(.hidden, edges: .bottom)
            Section("Fruit") { Text("Apple").probe("g1") }
                .listSectionSeparatorTint(Color.green, edges: .top)
            Section("Fruit") { Text("Apple").probe("h1") }
        }
        .listStyle(.plain)
        .probe("list")
    }.platform(.iOS)

    /// A section's last row with its own separator settings against the section's (plain style).
    public static let listSectionSeparatorRows = Fixture("ios/list/section-separator-rows", size: CGSize(width: 320, height: 600)) {
        List {
            Section("Fruit") { Text("Apple").probe("a1").listRowSeparatorTint(Color.red) }
                .listSectionSeparatorTint(Color.blue)
            Section("Fruit") { Text("Apple").probe("b1").listRowSeparatorTint(Color.red) }
            Section("Fruit") { Text("Apple").probe("c1").listRowSeparator(.hidden) }
                .listSectionSeparatorTint(Color.green)
            Section("Fruit") { Text("Apple").probe("d1").listRowSeparatorTint(Color.red) }
                .listSectionSeparator(.hidden)
            Section("Fruit") { Text("Apple").probe("e1").listRowSeparator(.hidden, edges: .top) }
                .listSectionSeparator(.visible)
        }
        .listStyle(.plain)
        .probe("list")
    }.platform(.iOS)

    /// Separators asked for outright: `.visible` on a section or on its first row draws the line
    /// above the first row too, and a section's `.visible` overrides its rows' settings.
    public static let listSectionSeparatorVisible = Fixture("ios/list/section-separator-visible", size: CGSize(width: 320, height: 680)) {
        List {
            Section("Fruit") { Text("Apple").probe("a1"); Text("Apple").probe("a2") }
                .listSectionSeparator(.visible)
            Section("Fruit") { Text("Apple").probe("b1").listRowSeparatorTint(Color.red) }
                .listSectionSeparator(.visible)
            Section("Fruit") { Text("Apple").probe("c1") }
                .listSectionSeparator(.visible, edges: .bottom)
            Section("Fruit") { Text("Apple").probe("d1").listRowSeparator(.hidden) }
                .listSectionSeparator(.visible)
            Section("Fruit") { Text("Apple").probe("e1").listRowSeparator(.visible) }
        }
        .listStyle(.plain)
        .probe("list")
    }.platform(.iOS)

    /// `.visible` asked of a card's first and last rows, where the inset grouped style draws no line.
    public static let listSeparatorVisibleGrouped = Fixture("ios/list/separator-visible-grouped", size: CGSize(width: 320, height: 600)) {
        List {
            Section("Fruit") { Text("Apple").probe("a1").listRowSeparator(.visible); Text("Apple").probe("a2") }
            Section("Fruit") { Text("Apple").probe("b1"); Text("Apple").probe("b2").listRowSeparator(.visible) }
            Section("Fruit") { Text("Apple").probe("c1").listRowSeparator(.visible) }
                .listSectionSeparator(.visible)
        }
        .probe("list")
    }.platform(.iOS)

    /// `.visible` on the first and last rows of a plain list without sections.
    public static let listSeparatorVisiblePlain = Fixture("ios/list/separator-visible-plain", size: CGSize(width: 320, height: 300)) {
        List {
            Text("Apple").probe("r0").listRowSeparator(.visible)
            Text("Apple").probe("r1")
            Text("Apple").probe("r2").listRowSeparator(.visible)
        }
        .listStyle(.plain)
        .probe("list")
    }.platform(.iOS)

    /// The tint of a section's top line: from the section, from the row, and both.
    public static let listSectionSeparatorTopTint = Fixture("ios/list/section-separator-top-tint", size: CGSize(width: 320, height: 520)) {
        List {
            Section("Fruit") { Text("Apple").probe("a1") }
                .listSectionSeparator(.visible)
                .listSectionSeparatorTint(Color.red, edges: .top)
            Section("Fruit") { Text("Apple").probe("b1").listRowSeparator(.visible).listRowSeparatorTint(Color.blue, edges: .top) }
            Section("Fruit") { Text("Apple").probe("c1").listRowSeparator(.visible).listRowSeparatorTint(Color.blue) }
                .listSectionSeparatorTint(Color.green)
            Section("Fruit") { Text("Apple").probe("d1") }
                .listSectionSeparator(.visible)
                .listSectionSeparatorTint(Color.green)
        }
        .listStyle(.plain)
        .probe("list")
    }.platform(.iOS)

    /// Which edge's tint colours which line: a tint on one edge only, from the section and
    /// from the row.
    public static let listSectionSeparatorTintEdges = Fixture("ios/list/section-separator-tint-edges", size: CGSize(width: 320, height: 520)) {
        List {
            Section("Fruit") { Text("Apple").probe("e1").listRowSeparator(.visible) }
                .listSectionSeparatorTint(Color.green, edges: .bottom)
            Section("Fruit") { Text("Apple").probe("f1").listRowSeparator(.visible) }
                .listSectionSeparatorTint(Color.green, edges: .top)
            Section("Fruit") { Text("Apple").probe("g1") }
                .listSectionSeparator(.visible)
                .listSectionSeparatorTint(Color.red, edges: .bottom)
            Section("Fruit") { Text("Apple").probe("h1").listRowSeparator(.visible).listRowSeparatorTint(Color.blue, edges: .bottom) }
        }
        .listStyle(.plain)
        .probe("list")
    }.platform(.iOS)

    /// The same questions on inset grouped cards, and a section tint without `.visible`.
    public static let listSectionTintEdgesGrouped = Fixture("ios/list/section-tint-edges-grouped", size: CGSize(width: 320, height: 520)) {
        List {
            Section("Fruit") { Text("Apple").probe("i1") }
                .listSectionSeparator(.visible)
                .listSectionSeparatorTint(Color.red, edges: .top)
            Section("Fruit") { Text("Apple").probe("j1") }
                .listSectionSeparator(.visible)
                .listSectionSeparatorTint(Color.red, edges: .bottom)
            Section("Fruit") { Text("Apple").probe("k1").listRowSeparator(.visible).listRowSeparatorTint(Color.blue, edges: .top) }
            Section("Fruit") { Text("Apple").probe("l1"); Text("Apple").probe("l2") }
                .listSectionSeparatorTint(Color.green)
        }
        .probe("list")
    }.platform(.iOS)

    /// `listSectionSeparator(.visible)` and tints on inset grouped cards.
    public static let listSectionVisibleGrouped = Fixture("ios/list/section-visible-grouped", size: CGSize(width: 320, height: 600)) {
        List {
            Section("Fruit") { Text("Apple").probe("a1"); Text("Apple").probe("a2") }
                .listSectionSeparator(.visible)
            Section("Fruit") { Text("Apple").probe("b1") }
                .listSectionSeparator(.visible)
                .listSectionSeparatorTint(Color.red)
            Section("Fruit") { Text("Apple").probe("c1").listRowSeparator(.visible).listRowSeparatorTint(Color.blue) }
        }
        .probe("list")
    }.platform(.iOS)

    /// Group boxes in a stack on iOS: the card around the label and the content, the label's
    /// font, the content's column, a box in a box, and the distances to their neighbours.
    public static let groupBoxStack = Fixture("ios/groupbox/stack", size: CGSize(width: 320, height: 720)) {
        VStack {
            Text("Above").probe("above")
            GroupBox { Text("Inside").probe("inside") } label: { Text("Settings").probe("label") }.probe("titled")
            GroupBox {
                Text("Plain content").probe("plainContent")
                Text("Two").probe("two")
            }
            .probe("plain")
            GroupBox {
                Toggle("Enabled", isOn: .constant(true)).probe("toggle")
                Text("Second").probe("second")
            } label: { Text("Rows").probe("rowsLabel") }
            .probe("rows")
            GroupBox {
                GroupBox {
                    Text("Nested").probe("nested")
                    GroupBox { Text("Deep").probe("deep") }.probe("third")
                } label: { Text("Inner").probe("innerLabel") }
                .probe("inner")
            } label: { Text("Outer").probe("outerLabel") }
            .probe("outer")
            Text("Below").probe("below")
        }
        .padding()
        .probe("stack")
    }.platform(.iOS)

    /// Dividers on iOS: in a column, in a row, and at a set width.
    public static let dividerBasic = Fixture("ios/divider/basic", size: CGSize(width: 320, height: 240)) {
        VStack {
            Text("Above").probe("above")
            Divider().probe("h")
            Text("Below").probe("below")
            HStack {
                Text("Left").probe("left")
                Divider().probe("v")
                Text("Right").probe("right")
            }
            .frame(height: 40)
            .probe("row")
            Divider().frame(width: 100).probe("short")
        }
        .padding()
        .probe("stack")
    }.platform(.iOS)

    public static let dividerDark = Fixture("ios/dark/divider", size: CGSize(width: 320, height: 120)) {
        VStack {
            Text("Above").probe("above")
            Divider().probe("h")
            Text("Below").probe("below")
        }
        .padding()
        .probe("stack")
    }.platform(.iOS).colorScheme(.dark)

    /// `layout/fixed-stack-cross` on iOS.
    public static let fixedStackCross = Fixture("ios/layout/fixed-stack-cross", size: CGSize(width: 460, height: 360)) {
        // 170 high so that the column, 168.5 with iOS's half-point dividers, starts on a pixel.
        LayoutFixtures.fixedStackCrossBody().frame(height: 170, alignment: .top)
    }.platform(.iOS)

    /// `layout/padding-default` on iOS: the default length on an iPhone.
    public static let paddingDefault = Fixture("ios/layout/padding-default", size: CGSize(width: 200, height: 100)) {
        LayoutFixtures.paddingDefaultBody()
    }.platform(.iOS)

    /// `layout/padding-edges` on iOS.
    public static let paddingEdges = Fixture("ios/layout/padding-edges", size: CGSize(width: 200, height: 100)) {
        LayoutFixtures.paddingEdgesBody()
    }.platform(.iOS)

    /// `layout/padding-forms` on iOS.
    public static let paddingForms = Fixture("ios/layout/padding-forms", size: CGSize(width: 440, height: 300)) {
        LayoutFixtures.paddingFormsBody()
    }.platform(.iOS)

    /// `layout/container-relative-frame` on iOS.
    public static let containerRelativeFrame = Fixture("ios/layout/container-relative-frame", size: CGSize(width: 400, height: 380)) {
        LayoutFixtures.containerRelativeFrameBody()
    }.platform(.iOS)

    /// `paint/layer-forms` on iOS.
    public static let layerForms = Fixture("ios/paint/layer-forms", size: CGSize(width: 520, height: 260)) {
        PaintFixtures.layerFormsBody()
    }.platform(.iOS)

    /// `paint/layer-guides` on iOS.
    public static let layerGuides = Fixture("ios/paint/layer-guides", size: CGSize(width: 520, height: 180)) {
        PaintFixtures.layerGuidesBody()
    }.platform(.iOS)

    /// `layout/flex-frame-unsized` on iOS.
    public static let flexFrameUnsized = Fixture("ios/layout/flex-frame-unsized", size: CGSize(width: 460, height: 300)) {
        LayoutFixtures.flexFrameUnsizedBody()
    }.platform(.iOS)

    /// `layout/stack-flex-order` on iOS: the same order.
    public static let stackFlexOrder = Fixture("ios/layout/stack-flex-order", size: CGSize(width: 520, height: 240)) {
        LayoutFixtures.stackFlexOrderBody()
    }.platform(.iOS)

    /// `grid/flexible-rows` on iOS.
    public static let gridFlexibleRows = Fixture("ios/layout/grid-flexible-rows", size: CGSize(width: 420, height: 300)) {
        GridFixtures.flexibleRowsBody()
    }.platform(.iOS)

    /// `layout/stack-offer` on iOS: the same offers.
    public static let stackOffer = Fixture("ios/layout/stack-offer", size: CGSize(width: 440, height: 420)) {
        LayoutFixtures.stackOfferBody()
    }.platform(.iOS)

    /// `layout/spacing-frames` on iOS, whose texts keep larger distances.
    public static let spacingFrames = Fixture("ios/layout/spacing-frames", size: CGSize(width: 320, height: 720)) {
        VStack {
            Text("Above").probe("t1")
            HStack { Text("Left"); Color.red.frame(width: 10, height: 10); Text("Right") }.probe("mixed")
            Divider().probe("d1")
            Text("Below").frame(height: 40).probe("tall")
            Divider().probe("d2")
            HStack { Text("Left"); Text("Right") }.probe("texts")
            Divider().probe("d3")
            Text("Above").frame(width: 100).probe("wide")
            Divider().probe("d4")
            HStack { Text("Left"); Color.red.frame(width: 10, height: 10); Text("Right") }.frame(height: 40).probe("mixedTall")
            Divider().probe("d5")
            VStack { Text("Left"); Text("Right") }.probe("column")
            Divider().probe("d6")
            ZStack { Text("Left"); Text("Right") }.probe("layers")
            Divider().probe("d7")
            HStack { Spacer(); Color.red.frame(width: 10, height: 10) }.probe("plain")
            Divider().probe("d8")
            VStack { Color.red.frame(width: 10, height: 10); Text("Right") }.probe("colorFirst")
            Divider().probe("d9")
            VStack { Text("Left"); Color.red.frame(width: 10, height: 10) }.probe("textFirst")
            Divider().probe("d10")
            Text("Below").probe("t2")
        }
        .padding()
        .probe("stack")
    }.platform(.iOS)

    /// Disclosure groups on iOS: closed, open, and with a custom label.
    public static let disclosureBasic = Fixture("ios/disclosure/basic", size: CGSize(width: 320, height: 400)) {
        VStack(alignment: .leading) {
            DisclosureGroup("Closed") { Text("Hidden").probe("hidden") }.probe("closed")
            DisclosureGroup("Open", isExpanded: .constant(true)) {
                Text("Shown").probe("shown")
                Text("Second").probe("second")
            }
            .probe("open")
            DisclosureGroup(isExpanded: .constant(true)) { Text("Inside").probe("inside") } label: { Text("Custom").probe("customLabel") }
                .probe("custom")
            Text("Below").probe("below")
        }
        .padding()
        .probe("stack")
    }.platform(.iOS)

    /// An open group whose content hangs over its own bounds on every side, by a square on each
    /// corner, and one whose content is wider than the group.
    public static let disclosureClip = Fixture("ios/disclosure/clip", size: CGSize(width: 240, height: 260)) {
        VStack(spacing: 30) {
            DisclosureGroup(isExpanded: .constant(true)) {
                Color.green.frame(width: 60, height: 40)
                    .overlay(alignment: .topLeading) { Color.red.frame(width: 20, height: 20).offset(x: -10, y: -10) }
                    .overlay(alignment: .topTrailing) { Color.blue.frame(width: 20, height: 20).offset(x: 10, y: -10) }
                    .overlay(alignment: .bottomLeading) { Color.blue.frame(width: 20, height: 20).offset(x: -10, y: 10) }
                    .overlay(alignment: .bottomTrailing) { Color.red.frame(width: 20, height: 20).offset(x: 10, y: 10) }
                    .probe("inside")
            } label: {
                Color.gray.frame(width: 40, height: 16)
            }
            .frame(width: 120)
            .probe("open")
            DisclosureGroup(isExpanded: .constant(true)) {
                Color.orange.frame(width: 160, height: 20).probe("wideInside")
            } label: {
                Color.gray.frame(width: 40, height: 16)
            }
            .frame(width: 100)
            .probe("wide")
        }
        .probe("stack")
    }.platform(.iOS)

    /// The same groups as rows of a form.
    public static let disclosureForm = Fixture("ios/disclosure/form", size: CGSize(width: 320, height: 480)) {
        Form {
            DisclosureGroup("Closed") { Text("Hidden").probe("hidden") }.probe("closed")
            DisclosureGroup("Open", isExpanded: .constant(true)) {
                Text("Shown").probe("shown")
                Text("Second").probe("second")
            }
            .probe("open")
            Text("Apple").probe("row")
        }
        .probe("form")
    }.platform(.iOS)

    /// LabeledContent on iOS in a stack: a value string, a value view, and a label with a subtitle.
    public static let labeledStack = Fixture("ios/labeled/stack", size: CGSize(width: 320, height: 320)) {
        VStack {
            LabeledContent("Version", value: "1.0").probe("string")
            LabeledContent("Name") { Text("Value").probe("valueText") }.probe("view")
            LabeledContent { Text("Custom").probe("customValue") } label: {
                Text("Title").probe("title")
                Text("Subtitle").probe("subtitle")
            }
            .probe("subtitled")
            LabeledContent("Switch") { Toggle("", isOn: .constant(true)).labelsHidden().probe("toggle") }.probe("control")
        }
        .padding()
        .probe("stack")
    }.platform(.iOS)

    /// The same rows in a form.
    public static let labeledForm = Fixture("ios/labeled/form", size: CGSize(width: 320, height: 480)) {
        Form {
            LabeledContent("Version", value: "1.0").probe("string")
            LabeledContent("Name") { Text("Value").probe("valueText") }.probe("view")
            LabeledContent { Text("Custom").probe("customValue") } label: {
                Text("Title").probe("title")
                Text("Subtitle").probe("subtitle")
            }
            .probe("subtitled")
            LabeledContent("Switch") { Toggle("", isOn: .constant(true)).labelsHidden().probe("toggle") }.probe("control")
        }
        .probe("form")
    }.platform(.iOS)

    /// Links on iOS: a title, a label with a symbol, a disabled one, and one in a form.
    public static let linkBasic = Fixture("ios/link/basic", size: CGSize(width: 320, height: 420)) {
        VStack(spacing: 0) {
            VStack {
                Link("Hello", destination: URL(string: "https://example.com")!).probe("title")
                Link(destination: URL(string: "https://example.com")!) { Label("Site", systemImage: "globe") }.probe("label")
                Link("Disabled", destination: URL(string: "https://example.com")!).disabled(true).probe("disabled")
            }
            .padding()
            .probe("stack")
            Form {
                Link("In a form", destination: URL(string: "https://example.com")!).probe("row")
                Text("Apple").probe("text")
            }
            .probe("form")
        }
    }.platform(.iOS)

    /// Group boxes as rows of an iOS form and of a plain list.
    public static let groupBoxForm = Fixture("ios/groupbox/form", size: CGSize(width: 320, height: 480)) {
        Form {
            Section("Fruit") {
                GroupBox { Text("Inside").probe("inside") } label: { Text("Settings").probe("label") }.probe("titled")
                Text("Apple").probe("row")
            }
            Section("Fruit") {
                GroupBox { Text("Plain content").probe("plainContent") }.probe("plain")
            }
        }
        .probe("form")
    }.platform(.iOS)

    public static let groupBoxList = Fixture("ios/groupbox/list", size: CGSize(width: 320, height: 360)) {
        List {
            GroupBox { Text("Inside").probe("inside") } label: { Text("Settings").probe("label") }.probe("titled")
            Text("Apple").probe("row")
            GroupBox { Text("Plain content").probe("plainContent") }.probe("plain")
        }
        .listStyle(.plain)
        .probe("list")
    }.platform(.iOS)

    /// The same cards in the dark style.
    public static let groupBoxDark = Fixture("ios/dark/groupbox", size: CGSize(width: 320, height: 400)) {
        VStack {
            GroupBox { Text("Inside").probe("inside") } label: { Text("Settings").probe("label") }.probe("titled")
            GroupBox {
                GroupBox {
                    Text("Nested").probe("nested")
                    GroupBox { Text("Deep").probe("deep") }.probe("third")
                } label: { Text("Inner").probe("innerLabel") }
                .probe("inner")
            } label: { Text("Outer").probe("outerLabel") }
            .probe("outer")
        }
        .padding()
        .probe("stack")
    }.platform(.iOS).colorScheme(.dark)

    /// The same modifiers in the inset grouped style, whose cards have no section separators.
    public static let listSectionSeparatorsGrouped = Fixture("ios/list/section-separators-grouped", size: CGSize(width: 320, height: 640)) {
        List {
            Section("Fruit") { Text("Apple").probe("a1"); Text("Apple").probe("a2") }
            Section("Fruit") { Text("Apple").probe("b1"); Text("Apple").probe("b2") }
                .listSectionSeparator(.hidden)
            Section("Fruit") { Text("Apple").probe("c1"); Text("Apple").probe("c2") }
                .listSectionSeparatorTint(Color.red)
            Section("Fruit") { Text("Apple").probe("d1"); Text("Apple").probe("d2") }
                .listSectionSeparatorTint(Color.blue, edges: .bottom)
        }
        .probe("list")
    }.platform(.iOS)

    /// Separator tints by edge in the inset grouped list (the rows of `list/separator-edges`).
    public static let listSeparatorEdges = Fixture("ios/list/separator-edges", size: CGSize(width: 320, height: 560)) {
        List {
            Text("Apple").probe("r0")
            Text("Apple").listRowSeparatorTint(Color.red, edges: .top).probe("r1")
            Text("Apple").probe("r2")
            Text("Apple").listRowSeparatorTint(Color.blue, edges: .bottom).probe("r3")
            Text("Apple").probe("r4")
            Text("Apple").listRowSeparatorTint(Color.green).probe("r5")
            Text("Apple").probe("r6")
            Text("Apple").listRowSeparatorTint(Color.blue, edges: .bottom).probe("r7")
            Text("Apple").listRowSeparatorTint(Color.red, edges: .top).probe("r8")
            Text("Apple").probe("r9")
        }
        .probe("list")
    }.platform(.iOS)

    /// The same in the plain list style.
    public static let listSeparatorEdgesPlain = Fixture("ios/list/separator-edges-plain", size: CGSize(width: 320, height: 560)) {
        List {
            Text("Apple").probe("p0")
            Text("Apple").listRowSeparatorTint(Color.red, edges: .top).probe("p1")
            Text("Apple").probe("p2")
            Text("Apple").listRowSeparatorTint(Color.blue, edges: .bottom).probe("p3")
            Text("Apple").probe("p4")
            Text("Apple").listRowSeparatorTint(Color.green).probe("p5")
            Text("Apple").probe("p6")
            Text("Apple").listRowSeparatorTint(Color.blue, edges: .bottom).probe("p7")
            Text("Apple").listRowSeparatorTint(Color.red, edges: .top).probe("p8")
            Text("Apple").probe("p9")
        }
        .listStyle(.plain)
        .probe("list")
    }.platform(.iOS)

    /// The gauge styles on iOS: the default linear capacity bar with its labels, and the
    /// accessory styles.
    public static let gaugeBasic = Fixture("ios/gauge/basic", size: CGSize(width: 320, height: 620)) {
        VStack(spacing: 14) {
            Gauge(value: 0.4) { Text("Battery").probe("bareLabel") }.probe("bare")
            Gauge(value: 0.6) { Text("Level") } currentValueLabel: { Text("60%").probe("valueLabel") }.probe("value")
            Gauge(value: 0.3) { Text("Range") } currentValueLabel: { Text("30") } minimumValueLabel: { Text("0").probe("min") } maximumValueLabel: { Text("100").probe("max") }
                .probe("bounds")
            Gauge(value: 0.5) { Text("Narrow") }.frame(width: 120).probe("narrow")
            Gauge(value: 0.7) { Text("Tinted") }.tint(.red).probe("tinted")
            Gauge(value: 0.4) { Text("Cap") }.gaugeStyle(.linearCapacity).probe("capacity")
            Gauge(value: 0.8) { Text("Hidden") }.labelsHidden().probe("hidden")
        }
        .padding(20)
        .probe("stack")
    }.platform(.iOS)

    /// The texts inside the rings carry no probes: Apple reports frames taller than their glyphs'
    /// font (31 for the value, 16 for the end labels), which reads as larger text scaled to fit.
    public static let gaugeAccessory = Fixture("ios/gauge/accessory", size: CGSize(width: 320, height: 440)) {
        gaugeAccessoryBody()
    }.platform(.iOS)

    /// The accessory gauges in dark: the rings', tracks' and markers' colours.
    public static let darkGaugeAccessory = Fixture("ios/dark/gauge-accessory", size: CGSize(width: 320, height: 440)) {
        gaugeAccessoryBody()
    }.platform(.iOS).colorScheme(.dark)

    @MainActor @ViewBuilder static func gaugeAccessoryBody() -> some View {
        VStack(spacing: 20) {
            HStack(spacing: 14) {
                Gauge(value: 0.4) { Text("A") } currentValueLabel: { Text("40") }.gaugeStyle(.accessoryCircular).probe("circular")
                Gauge(value: 0.4) { Text("B") } currentValueLabel: { Text("40") }.gaugeStyle(.accessoryCircularCapacity).probe("circularCapacity")
                Gauge(value: 0.3) { Text("C") } currentValueLabel: { Text("30") } minimumValueLabel: { Text("0") } maximumValueLabel: { Text("100") }
                    .gaugeStyle(.accessoryCircular).probe("circularBounds")
                Gauge(value: 0.4) { Text("D") }.gaugeStyle(.accessoryCircular).probe("circularBare")
            }
            .probe("circulars")
            Gauge(value: 0.4) { Text("Level") } currentValueLabel: { Text("40").probe("linearValue") }.gaugeStyle(.accessoryLinear).probe("linear")
            Gauge(value: 0.4) { Text("Level").probe("capacityLabel") } currentValueLabel: { Text("40").probe("capacityValue") }.gaugeStyle(.accessoryLinearCapacity).probe("linearCapacity")
            Gauge(value: 0.3) { Text("Range") } currentValueLabel: { Text("30") } minimumValueLabel: { Text("0").probe("linearMin") } maximumValueLabel: { Text("100").probe("linearMax") }
                .gaugeStyle(.accessoryLinear).probe("linearBounds")
            Gauge(value: 0.3) { Text("Range") } currentValueLabel: { Text("30") } minimumValueLabel: { Text("0") } maximumValueLabel: { Text("100") }
                .gaugeStyle(.accessoryLinearCapacity).probe("linearCapacityBounds")
            Gauge(value: 0.6) { Text("Bare") }.gaugeStyle(.accessoryLinear).probe("linearBare")
        }
        .padding(20)
        .probe("stack")
    }

    /// Pickers as rows of an iOS form: the inline style lists its options as rows with a
    /// checkmark on the selected one (its label the section's header when it is a section of
    /// its own), the navigation link style is a row showing the selection and a chevron.
    public static let pickerForm = Fixture("ios/picker/form", size: CGSize(width: 320, height: 620)) {
        Form {
            Picker("Flavour", selection: .constant("Mint")) {
                Text("Vanilla").probe("vanilla").tag("Vanilla")
                Text("Mint").probe("mint").tag("Mint")
                Text("Cocoa").probe("cocoa").tag("Cocoa")
            }
            .pickerStyle(.inline)
            Section {
                Text("Above").probe("above")
                Picker("Size", selection: .constant(2)) {
                    Text("Small").probe("small").tag(1)
                    Text("Large").probe("large").tag(2)
                }
                .pickerStyle(.inline)
            }
            Section {
                Picker("Linked", selection: .constant(2)) {
                    Text("One").tag(1)
                    Text("Two").tag(2)
                }
                #if canImport(SwiftUIWebCore) || os(iOS)   // iOS-only API: Apple's macOS SwiftUI lacks it
                .pickerStyle(.navigationLink)
                #endif
                .probe("link")
            }
        }
        .probe("form")
    }.platform(.iOS)

    /// The navigation link picker in a stack, where it is enabled: the label, the selected
    /// option in the secondary colour and the row's chevron.
    public static let pickerLink = Fixture("ios/picker/link", size: CGSize(width: 320, height: 300)) {
        NavigationStack {
            Form {
                Picker("Linked", selection: .constant(2)) {
                    Text("One").tag(1)
                    Text("Two").tag(2)
                }
                #if canImport(SwiftUIWebCore) || os(iOS)   // iOS-only API: Apple's macOS SwiftUI lacks it
                .pickerStyle(.navigationLink)
                #endif
                .probe("link")
                Picker(selection: .constant("Mint")) {
                    Text("Vanilla").tag("Vanilla")
                    Text("Mint").tag("Mint")
                } label: {
                    Text("Flavour").probe("label")
                } currentValueLabel: {
                    Text("Cocoa").probe("value")
                }
                #if canImport(SwiftUIWebCore) || os(iOS)   // iOS-only API: Apple's macOS SwiftUI lacks it
                .pickerStyle(.navigationLink)
                #endif
            }
        }
    }.platform(.iOS)

    /// iOS's colour well: a 28 pt disc of the colour inside a rainbow ring, after the label;
    /// alone with its label hidden, at half opacity and disabled.
    public static let colorPickerBasic = Fixture("ios/colorpicker/basic", size: CGSize(width: 320, height: 220)) {
        VStack(alignment: .leading, spacing: 20) {
            ColorPicker("Tint", selection: .constant(Color(red: 1, green: 0, blue: 0))).probe("labelled")
            ColorPicker("Hidden", selection: .constant(Color(red: 0, green: 0, blue: 1))).labelsHidden().probe("hidden")
            ColorPicker("Clear", selection: .constant(Color(red: 0, green: 1, blue: 0, opacity: 0.5))).probe("half")
            ColorPicker("Off", selection: .constant(Color(red: 1, green: 1, blue: 0))).disabled(true).probe("disabled")
        }
        .padding(16)
    }.platform(.iOS)

    /// The colour picker as a row of a form, beside a text row.
    public static let colorPickerForm = Fixture("ios/colorpicker/form", size: CGSize(width: 320, height: 240)) {
        Form {
            ColorPicker("Row", selection: .constant(Color(red: 1, green: 0, blue: 1))).probe("row")
            Text("Text").probe("text")
        }
    }.platform(.iOS)

    /// Forms set in from the screen's edges: the cards' margin shrinks as the form itself
    /// moves in (4, 12 and 40 pt paddings, then 30 pt on the leading side only), and a plain
    /// list's rows under the same 12 pt.
    public static let listInsetMargins = Fixture("ios/list/inset-margins", size: CGSize(width: 320, height: 640)) {
        VStack(spacing: 0) {
            Form { Text("Four").probe("four") }.padding(.horizontal, 4)
            Form { Text("Twelve").probe("twelve") }.padding(.horizontal, 12)
            Form { Text("Forty").probe("forty") }.padding(.horizontal, 40)
            Form { Text("Leading").probe("leading") }.padding(.leading, 30)
            List { Text("Plain").probe("plain") }.listStyle(.plain).padding(.horizontal, 12)
        }
    }.platform(.iOS)

    /// Where a row's separator starts and ends: at its first text, or at its
    /// `listRowSeparatorLeading` / `listRowSeparatorTrailing` guides.
    public static let listSeparatorLeading = Fixture("ios/list/separator-leading", size: CGSize(width: 320, height: 640)) {
        List {
            Text("Apple").probe("r0")
            HStack { Color.red.frame(width: 30, height: 20); Text("Apple").probe("t1") }.probe("r1")
            Label { Text("Apple").probe("t2") } icon: { Color.blue.frame(width: 20, height: 20).probe("i2") }.probe("r2")
            HStack { Text("One").probe("t3"); Spacer(); Text("Apple") }.probe("r3")
            HStack { Color.red.frame(width: 30, height: 20); Text("Apple").probe("t4") }
                .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }.probe("r4")
            Text("Apple").alignmentGuide(.listRowSeparatorLeading) { $0[.leading] + 40 }.probe("r5")
            HStack { Text("Apple"); Spacer() }.alignmentGuide(.listRowSeparatorTrailing) { $0[.trailing] - 40 }.probe("r6")
            VStack(alignment: .leading) { Color.red.frame(width: 60, height: 8); Text("Apple").padding(.leading, 30).probe("t7") }.probe("r7")
            Color.green.frame(height: 20).probe("r8")
            Text("Apple").probe("r9")
        }
        .probe("list")
    }.platform(.iOS)

    /// Where a row's separator starts and ends: at its first text, or at its
    /// `listRowSeparatorLeading` / `listRowSeparatorTrailing` guides (plain style).
    public static let listSeparatorLeadingPlain = Fixture("ios/list/separator-leading-plain", size: CGSize(width: 320, height: 640)) {
        List {
            Text("Apple").probe("r0")
            HStack { Color.red.frame(width: 30, height: 20); Text("Apple").probe("t1") }.probe("r1")
            Label { Text("Apple").probe("t2") } icon: { Color.blue.frame(width: 20, height: 20).probe("i2") }.probe("r2")
            HStack { Text("One").probe("t3"); Spacer(); Text("Apple") }.probe("r3")
            HStack { Color.red.frame(width: 30, height: 20); Text("Apple").probe("t4") }
                .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }.probe("r4")
            Text("Apple").alignmentGuide(.listRowSeparatorLeading) { $0[.leading] + 40 }.probe("r5")
            HStack { Text("Apple"); Spacer() }.alignmentGuide(.listRowSeparatorTrailing) { $0[.trailing] - 40 }.probe("r6")
            VStack(alignment: .leading) { Color.red.frame(width: 60, height: 8); Text("Apple").padding(.leading, 30).probe("t7") }.probe("r7")
            Color.green.frame(height: 20).probe("r8")
            Text("Apple").probe("r9")
        }
        .listStyle(.plain)
        .probe("list")
    }.platform(.iOS)

    /// Toolbar items by placement under an inline title: a text button leading, two symbol
    /// A confirmation action beside another trailing item (iOS 27.2): whether it shares the
    /// neighbour's capsule, and how it is drawn.
    public static let toolbarConfirm = Fixture("ios/nav/toolbar-confirm", size: CGSize(width: 320, height: 200)) {
        NavigationStack {
            Text("Content").frame(maxWidth: .infinity, maxHeight: .infinity).probe("content")
                #if canImport(SwiftUIWebCore) || os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button("All") {} }
                    ToolbarItem(placement: .topBarTrailing) { Button {} label: { Image(systemName: "plus") } }
                    ToolbarItem(placement: .confirmationAction) { Button("Bold") {} }
                }
                #endif
        }
        .probe("nav")
    }.platform(.iOS)

    /// Bar items that share a group or stand side by side (iOS 27.2): titles in one group,
    /// separate items next to each other, and a bottom bar's group without a spacer.
    public static let toolbarGroups = Fixture("ios/nav/toolbar-groups", size: CGSize(width: 320, height: 300)) {
        NavigationStack {
            Text("Content").frame(maxWidth: .infinity, maxHeight: .infinity).probe("content")
                #if canImport(SwiftUIWebCore) || os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItemGroup(placement: .topBarLeading) {
                        Button("All") {}
                        Button("Red") {}
                    }
                    ToolbarItem(placement: .topBarTrailing) { Button("Bold") {} }
                    ToolbarItem(placement: .topBarTrailing) { Button {} label: { Image(systemName: "plus") } }
                    ToolbarItemGroup(placement: .bottomBar) {
                        Button("First") {}
                        Button("Second") {}
                    }
                }
                #endif
        }
        .probe("nav")
    }.platform(.iOS)

    /// buttons trailing, and a bottom bar with a button at either end.
    public static let toolbarItems = Fixture("ios/nav/toolbar-items", size: CGSize(width: 320, height: 300)) {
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
        .probe("nav")
    }.platform(.iOS)

    /// A principal item in place of the title, a symbol leading and a text button trailing.
    public static let toolbarPrincipal = Fixture("ios/nav/toolbar-principal", size: CGSize(width: 320, height: 300)) {
        NavigationStack {
            Text("Content").frame(maxWidth: .infinity, maxHeight: .infinity).probe("content")
                #if canImport(SwiftUIWebCore) || os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .principal) { Text("Settings").font(.headline) }
                    ToolbarItem(placement: .topBarLeading) { Button {} label: { Image(systemName: "gear") } }
                    ToolbarItem(placement: .topBarTrailing) { Button("Fixed") {} }
                }
                #endif
        }
        .probe("nav")
    }.platform(.iOS)

    /// Items over a large title: the bar's row keeps them and the title sits below; three
    /// symbol buttons share the trailing group's capsule.
    public static let toolbarLarge = Fixture("ios/nav/toolbar-large", size: CGSize(width: 320, height: 300)) {
        NavigationStack {
            List { Text("Row").probe("row") }
                .navigationTitle("Settings")
                #if canImport(SwiftUIWebCore) || os(iOS)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button("All") {} }
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button {} label: { Image(systemName: "plus") }
                        Button {} label: { Image(systemName: "minus") }
                        Button {} label: { Image(systemName: "plus") }
                    }
                }
                #endif
                .probe("list")
        }
        .probe("nav")
    }.platform(.iOS)

    public static let all: [Fixture] = [stackFlexOrder, gridFlexibleRows, paddingDefault, paddingEdges, paddingForms, containerRelativeFrame, layerForms, layerGuides, pickerPalette, toolbarConfirm, toolbarGroups, toolbarItems, toolbarPrincipal, toolbarLarge, flexFrameUnsized, darkGaugeAccessory, fixedStackCross, stackOffer, listInsetMargins, colorPickerBasic, colorPickerForm, pickerForm, pickerLink, gaugeBasic, gaugeAccessory, listSeparatorEdges, listSeparatorEdgesPlain, listSeparatorLeading, listSeparatorLeadingPlain, listSectionSeparators, listSectionSeparatorEdges, listSectionSeparatorRows, listSectionSeparatorVisible, listSeparatorVisibleGrouped, listSeparatorVisiblePlain, listSectionSeparatorTopTint, listSectionVisibleGrouped, listSectionSeparatorTintEdges, listSectionTintEdgesGrouped, groupBoxStack, groupBoxDark, labeledStack, labeledForm, linkBasic, groupBoxForm, groupBoxList, dividerBasic, dividerDark, disclosureBasic, disclosureForm, disclosureClip, spacingFrames, listSectionSeparatorsGrouped, unavailable, unavailableSizes, navigationListScroll, navigationListScrollFar, navigationIgnores, textStyles, layoutBasics, toggle, button, slider, stepper, textField, picker, settings,
                                        form, list, listPlain, navigation, navigationInline,
                                        navigationPush, navigationStartPath, navigationPushInline, navigationPushNoBack, navigationSizing, navigationScroll,
                                        navigationSubtitle, navigationSubtitleInline, navigationSubtitleScroll]
}

/// Drives `ios/nav/scroll`.
@Observable
public final class IOSScrollModel {
    public var target: Int? = nil
    public init() {}
}

/// Drives the `ios/nav/push*` fixtures.
@Observable
public final class IOSNavigationModel {
    public var path: [Int] = []
    public init() {}
}
