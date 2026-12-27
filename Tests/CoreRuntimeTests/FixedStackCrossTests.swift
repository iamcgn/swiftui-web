// A stack offered nothing across its axis offers its children its own cross size
// (layout/fixed-stack-cross, macOS 27.0.1 and iOS 27.2).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct FixedStackCrossTests {
    private func frames<V: View>(_ view: V) -> [String: CGRect] {
        let runtime = Runtime(environment: EnvironmentValues())
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 400, height: 300))
        return runtime.probeFrames
    }

    @Test func aFixedHStackOffersItsHeight() throws {
        let f = frames(HStack(spacing: 4) {
            Color.red.frame(idealWidth: 20, idealHeight: 10)._probe("ideal")
            Color.blue.frame(width: 10, height: 30)
            Color.green._probe("plain")
            Divider()._probe("divider")
            Color.red.frame(maxHeight: 25)._probe("capped")
        }.fixedSize()._probe("row"))
        #expect(try #require(f["ideal"]).size == CGSize(width: 20, height: 30))
        #expect(try #require(f["plain"]).size == CGSize(width: 10, height: 30))
        #expect(try #require(f["divider"]).height == 30)
        #expect(try #require(f["capped"]).height == 25)
        #expect(try #require(f["row"]).height == 30)
    }

    @Test func aFixedVStackOffersItsWidth() throws {
        let f = frames(VStack(spacing: 4) {
            Color.red.frame(idealWidth: 20, idealHeight: 10)._probe("ideal")
            Color.blue.frame(width: 30, height: 10)
            Color.green._probe("plain")
        }.fixedSize()._probe("column"))
        #expect(try #require(f["ideal"]).size == CGSize(width: 30, height: 10))
        #expect(try #require(f["plain"]).size == CGSize(width: 30, height: 10))
        #expect(try #require(f["column"]).size == CGSize(width: 30, height: 38))
    }

    /// The stack's length counts the first answer; the child is placed with nothing offered
    /// along the axis and the cross size across.
    @Test func anAspectRatioChildIsCountedAtItsIdeal() throws {
        let f = frames(HStack(spacing: 4) {
            Color.blue.frame(width: 10, height: 40)
            Color.orange.aspectRatio(2, contentMode: .fit)._probe("ratio")
        }.fixedSize()._probe("row"))
        #expect(try #require(f["ratio"]).size == CGSize(width: 80, height: 40))
        #expect(try #require(f["row"]).size == CGSize(width: 24, height: 40))
    }

    @Test func aFixedZStackOffersItsSize() throws {
        let f = frames(ZStack {
            Color.red._probe("behind")
            Color.blue.frame(width: 30, height: 20)
        }.fixedSize())
        #expect(try #require(f["behind"]).size == CGSize(width: 30, height: 20))
    }

    @Test func aRowInAScrollViewOffersItsHeight() throws {
        let f = frames(ScrollView {
            HStack(spacing: 4) {
                Color.blue.frame(width: 10, height: 24)
                Color.red._probe("flexible")
            }
        }.frame(width: 200, height: 60))
        #expect(try #require(f["flexible"]).size == CGSize(width: 186, height: 24))
    }
}
#endif
