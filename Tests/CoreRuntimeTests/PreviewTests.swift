// `#Preview` (Phase 3; sw-previews 2026-10-11): preview blocks keep their bodies as
// registrations the registry finds in the binary's conformance records and renders; traits
// carry a fixed layout and `PreviewModifier`s; a PreviewProvider conformance compiles too.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)   // the wasm test build has no MonospaceTextEngine (TextSelectionTests) and no conformance scan
#Preview {
    Text("Hello preview")
}

#Preview("Named", traits: .sizeThatFitsLayout) {
    VStack { Text("One"); Text("Two") }
}

struct SamplePreviews: PreviewProvider {
    static var previews: some View { Text("Sample") }
}

/// A modifier whose context arrives asynchronously.
struct Greeting: PreviewModifier {
    static func makeSharedContext() async throws -> String { "Hi" }
    func body(content: PreviewModifierContent, context: String) -> some View { VStack { Text(context); content } }
}

#Preview("Modified", traits: .modifier(Greeting()), .fixedLayout(width: 120, height: 80)) {
    Text("Body")
}

@Suite @MainActor struct PreviewTests {
    @Test func previewsRegisterAndRender() async {
        #if canImport(MachO)
        let previews = _PreviewRegistry.all.filter { $0.file.hasSuffix("PreviewTests.swift") }
        #expect(previews.map(\.name) == [nil, "Named", "Modified"], "\(previews.map(\.displayName))")
        #else
        // Linux reads no conformance records: the previews stand in by hand (the generated index's shape).
        let previews = [
            _Preview(name: nil, traits: [], file: "CoreRuntimeTests/PreviewTests.swift", line: 10) { Text("Hello preview") },
            _Preview(name: "Named", traits: [.sizeThatFitsLayout], file: "CoreRuntimeTests/PreviewTests.swift", line: 14) { VStack { Text("One"); Text("Two") } },
            _Preview(name: "Modified", traits: [.modifier(Greeting()), .fixedLayout(width: 120, height: 80)], file: "CoreRuntimeTests/PreviewTests.swift", line: 28) { Text("Body") },
        ]
        #expect(_PreviewRegistry.all.isEmpty)
        #endif
        guard previews.count == 3 else { return }
        #expect(previews[1].displayName == "Named" && previews[0].displayName == "PreviewTests.swift:10", "\(previews[0].file) \(previews[0].line)")
        #expect(previews[2].fixedSize == CGSize(width: 120, height: 80) && previews[0].fixedSize == nil)
        // The kept body renders.
        let r = Runtime()
        r.textEngine = MonospaceTextEngine()
        r.mount(previews[0].makeView())
        r.layout(in: CGSize(width: 200, height: 100))
        #expect(r.render(scale: 1).commands.map(\.description).contains { $0.hasPrefix("drawText(\"Hello preview\"") })
        // A modifier wraps the body once its context is made.
        let m = Runtime()
        m.textEngine = MonospaceTextEngine()
        m.mount(previews[2].makeView())
        m.layout(in: CGSize(width: 200, height: 100))
        for _ in 0..<20 where !m.render(scale: 1).commands.map(\.description).contains(where: { $0.hasPrefix("drawText(\"Body\"") }) {
            try? await Task.sleep(nanoseconds: 10_000_000)
            m.layout(in: CGSize(width: 200, height: 100))
        }
        let texts = m.render(scale: 1).commands.map(\.description).filter { $0.hasPrefix("drawText") }
        #expect(texts.contains { $0.hasPrefix("drawText(\"Hi\"") } && texts.contains { $0.hasPrefix("drawText(\"Body\"") }, "\(texts)")
        // Registered previews (the generated index) join the list once: the three discovered
        // ones stay three on Apple platforms; on Linux the registered one is the only one.
        _PreviewRegistry.registered = [previews[1]]
        #if canImport(MachO)
        #expect(_PreviewRegistry.all.filter { $0.file.hasSuffix("PreviewTests.swift") }.count == 3)
        #else
        #expect(_PreviewRegistry.all.filter { $0.file.hasSuffix("PreviewTests.swift") }.count == 1)
        #endif
        _PreviewRegistry.registered = []
    }
}

/// A context a preview runs in.
struct SampleContext: PreviewContext {}

