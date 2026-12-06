// The API Hipstapaper's interface, IceCubes' editor and CriticalMaps' privacy-zone map reach
// for: toolbar items identified by a string the app declares on `String`, a title bound to a
// string, a file URL handed to an item provider, and the map's point-to-coordinate conversions.
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import MapKit

extension String {
    fileprivate static let shareItem = "share"
}

#if !os(WASI)
@Suite @MainActor struct HipstapaperAPIsTests {
    /// `ToolbarItem(id: .shareItem)` finds the app's `static let` on `String`, as SwiftUI's
    /// string-identified item does, and the item is shown and customizable by that identifier.
    @Test func toolbarItemsTakeAStringIdentifier() {
        let item: ToolbarItem<String, Text> = ToolbarItem(id: .shareItem, placement: .primaryAction) { Text("Share") }
        #expect(item.id == "share")
        let runtime = Runtime()
        runtime.mount(Color.red.toolbar(id: "main") {
            ToolbarItem(id: .shareItem) { Button("Share") {} }
            ToolbarItem(id: "hidden", showsByDefault: false) { Button("Hidden") {} }
        })
        runtime.layout(in: CGSize(width: 400, height: 200))
        #expect(runtime.semanticsTree().contains { $0.label == "Share" } && !runtime.semanticsTree().contains { $0.label == "Hidden" })
    }

    /// `navigationTitle(_: Binding<String>)` shows the binding's value and follows it.
    @Test func aTitleBoundToAString() {
        struct Renamable: View {
            @State var name = "Reading List"
            var body: some View {
                NavigationStack {
                    Button("Rename") { name = "Later" }.navigationTitle($name)
                }
            }
        }
        let runtime = Runtime()
        runtime.mount(Renamable())
        runtime.layout(in: CGSize(width: 300, height: 200))
        #expect(runtime.navigationTitle == "Reading List")
        let rename = runtime.semanticsTree().first { $0.label == "Rename" }!
        runtime.activate(semanticsIdentifier: rename.identifier)
        runtime.layout(in: CGSize(width: 300, height: 200))
        #expect(runtime.navigationTitle == "Later")
    }

    /// `NSItemProvider(contentsOf:)` carries a file (here its URL, named after the file; a web URL
    /// gives nil).
    @Test func anItemProviderForAFile() {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("photo-\(UUID().uuidString).png")
        #expect(FileManager.default.createFile(atPath: file.path, contents: Data([0x89, 0x50, 0x4E, 0x47])))
        defer { try? FileManager.default.removeItem(at: file) }
        let provider = NSItemProvider(contentsOf: file)
        #expect(provider != nil)
        #if !canImport(Darwin)
        #expect(provider?.suggestedName == file.lastPathComponent && provider?.registeredTypeIdentifiers == ["public.file-url"])
        #expect(NSItemProvider(contentsOf: URL(string: "https://example.com/photo.png")) == nil)
        #endif
    }

    /// The map lays its region across its bounds: the centre point is the region's centre, the
    /// corners its edges, and converting back returns the point.
    @Test func mapPointsAndCoordinates() {
        let map = MKMapView(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
        map.region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 52.5, longitude: 13.4),
                                        span: MKCoordinateSpan(latitudeDelta: 0.2, longitudeDelta: 0.4))
        let centre = map.convert(CGPoint(x: 100, y: 50), toCoordinateFrom: map)
        #expect(abs(centre.latitude - 52.5) < 1e-9 && abs(centre.longitude - 13.4) < 1e-9)
        let topLeft = map.convert(CGPoint.zero, toCoordinateFrom: nil)
        #expect(abs(topLeft.latitude - 52.6) < 1e-9 && abs(topLeft.longitude - 13.2) < 1e-9)
        let point = map.convert(CLLocationCoordinate2D(latitude: 52.45, longitude: 13.5), toPointTo: map)
        #expect(abs(point.x - 150) < 1e-6 && abs(point.y - 75) < 1e-6)
        let region = map.convert(CGRect(x: 50, y: 25, width: 100, height: 50), toRegionFrom: map)
        #expect(abs(region.center.latitude - 52.5) < 1e-9 && abs(region.span.latitudeDelta - 0.1) < 1e-9 && abs(region.span.longitudeDelta - 0.2) < 1e-9)
        let rect = map.convert(region, toRectTo: map)
        #expect(abs(rect.minX - 50) < 1e-6 && abs(rect.minY - 25) < 1e-6 && abs(rect.width - 100) < 1e-6 && abs(rect.height - 50) < 1e-6)
    }
}
#endif
