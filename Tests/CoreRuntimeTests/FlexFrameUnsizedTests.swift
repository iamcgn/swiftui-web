// A flexible frame offered nothing places its content with the size it resolved to
// (layout/flex-frame-unsized, macOS 27.0.1 and iOS 27.2).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct FlexFrameUnsizedTests {
    private func frames<V: View>(_ view: V) -> [String: CGRect] {
        let runtime = Runtime(environment: EnvironmentValues())
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 400, height: 300))
        return runtime.probeFrames
    }

    @Test func aMinimumIsFilled() throws {
        let f = frames(Color.green._probe("in").frame(minWidth: 50, maxWidth: 80, minHeight: 30).fixedSize()._probe("frame"))
        #expect(try #require(f["frame"]).size == CGSize(width: 50, height: 30))
        #expect(try #require(f["in"]).size == CGSize(width: 50, height: 30))
    }

    @Test func aMaximumCapsTheContent() throws {
        let f = frames(Color.orange._probe("in").frame(maxWidth: 30, maxHeight: 6).fixedSize()._probe("frame"))
        #expect(try #require(f["frame"]).size == CGSize(width: 10, height: 6))
        #expect(try #require(f["in"]).size == CGSize(width: 10, height: 6))
    }

    /// An axis the frame does not constrain keeps the content's ideal.
    @Test func oneAxisOnly() throws {
        let f = frames(Color.red._probe("in").frame(minWidth: 40).fixedSize()._probe("frame"))
        #expect(try #require(f["in"]).size == CGSize(width: 40, height: 10))
        #expect(try #require(f["frame"]).size == CGSize(width: 40, height: 10))
    }

    @Test func anIdealIsOffered() throws {
        let f = frames(Color.pink._probe("in").frame(minWidth: 30, idealWidth: 20, minHeight: 8, idealHeight: 30, maxHeight: 20).fixedSize()._probe("frame"))
        #expect(try #require(f["frame"]).size == CGSize(width: 30, height: 30))
        #expect(try #require(f["in"]).size == CGSize(width: 30, height: 30))
    }

    /// Content of a set size stays its size and is aligned in the frame.
    @Test func rigidContentIsAligned() throws {
        let f = frames(Color.red.frame(width: 12, height: 12)._probe("in")
            .frame(minWidth: 40, minHeight: 30, alignment: .bottomTrailing).fixedSize()._probe("frame"))
        let frame = try #require(f["frame"]), inner = try #require(f["in"])
        #expect(inner.size == CGSize(width: 12, height: 12))
        #expect(inner.maxX == frame.maxX && inner.maxY == frame.maxY)
    }

    /// The two differences `layout/fixed-size-forms` saw, together under one `fixedSize()`: a
    /// flexible frame in a fixed row is its minimum wide and takes the row's height from a
    /// taller sibling, and its colour fills it (layout/fixed-stack-cross, flex-frame-unsized).
    @Test func aFlexibleFrameInAFixedRow() throws {
        let f = frames(HStack(spacing: 0) {
            Color.green._probe("in").frame(minWidth: 50)._probe("frame")
            Color.red.frame(width: 10, height: 30)
        }.fixedSize()._probe("row"))
        #expect(try #require(f["row"]).size == CGSize(width: 60, height: 30))
        #expect(try #require(f["frame"]).size == CGSize(width: 50, height: 30))
        #expect(try #require(f["in"]).size == CGSize(width: 50, height: 30))
    }

    @Test func inAScrollView() throws {
        let f = frames(ScrollView {
            HStack(spacing: 12) {
                Color.green._probe("min").frame(minHeight: 30)
                Color.orange._probe("max").frame(maxHeight: 6)
            }
        }.frame(width: 200, height: 50))
        #expect(try #require(f["min"]).height == 30)
        #expect(try #require(f["max"]).height == 6)
    }
}
#endif
