// Form (Phase 2): the columns layout (label column, control column, row spacing), the grouped
// cards, and control rows in both. Layout against goldens is in GoldenFrameTests.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct FormTests {
    static let system13 = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: nil)
    static let body = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: .body)

    private func engine() -> RecordedTextEngine {
        var entries: [String: RecordedTextEngine.Entry] = [:]
        for (word, width) in [("Name", 35.5), ("Enabled", 49.0), ("Count", 36.5), ("Hello", 33.0), ("Save", 29.5), ("Plain", 29.5), ("Apple", 35.0), ("Banana", 45.0), ("Fruit", 28.0)] {
            entries[RecordedTextEngine.key(font: Self.system13, width: nil, string: word)] = .init(width: width, height: 16, firstBaseline: 13, lastBaseline: 13)
            entries[RecordedTextEngine.key(font: Self.body, width: nil, string: word)] = .init(width: width, height: 18.5, firstBaseline: 14, lastBaseline: 14)
        }
        return RecordedTextEngine(entries: entries)
    }

    private func runtime<V: View>(_ view: V, size: CGSize = CGSize(width: 360, height: 300)) -> Runtime {
        let runtime = Runtime()
        runtime.textEngine = engine()
        runtime.mount(view)
        runtime.layout(in: size)
        return runtime
    }

    @Test func columnsAlignControlsAfterTheWidestLabel() {
        let r = runtime(Form {
            TextField("Name", text: .constant("Hello"))._probe("field")
            Toggle("Enabled", isOn: .constant(true))._probe("toggle")
            Stepper("Count", value: .constant(1))._probe("stepper")
            Button("Save") {}._probe("button")
            Text("Plain")._probe("text")
        }._probe("form"))
        // The control column starts at the widest label ("Count" 36.5) + 8 = 44.5; the field row is
        // proposed its label + the column's width and fills to the trailing edge.
        let form = r.probeFrames["form"]!
        #expect(form.width == 360)
        #expect(r.probeFrames["field"]?.minX == 1)
        #expect(r.probeFrames["field"]?.maxX == 360)
        #expect(r.probeFrames["toggle"]?.minX == 44.5)
        #expect(r.probeFrames["stepper"]?.minX == 0)
        #expect(r.probeFrames["button"]?.minX == 44.5)
        #expect(r.probeFrames["text"]?.minX == 44.5)
        // Rows: 6 under a text field, 8.15 under a stepper (the text-adjacent gaps need the recorded
        // font spacings; form/basic proves them in Tier A).
        let field = r.probeFrames["field"]!, toggle = r.probeFrames["toggle"]!, stepper = r.probeFrames["stepper"]!
        let button = r.probeFrames["button"]!
        #expect(toggle.minY - field.maxY == 6)
        #expect(abs(button.minY - stepper.maxY - 8.15087890625) < 1e-9)
    }

    /// macOS 27 (form/toggle-rows): a labelled pop-up or stepper row keeps a text's distances
    /// from a checkbox, a labelled field or slider row the checkbox's 6.
    @Test func checkboxesKeepATextsDistanceFromLabelledPopUpAndStepperRows() {
        let r = runtime(Form {
            Toggle("Enabled", isOn: .constant(true))._probe("t0")
            Picker("Fruit", selection: .constant(1)) { Text("Apple").tag(1) }._probe("picker")
            Toggle("Enabled", isOn: .constant(true))._probe("t1")
            Stepper("Count", value: .constant(1))._probe("stepper")
            Toggle("Enabled", isOn: .constant(true))._probe("t2")
            Slider(value: .constant(0.5)) { Text("Count") }._probe("slider")
            Toggle("Enabled", isOn: .constant(true))._probe("t3")
            TextField("Name", text: .constant("Hello"))._probe("field")
            Toggle("Enabled", isOn: .constant(true))._probe("t4")
        }, size: CGSize(width: 360, height: 400))
        func gap(_ upper: String, _ lower: String) -> CGFloat { r.probeFrames[lower]!.minY - r.probeFrames[upper]!.maxY }
        let above: CGFloat = 4.7421875, below: CGFloat = 8.15087890625
        #expect(abs(gap("t0", "picker") - above) < 1e-9)
        #expect(abs(gap("picker", "t1") - below) < 1e-9)
        #expect(abs(gap("t1", "stepper") - above) < 1e-9)
        #expect(abs(gap("stepper", "t2") - below) < 1e-9)
        #expect(gap("t2", "slider") == 6)
        #expect(gap("slider", "t3") == 6)
        #expect(gap("t3", "field") == 6)
        #expect(gap("field", "t4") == 6)
    }

    @Test func columnsFormWithoutLabelsIsContentSized() {
        let r = runtime(Form { Toggle("Enabled", isOn: .constant(true))._probe("toggle") }.frame(width: 200, height: 100)._probe("frame"))
        // No label column: the toggle is the form, centred by the frame.
        #expect(r.probeFrames["toggle"] == CGRect(x: 80 + (200 - 70) / 2, y: 100 + (100 - 18.5) / 2, width: 70, height: 18.5))
    }

    /// The title is a form row's label, so an empty field draws its prompt or nothing
    /// (macOS 27.0.1); the title stays its accessible name.
    @Test func anEmptyFieldShowsOnlyItsPrompt() throws {
        func field<S: FormStyle>(_ style: S, prompt: Text?, hidden: Bool = false) throws -> (drawn: [(String, CGFloat)], node: SemanticsNode) {
            let field = TextField("Name", text: .constant(""), prompt: prompt)
            let r = runtime(Form { if hidden { field.labelsHidden() } else { field } }.formStyle(style))
            let drawn = r.render(scale: 2).commands.compactMap { if case .drawText(let text, _, let origin, _) = $0 { (text, origin.x) } else { nil } }
            return (drawn, try #require(r.semanticsTree().first { $0.role == .textField }))
        }
        for hidden in [false, true] {
            let label = hidden ? [] : ["Name"]
            #expect(try field(.columns, prompt: nil, hidden: hidden).drawn.map(\.0) == label)
            #expect(try field(.grouped, prompt: nil, hidden: hidden).drawn.map(\.0) == label)
            #expect(try field(.columns, prompt: Text("Name"), hidden: hidden).drawn.map(\.0) == label + ["Name"])
        }
        // A grouped field fills the row after its label, so an empty one can be clicked; its
        // prompt trails, and leads without the label.
        let empty = try field(.grouped, prompt: nil).node, bare = try field(.grouped, prompt: Text("Name"), hidden: true)
        #expect(empty.label == "Name" && empty.frame.maxX == 330 && empty.frame.width > 200)
        #expect(bare.drawn.map(\.1) == [30])
        #expect(try field(.grouped, prompt: Text("Name")).drawn[1].1 > 250)
    }

    /// A grouped form's pop-ups and menus (macOS 27.0.1, twice from a hidden window): the bare
    /// title and a 20 pt round button that ends 3.5 pt before the row's edge (306.5 to 326.5),
    /// as wide as the selected option needs. Headers, footers and split menus keep the grey box.
    @Test func groupedPopUpsHaveARoundButton() {
        func grey<V: View>(_ view: V, dark: Bool = false) -> [(CGRect, RGBA)] {
            runtime(Form { view }.formStyle(.grouped).environment(\.colorScheme, dark ? .dark : .light)).render(scale: 2).commands.compactMap {
                if case .fillRRect(let rect, _, let color) = $0, rect.width < 200 { (rect, color) } else { nil }
            }
        }
        func pick(_ selected: Int) -> some View {
            Picker("Fruit", selection: .constant(selected)) { Text("Apple").tag(1); Text("Banana").tag(2) }
        }
        let button = grey(pick(2))
        #expect(button.count == 1 && button[0].0 == CGRect(x: 306.5, y: 29.5, width: 20, height: 20) && button[0].1 == RGBA(r: 0, g: 0, b: 0, a: 20.0 / 255))
        #expect(grey(pick(2).disabled(true)).map(\.1.alpha) == [10.0 / 255])
        #expect(grey(pick(2), dark: true).map(\.1) == [RGBA(r: 255, g: 255, b: 255, a: 20.0 / 255)])
        #expect(grey(pick(2).controlSize(.mini)).map(\.0.size) == [CGSize(width: 12, height: 16)])
        // Without its label the picker leads in the row, its button right after the option.
        #expect(grey(pick(2).labelsHidden())[0].0.minX - grey(pick(1).labelsHidden())[0].0.minX == 10)
        let menu = Menu("Name") { Button("Save") {} }
        #expect(grey(menu).map(\.0.size) == [CGSize(width: 20, height: 20)])
        #expect(grey(menu.menuIndicator(.hidden)).isEmpty)
        #expect(grey(Menu("Name") { Button("Save") {} } primaryAction: {}).map(\.0.height) == [24])
        #expect(grey(Section { Text("Plain") } header: { pick(1) } footer: { pick(1) }).map(\.0.height) == [24, 24])
    }

    /// A grouped `LabeledContent` row (macOS 27.0.1, 38 rows read twice; Docs/elements/Form.md):
    /// one line while label and value fit with 20 pt between them, a flexible value on 55 % of it.
    @Test func aLabeledValueTakesItsShareOfTheRow() {
        func value<V: View>(label: CGFloat, width: CGFloat = 360, _ value: V) -> (label: CGRect, value: CGRect) {
            let row = LabeledContent { value.frame(height: 10)._probe("value") } label: { Color.red.frame(width: label, height: 10)._probe("label") }
            let frames = runtime(Form { row }.formStyle(.grouped), size: CGSize(width: width, height: 300)).probeFrames
            return (frames["label"]!, frames["value"]!)
        }
        // Label width, the form's width, the value's start and end.
        for (label, width, start, end) in [(120.0, 360.0, 170.0, 330.0), (130, 360, 175, 330), (200, 360, 175, 330), (150, 500, 228, 470), (200, 500, 238, 470)] {
            let r = value(label: label, width: width, Color.blue)
            #expect(abs(r.value.minX - start) < 0.01 && abs(r.value.maxX - end) < 0.01 && r.value.minY == r.label.minY, "\(label) in \(width): \(r)")
        }
        // A fixed value keeps its width, and goes under the label when the two do not fit.
        let fits = value(label: 28, Color.blue.frame(width: 240)), falls = value(label: 28, Color.blue.frame(width: 262))
        #expect(fits.value.minX == 90 && fits.value.minY == fits.label.minY)
        #expect(falls.value.minX == 68 && falls.value.minY == falls.label.maxY + 8)
        // One that would like more than its share gets all the label leaves.
        let wants = Color.blue.frame(minWidth: 10, idealWidth: 290, maxWidth: .infinity)
        #expect(value(label: 28, width: 500, wants).value.width == 392)
        #expect(value(label: 28, wants).value.width == 300)
    }

    /// A text field in such a row keeps a label of its own and still shows only its prompt.
    @Test func aFieldInALabeledRowKeepsItsLabel() throws {
        let r = runtime(Form { LabeledContent("Name") { TextField("Hello", text: .constant(""))._probe("field") } }.formStyle(.grouped))
        let texts = r.render(scale: 2).commands.compactMap { if case .drawText(let text, _, let origin, _) = $0 { (text, origin.x) } else { nil } }
        #expect(texts.map(\.0) == ["Name", "Hello"] && texts.last?.1 == 165)
        #expect(r.probeFrames["field"]!.minX == 165 && r.probeFrames["field"]!.width == 165)
    }

    @Test func groupedCardsAndRows() {
        let r = runtime(Form {
            TextField("Name", text: .constant("Hello"))._probe("field")
            Toggle("Enabled", isOn: .constant(true))._probe("toggle")
        }.formStyle(.grouped).frame(height: 110)._probe("form"), size: CGSize(width: 360, height: 110))
        // Inset 20: rows 300 wide at x = 30, the label's 18.5 tall, 10 pt padding, 1 pt separator.
        #expect(r.probeFrames["form"] == CGRect(x: 0, y: 0, width: 360, height: 110))
        #expect(r.probeFrames["field"] == CGRect(x: 30, y: 30, width: 300, height: 18.5))
        #expect(r.probeFrames["toggle"] == CGRect(x: 30, y: 69.5, width: 300, height: 18.5))
        let commands = r.render(scale: 2).commands.map(\.description)
        #expect(commands.contains("fillRRect(20, 20, 320, 78) r=10 #000000@\(8.0 / 255)"))
        #expect(commands.contains("fillRect(30, 58.5, 300, 1) #000000@\(20.0 / 255)"))
        // The text field is borderless and right-aligned; the toggle is a small switch at the trailing edge.
        #expect(commands.contains { $0.hasPrefix("drawText(\"Hello\" system 13 w400 at 297,") })
        #expect(commands.contains { $0.hasPrefix("fillRRect(294, ") && $0.contains("36, 16") })
    }

    // The grouped content is as tall as its rows rounded up to the half point, the rows centred in
    // it (label/corners; Docs/elements/Form.md, 2026-12-25).
    @Test func groupedContentCentresInItsRoundedHeight() {
        func top(_ height: CGFloat) -> CGFloat? {
            runtime(Form { Color.red.frame(height: height)._probe("row") }.formStyle(.grouped)._probe("form")).probeFrames["row"]?.minY
        }
        #expect(top(16) == 30 && top(16.5) == 30)
        #expect(top(16.25) == 30.125 && top(16.75) == 30.125)
        // To the nearest half point, not up (form/grouped-disclosure: 0.075 higher).
        #expect(abs((top(16.125) ?? 0) - 29.9375) < 0.0001)
    }

    // A labelled slider's row is the label's line with the track over 55 % of it at the trailing
    // edge (form/grouped-controls `slider`).
    @Test func groupedSliderRowIsTheLabelsLine() {
        let r = runtime(Form { Slider(value: .constant(0.5)) { Text("Name") }._probe("slider") }.formStyle(.grouped))
        #expect(r.probeFrames["slider"] == CGRect(x: 30, y: 30, width: 300, height: 18.5))
    }

    // A label wider than the row's other 45 % leaves the track the room after it and the gap,
    // so the two never overlap (#1260); a short label keeps the 55 % track.
    @Test func groupedSliderTrackStaysClearOfAWideLabel() throws {
        let wide = runtime(Form { Slider(value: .constant(0.5)) { Text("Long slider setting").frame(width: 180, alignment: .leading)._probe("label") }._probe("slider") }.formStyle(.grouped))
        let row = try #require(wide.probeFrames["slider"]), label = try #require(wide.probeFrames["label"])
        #expect(row.width == 300)
        let track = try #require(sliderTrackFrame(wide))
        #expect(track.minX >= label.maxX + PlatformMetrics.controlLabelSpacing - 1e-9, "track \(track), label \(label)")
        #expect(abs(track.maxX - row.maxX) < 1e-9)
        let short = runtime(Form { Slider(value: .constant(0.5)) { Text("Name") }._probe("slider") }.formStyle(.grouped))
        let shortTrack = try #require(sliderTrackFrame(short))
        #expect(shortTrack.width == 165)
    }

    private func sliderTrackFrame(_ runtime: Runtime) -> CGRect? {
        runtime.root.descendants(where: { $0 is SliderTrackNode }).first?.frameInRoot
    }

    // dark/form-grouped: segment titles are white in dark, and the grouped prompt is white at 0.8.
    @Test func groupedRowsInDark() {
        let r = runtime(Form {
            Picker("Fruit", selection: .constant(1)) { Text("Apple").tag(1); Text("Banana").tag(2) }.pickerStyle(.segmented)
            TextField("Name", text: .constant(""), prompt: Text("Hello"))
        }.formStyle(.grouped).environment(\.colorScheme, .dark))
        let commands = r.render(scale: 2).commands.map(\.description)
        #expect(commands.contains { $0.hasPrefix("drawText(\"Apple\"") && $0.contains("#FFFFFF@") })
        #expect(!commands.contains { $0.hasPrefix("drawText(\"Apple\"") && $0.contains("#000000") })
        #expect(commands.contains { $0.contains("\"Hello\"") && $0.contains("#FFFFFF@0.8") })
    }

    // groupbox/form: a box in a columns form lines the control column of a labelled row inside
    // it up with the form's (the mean of the explicit guides in its column, here the one), and
    // keeps the plain distances from its neighbours.
    @Test func aGroupBoxInAColumnsFormCarriesItsRowsGuide() throws {
        func x<V: View>(_ v: V) -> CGFloat? {
            runtime(Form { LabeledContent("Version", value: "1.0"); v }.padding()).probeFrames["p"]?.minX
        }
        let plain = try #require(x(LabeledContent("Name", value: "Value")._probe("p")))
        // A column around the row carries its guide; the box adds its 5 pt padding.
        #expect(x(VStack { LabeledContent("Name", value: "Value") }._probe("p")) == plain)
        #expect(x(GroupBox("Rows") { LabeledContent("Name", value: "Value") }._probe("p")) == plain - 5)
        #expect(x(GroupBox { LabeledContent("Name", value: "Value") }._probe("p")) == plain - 5)
        // 8 between two boxes, whatever their edges hold.
        let boxes = runtime(VStack { GroupBox("A") { Text("Hi") }._probe("a"); GroupBox("B") { Text("Hi") }._probe("b") }).probeFrames
        #expect((boxes["b"]?.minY ?? 0) - (boxes["a"]?.maxY ?? 0) == 8)
    }

    struct CardFormStyle: FormStyle {
        func makeBody(configuration: Configuration) -> some View {
            VStack(alignment: .leading, spacing: 4) {
                Text("Fruit")._probe("title")
                configuration.content
            }
            .padding(10)
        }
    }

    @Test func customStyleLaysOutTheConfigurationContent() {
        let r = runtime(Form {
            Text("Apple")._probe("apple")
            Text("Banana")._probe("banana")
        }.formStyle(CardFormStyle())._probe("form"))
        // The style's stack holds the title and the content's rows as plain views (no label column).
        let title = r.probeFrames["title"]!, apple = r.probeFrames["apple"]!, banana = r.probeFrames["banana"]!
        #expect(apple.minX == title.minX && banana.minX == title.minX)
        #expect(apple.minY == title.maxY + 4 && banana.minY == apple.maxY + 4)
        #expect(r.probeFrames["form"]?.height == title.height + apple.height + banana.height + 8 + 20)
        // The built-in styles still answer their layouts.
        #expect(ColumnsFormStyle()._kind == .columns && GroupedFormStyle()._kind == .grouped)
        #expect(CardFormStyle()._kind == nil)
    }
}
#endif
