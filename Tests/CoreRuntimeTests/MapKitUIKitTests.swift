// What CriticalMaps' marker view reaches for with nothing but `import MapKit`: UIKit's views,
// menus and geometry (Apple's MapKit brings UIKit), and the marker view's display hook,
// add animation, priorities and title visibility.
import Testing
import MapKit

#if !os(WASI)
@Suite @MainActor struct MapKitUIKitTests {
    final class LogoMarker: MKMarkerAnnotationView {
        var prepared = 0
        override func prepareForDisplay() {
            super.prepareForDisplay()
            prepared += 1
            animatesWhenAdded = true
            displayPriority = .defaultHigh
            titleVisibility = .hidden
        }
    }

    /// UIKit's names resolve in a file that imports only MapKit, as on iOS.
    @Test func mapKitBringsUIKit() {
        let controller = UIViewController()
        let imageView = UIImageView()
        controller.view = imageView
        controller.preferredContentSize = CGSize(width: 200, height: 150)
        let menu = UIMenu(title: "Ride", children: [UIAction(title: "Share") { _ in }])
        #expect(controller.preferredContentSize == CGSize(width: 200, height: 150))
        #expect(menu.children.count == 1)
        #expect(CGPoint.zero == CGPoint(x: 0, y: 0))
    }

    /// A subclass's `prepareForDisplay()` runs and sets the marker's look; the defaults are MapKit's.
    @Test func markerViewsPrepareForDisplay() {
        let plain = MKMarkerAnnotationView(annotation: nil, reuseIdentifier: "plain")
        #expect(plain.animatesWhenAdded == false)
        #expect(plain.displayPriority == .required)
        #expect(plain.collisionMode == .rectangle)
        #expect(plain.titleVisibility == .adaptive && plain.subtitleVisibility == .adaptive)
        #expect(MKFeatureDisplayPriority.defaultLow < .defaultHigh && MKFeatureDisplayPriority.defaultHigh < .required)

        let marker = LogoMarker(annotation: MKPointAnnotation(), reuseIdentifier: "logo")
        marker.prepareForDisplay()
        #expect(marker.prepared == 1)
        #expect(marker.animatesWhenAdded)
        #expect(marker.displayPriority == .defaultHigh)
        #expect(marker.titleVisibility == .hidden)

        marker.setSelected(true, animated: false)
        marker.setDragState(.dragging, animated: false)
        #expect(marker.isSelected && marker.dragState == .dragging)
    }
}
#endif
