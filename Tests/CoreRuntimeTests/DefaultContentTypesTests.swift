// The named types SwiftUI gives views it builds for you: a role button's label, a timer
// progress view's value label, a share link's default label and the content of a group made of
// another view's subviews or sections.
//
// What the tests prove: each initializer produces the type SwiftUI names, so code that spells
// those types out compiles; and a group of subviews still lays its transform's views out side by
// side in a stack, as the views themselves would.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

private struct Trio: View {
    var body: some View {
        Color.red.frame(width: 10, height: 10)
        Color.red.frame(width: 10, height: 10)
        Color.red.frame(width: 10, height: 10)
    }
}

@Suite @MainActor struct DefaultContentTypesTests {
    @Test func defaultLabelsHaveTheirNames() {
        let close: Button<DefaultButtonLabel> = Button(role: .cancel) {}
        let progress: ProgressView<EmptyView, DefaultDateProgressLabel> = ProgressView(timerInterval: Date()...Date().addingTimeInterval(60))
        // Apple's four type parameters: the items, the preview's image and icon, the label (#1226).
        let share: ShareLink<CollectionOfOne<URL>, Never, Never, DefaultShareLinkLabel> = ShareLink(item: URL(string: "https://example.com")!)
        let titled: ShareLink<CollectionOfOne<URL>, Never, Never, Label<Text, Image>> = ShareLink("Send", item: URL(string: "https://example.com")!)
        let several: ShareLink<[URL], Never, Never, DefaultShareLinkLabel> = ShareLink(items: [URL(string: "https://example.com")!])
        let texts: ShareLink<[String], Never, Never, Text> = ShareLink(items: ["one", "two"]) { Text("Share") }
        let previewed: ShareLink<CollectionOfOne<String>, Never, Never, DefaultShareLinkLabel> = ShareLink(item: "note", preview: SharePreview("Note"))
        #expect(type(of: several) == ShareLink<[URL], Never, Never, DefaultShareLinkLabel>.self)
        #expect(type(of: texts) == ShareLink<[String], Never, Never, Text>.self)
        #expect(type(of: previewed) == ShareLink<CollectionOfOne<String>, Never, Never, DefaultShareLinkLabel>.self)
        #expect(type(of: close) == Button<DefaultButtonLabel>.self)
        #expect(type(of: progress) == ProgressView<EmptyView, DefaultDateProgressLabel>.self)
        #expect(type(of: share) == ShareLink<CollectionOfOne<URL>, Never, Never, DefaultShareLinkLabel>.self)
        #expect(type(of: titled) == ShareLink<CollectionOfOne<URL>, Never, Never, Label<Text, Image>>.self)
    }

    @Test func groupsOfSubviewsAndSectionsHaveTheirNames() {
        let elements = Group(subviews: Trio()) { subviews in ForEach(subviews) { $0 } }
        let sections = Group(sections: Trio()) { sections in Text("\(sections.count)") }
        #expect(String(describing: type(of: elements)).hasPrefix("Group<GroupElementsOfContent<Trio"))
        #expect(String(describing: type(of: sections)).contains("GroupSectionsOfContent<Trio"))
    }

    #if !os(WASI)
    @Test func aGroupOfSubviewsLaysOutLikeItsViews() {
        let runtime = Runtime()
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(HStack(spacing: 5) {
            Color.blue.frame(width: 10, height: 10)._probe("before")
            Group(subviews: Trio()) { subviews in ForEach(subviews) { $0 } }
            Color.blue.frame(width: 10, height: 10)._probe("after")
        })
        runtime.layout(in: CGSize(width: 200, height: 50))
        // The three 10 pt subviews sit between the probes, each 5 pt apart: 60 pt from one probe to the next.
        let before = runtime.probeFrames["before"], after = runtime.probeFrames["after"]
        #expect(before != nil && after != nil && after!.minX - before!.minX == 60, "\(String(describing: before)) \(String(describing: after))")
    }
    #endif
}
