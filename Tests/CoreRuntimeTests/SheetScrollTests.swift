// A wheel or a touch pan over a presented sheet scrolls the sheet, never the window behind it (#1012).
import Testing
import SwiftUI

private struct Covered: View {
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(0..<24, id: \.self) { _ in Color.yellow.frame(width: 400, height: 50) }
            }
            ._probe("back")
        }
        .frame(width: 400, height: 400)
        .sheet(isPresented: .constant(true)) {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(0..<20, id: \.self) { _ in Color.blue.frame(width: 260, height: 40) }
                }
                ._probe("front")
            }
            .frame(width: 260, height: 240)
            ._probe("frontScroll")
        }
    }
}

@Suite @MainActor struct SheetScrollTests {
    private func presented() throws -> (Runtime, CGPoint) {
        let runtime = Runtime()
        runtime.mount(Covered())
        let size = CGSize(width: 720, height: 600)
        runtime.layout(in: size)
        runtime.layout(in: size)
        let scroll = try #require(runtime.probeFrames["frontScroll"])
        return (runtime, CGPoint(x: scroll.midX, y: scroll.midY))
    }

    @Test func theWheelOverASheetScrollsTheSheet() throws {
        let (runtime, inside) = try presented()
        let front = try #require(runtime.probeFrames["front"]).minY
        let back = try #require(runtime.probeFrames["back"]).minY
        runtime.scrollWheel(by: CGSize(width: 0, height: 80), at: inside)
        runtime.layout(in: CGSize(width: 720, height: 600))
        #expect(runtime.probeFrames["front"]?.minY == front - 80)
        #expect(runtime.probeFrames["back"]?.minY == back)
    }

    @Test func theWheelBesideAModalSheetScrollsNothing() throws {
        let (runtime, _) = try presented()
        let back = try #require(runtime.probeFrames["back"]).minY
        let panel = try #require(runtime.presentations.first).panel
        let beside = CGPoint(x: 20, y: 200)
        #expect(!panel.contains(beside))
        runtime.scrollWheel(by: CGSize(width: 0, height: 80), at: beside)
        runtime.layout(in: CGSize(width: 720, height: 600))
        #expect(runtime.probeFrames["back"]?.minY == back)
    }

    @Test func aTouchPanOverASheetScrollsTheSheet() throws {
        let (runtime, inside) = try presented()
        let front = try #require(runtime.probeFrames["front"]).minY
        let back = try #require(runtime.probeFrames["back"]).minY
        runtime.pointerDown(at: inside, type: .touch, time: 0)
        runtime.pointerMoved(to: CGPoint(x: inside.x, y: inside.y - 30), time: 0.05)
        runtime.pointerMoved(to: CGPoint(x: inside.x, y: inside.y - 60), time: 0.1)
        runtime.layout(in: CGSize(width: 720, height: 600))
        let moved = try #require(runtime.probeFrames["front"]).minY
        #expect(moved < front)
        #expect(runtime.probeFrames["back"]?.minY == back)
        runtime.pointerUp(at: CGPoint(x: inside.x, y: inside.y - 60), time: 0.6)
    }
}
