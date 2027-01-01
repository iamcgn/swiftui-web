// The web versions of the Objective-C views OldOS vendors and reaches through its bridging
// header (decision 0029): iCarousel's layout and scrolling, DALinedTextView's ruling and
// XBCurlView's curl and uncurl.
import Testing
import UIKit
import iCarousel
import DALinedTextView
import XBCurlView

@MainActor
private final class Covers: NSObject, iCarouselDataSource, iCarouselDelegate {
    var changes = 0
    var selected: [Int] = []
    func numberOfItems(in carousel: iCarousel) -> Int { 5 }
    func carousel(_ carousel: iCarousel, viewForItemAt index: Int, reusing view: UIView?) -> UIView {
        let cover = view ?? UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        cover.tag = index
        return cover
    }
    func carouselCurrentItemIndexDidChange(_ carousel: iCarousel) { changes += 1 }
    func carousel(_ carousel: iCarousel, didSelectItemAt index: Int) { selected.append(index) }
}

@Suite @MainActor struct OldOSVendoredViewsTests {
    @Test func aCarouselLaysOutItsItemsAndScrollsToOne() {
        let covers = Covers()
        let carousel = iCarousel(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        carousel.type = .coverFlow2
        carousel.delegate = covers
        carousel.dataSource = covers
        #expect(carousel.numberOfItems == 5)
        #expect(carousel.currentItemIndex == 0)
        #expect(carousel.itemWidth == 100)
        #expect(carousel.visibleItemViews.count == 5)
        #expect(carousel.currentItemView?.tag == 0)
        carousel.scrollToItem(at: 2, animated: false)
        #expect(carousel.currentItemIndex == 2)
        #expect(covers.changes == 1)
        #expect(carousel.offsetForItem(at: 4) == 2)
        // Cover Flow: the current cover faces forward, the ones beside it turn away.
        #expect(carousel.itemView(at: 2)?.layer.transform.m13 == 0)
        #expect(carousel.itemView(at: 3)?.layer.transform.m13 != 0)
        #expect(carousel.itemView(at: 3)!.layer.zPosition < carousel.itemView(at: 2)!.layer.zPosition)
        carousel.scrollToItem(at: 9, animated: false)
        #expect(carousel.currentItemIndex == 4)  // no wrap for Cover Flow
    }

    @Test func aLinearCarouselSpacesItemsByTheirWidth() {
        let covers = Covers()
        let carousel = iCarousel(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        carousel.dataSource = covers
        #expect(carousel.itemView(at: 1)?.layer.transform.m41 == 100)
        carousel.scrollOffset = 1
        #expect(carousel.itemView(at: 1)?.layer.transform.m41 == 0)
    }

    @Test func aLinedTextViewRulesFromItsMargins() {
        let notes = DALinedTextView(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        notes.margins = UIEdgeInsets(top: 10, left: 40, bottom: 0, right: 0)
        #expect(notes.textContainerInset.left == 44)
        #expect(notes.textContainerInset.top == 10)
        notes.horizontalLineColor = .blue
        notes.text = "Groceries\nMilk"
        notes.layoutIfNeeded()
        #expect(notes.text == "Groceries\nMilk")
    }

    @Test func aCurlTakesTheViewsPlaceAndUncurlGivesItBack() {
        let window = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let map = UIView(frame: window.bounds)
        window.addSubview(map)
        let curl = XBCurlView(frame: window.bounds)
        curl.draw(onFrontOfPage: map)
        curl.curl(map, cylinderPosition: CGPoint(x: 160, y: 300), cylinderAngle: .pi / 2, cylinderRadius: 40,
                      animatedWithDuration: 0)
        #expect(map.isHidden)
        #expect(curl.superview === window)
        #expect(curl.curledView === map)
        #expect(curl.cylinderPosition == CGPoint(x: 160, y: 300))
        var done = false
        curl.uncurlAnimated(withDuration: 0) { done = true }
        #expect(done)
        #expect(!map.isHidden)
        #expect(curl.superview == nil)
    }
}
