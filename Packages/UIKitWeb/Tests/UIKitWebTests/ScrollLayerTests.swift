// CAScrollLayer (Layers/CAScrollLayer.swift): scrolling moves the bounds' origin along the
// directions the scroll mode allows; a layer inside asks the nearest scroll layer above to
// bring a point or a rect into view; visibleRect is what of a layer that scroll layer shows.
import Testing
import UIKit
@testable import UIKitWebCore

@MainActor private func scrolled() -> (CAScrollLayer, CALayer) {
    let scroll = CAScrollLayer()
    scroll.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
    let content = CALayer()
    content.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
    scroll.addSublayer(content)
    return (scroll, content)
}

@Suite @MainActor struct ScrollLayerTests {
    @Test func scrollingMovesTheBoundsOriginAlongTheMode() {
        let (scroll, _) = scrolled()
        scroll.scroll(to: CGPoint(x: 30, y: 50))
        #expect(scroll.bounds.origin == CGPoint(x: 30, y: 50))
        scroll.scrollMode = .vertically
        scroll.scroll(to: CGPoint(x: 0, y: 10))
        #expect(scroll.bounds.origin == CGPoint(x: 30, y: 10))
        scroll.scrollMode = .horizontally
        scroll.scroll(to: CGPoint(x: 5, y: 90))
        #expect(scroll.bounds.origin == CGPoint(x: 5, y: 10))
        scroll.scrollMode = .none
        scroll.scroll(to: CGPoint(x: 70, y: 70))
        #expect(scroll.bounds.origin == CGPoint(x: 5, y: 10))
        #expect(scroll.bounds.size == CGSize(width: 100, height: 100))
    }

    @Test func aRectComesIntoViewByTheLeastScroll() {
        let (scroll, _) = scrolled()
        scroll.scroll(to: CGRect(x: 150, y: 20, width: 20, height: 20))
        #expect(scroll.bounds.origin == CGPoint(x: 70, y: 0))
        // Already in view: nothing moves.
        scroll.scroll(to: CGRect(x: 100, y: 10, width: 10, height: 10))
        #expect(scroll.bounds.origin == CGPoint(x: 70, y: 0))
        // Before the origin it lines up with the edge; bigger than the bounds, its leading edge.
        scroll.scroll(to: CGRect(x: 40, y: 0, width: 200, height: 10))
        #expect(scroll.bounds.origin == CGPoint(x: 40, y: 0))
    }

    @Test func aLayerInsideAsksTheScrollLayerAbove() {
        let (scroll, content) = scrolled()
        let tile = CALayer()
        tile.frame = CGRect(x: 200, y: 300, width: 50, height: 50)
        content.addSublayer(tile)
        tile.scroll(CGPoint(x: 10, y: 0))
        #expect(scroll.bounds.origin == CGPoint(x: 210, y: 300))
        scroll.scroll(to: CGPoint.zero)
        tile.scrollRectToVisible(tile.bounds)
        #expect(scroll.bounds.origin == CGPoint(x: 150, y: 250))
        // The scroll layer shows all of the tile now, and the top left quarter of the content.
        #expect(tile.visibleRect == tile.bounds)
        #expect(content.visibleRect == CGRect(x: 150, y: 250, width: 100, height: 100))
        scroll.scroll(to: CGPoint(x: 225, y: 325))
        #expect(tile.visibleRect == CGRect(x: 25, y: 25, width: 25, height: 25))
        // Without a scroll layer above, the whole bounds.
        let loose = CALayer()
        loose.frame = CGRect(x: 0, y: 0, width: 10, height: 10)
        loose.scroll(CGPoint(x: 5, y: 5))
        #expect(loose.visibleRect == loose.bounds)
    }

    @Test func theContentIsPaintedWhereTheScrollLayerShowsIt() {
        UIKitScene.shared.removeAllWindows()
        UIKitScene.shared.configureScreen(size: CGSize(width: 200, height: 200), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        window.makeKeyAndVisible()
        let (scroll, content) = scrolled()
        let tile = CALayer()
        tile.frame = CGRect(x: 120, y: 140, width: 20, height: 20)
        tile.backgroundColor = CGColor(red: 1, green: 0, blue: 0, alpha: 1)
        content.addSublayer(tile)
        scroll.scroll(to: CGPoint(x: 100, y: 100))
        window.layer.addSublayer(scroll)
        UIKitScene.shared.layout(in: CGSize(width: 200, height: 200))
        let reds = UIKitScene.shared.render(scale: 2, background: false).commands.compactMap { command -> CGRect? in
            if case .fillRect(let rect, let color) = command, color.red == 1, color.green == 0, color.blue == 0 { return rect }
            return nil
        }
        #expect(reds == [CGRect(x: 20, y: 40, width: 20, height: 20)], "\(reds)")
    }
}