/// The older API with every `preview*` modifier: each view listed at the top is a preview.
struct ProviderPreviews: PreviewProvider {
    static var previews: some View {
        Group {
            Group {
                Text("One").previewContext(SampleContext()).previewLayout(.fixed(width: 100, height: 50)).previewDisplayName("First")
                Text("Two").previewDevice("iPhone 15 Pro").previewInterfaceOrientation(.landscapeLeft).padding()
            }
            ForEach(["A", "B"], id: \.self) { Text($0).previewLayout(.sizeThatFits).previewDisplayName("Item \($0)") }
        }
    }
    static var platform: PreviewPlatform? { .macOS }
}

@Suite @MainActor struct PreviewProviderTests {
    @Test func providerPreviewsCarryTheirModifiers() {
        let previews = _PreviewRegistry.previews(of: ProviderPreviews.self)
        #expect(previews.map(\.name) == ["First", nil, "Item A", "Item B"])
        guard previews.count == 4 else { return }
        #expect(previews[0].fixedSize == CGSize(width: 100, height: 50) && previews[0].contexts.count == 1)
        // Read through the padding around them, as Apple's preview traits pass through modifiers.
        #expect(previews[1].device == "iPhone 15 Pro" && previews[1].orientation == "landscapeLeft" && previews[1].fixedSize == nil)
        #expect(previews[2].sizeThatFits && previews[3].sizeThatFits && !previews[0].sizeThatFits)
        // The provider's platform, over the one its device is for.
        let platforms = previews.map(\.platform)
        #expect(platforms == [.macOS, .macOS, .macOS, .macOS] && previews[1].platformHint == .macOS)
        #expect(previews.map(\.line) == [1, 2, 3, 4] && previews[0].file.hasSuffix("ProviderPreviews"))
        // Each renders its own view.
        let r = Runtime()
        r.textEngine = MonospaceTextEngine()
        r.mount(previews[3].makeView())
        r.layout(in: CGSize(width: 200, height: 100))
        let texts = r.render(scale: 1).commands.map(\.description).filter { $0.hasPrefix("drawText") }
        let drawsB = texts.contains { $0.hasPrefix("drawText(\"B\"") }, drawsA = texts.contains { $0.hasPrefix("drawText(\"A\"") }
        #expect(drawsB && !drawsA, "\(texts)")
        #if canImport(MachO)
        // Found in the conformance records, as `#Preview`s are.
        let found = _PreviewRegistry.all.filter { $0.file.hasSuffix("ProviderPreviews") }
        #expect(found.count == 4)
        #endif
    }

    /// A device alone says the platform; the modifiers draw their content unchanged.
    @Test func aDeviceNamesThePlatform() {
        let iPhone = _Preview(name: nil, traits: _PreviewAttributes(of: Text("x").previewDevice("iPhone SE (3rd generation)")).traits, file: "x", line: 1) { Text("x") }
        #expect(iPhone.platformHint == .iOS && iPhone.platform == nil)
        let mac = _Preview(name: nil, traits: _PreviewAttributes(of: Text("x").previewDevice("Mac")).traits, file: "x", line: 2) { Text("x") }
        #expect(mac.platformHint == .macOS)
        let r = Runtime()
        r.textEngine = MonospaceTextEngine()
        r.mount(Text("Shown").previewDisplayName("Name").previewLayout(.sizeThatFits)._probe("t"))
        r.layout(in: CGSize(width: 200, height: 100))
        let plain = Runtime()
        plain.textEngine = MonospaceTextEngine()
        plain.mount(Text("Shown")._probe("t"))
        plain.layout(in: CGSize(width: 200, height: 100))
        #expect(r.probeFrames["t"] == plain.probeFrames["t"])
    }
}

/// A modifier made from a closure that is not Sendable and keeps what it made in a static
/// property, as swift-dependencies' preview trait does: possible because a `PreviewModifier` is
/// main-actor isolated, and so are the traits an extension of `PreviewTrait` declares.
private struct Configured: PreviewModifier {
    static var lastValue: Int?
    let value: Int
    init(_ configure: (inout Int) throws -> Void) {
        var value = 0
        try? configure(&value)
        self.value = value
        Self.lastValue = value
    }
    func body(content: Content, context: Void) -> some View { content }
}

extension PreviewTrait where T == Preview.ViewTraits {
    fileprivate static func configured(_ configure: (inout Int) throws -> Void) -> PreviewTrait {
        .modifier(Configured(configure))
    }
}

@Suite @MainActor struct PreviewTraitIsolationTests {
    @Test func anExtensionMakesAModifierFromAClosure() {
        let preview = _Preview(name: "Configured", traits: [.configured { $0 = 7 }], file: "x.swift", line: 1) { Text("Configured") }
        #expect(Configured.lastValue == 7 && preview.fixedSize == nil)
    }
}
#endif
