// The API Hipstapaper's interface, IceCubes' editor and CriticalMaps' privacy-zone map reach
// for: toolbar items identified by a string the app declares on `String`, a title bound to a
// string, a file URL handed to an item provider, the map's point-to-coordinate conversions and
// the annotations in a map rect, and a sendable binding captured by a `@Sendable` closure.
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
/// An image imported from a file, as an app's image transferable reads one.
#if !canImport(Darwin)
private struct ImportedImage: Transferable {
    let data: Data
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in ImportedImage(data: try Data(contentsOf: received.file)) }
    }
}
#endif

@Suite @MainActor struct HipstapaperAPIsTests {
    /// `ToolbarItem(id: .shareItem)` finds the app's `static let` on `String`, as SwiftUI's
    /// string-identified item does, and the toolbar sees the item under that identifier.
    @Test func toolbarItemsTakeAStringIdentifier() {
        let item: ToolbarItem<String, Text> = ToolbarItem(id: .shareItem, placement: .primaryAction) { Text("Share") }
        #expect(item.id == "share")
        let data = item._toolbarItems
        #expect(data.count == 1 && data[0].id == AnyHashable("share") && data[0].placement == .primaryAction && data[0].showsByDefault)
        let hidden = ToolbarItem(id: "hidden", showsByDefault: false) { Text("Hidden") }._toolbarItems
        #expect(hidden.first?.id == AnyHashable("hidden") && hidden.first?.showsByDefault == false)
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

    /// Going back gives the window the title of the screen underneath, on both systems.
    @Test func theWindowTitleFollowsAPushAndAPop() {
        for profile in [PlatformProfile.macOS, .iOS] {
            var environment = EnvironmentValues()
            environment.platformProfile = profile
            let runtime = Runtime(environment: environment)
            runtime.textEngine = MonospaceTextEngine()
            let size = CGSize(width: 375, height: 600)
            func settle() { for _ in 0..<90 { runtime.layout(in: size); _ = runtime.advanceAnimations(elapsed: 1.0 / 60) }; runtime.layout(in: size) }
            func press(_ label: String) {
                guard let item = runtime.semanticsTree().first(where: { $0.label == label }) else { Issue.record("no \(label)"); return }
                runtime.activate(semanticsIdentifier: item.identifier); settle()
            }
            runtime.mount(NavigationStack {
                NavigationLink("One") {
                    NavigationLink("Two") { Text("End").navigationTitle("Second") }.navigationTitle("First")
                }
                .navigationTitle("Root")
            })
            settle()
            #expect(runtime.navigationTitle == "Root")
            press("One"); #expect(runtime.navigationTitle == "First")
            press("Two"); #expect(runtime.navigationTitle == "Second")
            runtime.navigateBack(); settle(); #expect(runtime.navigationTitle == "First")
            runtime.navigateBack(); settle(); #expect(runtime.navigationTitle == "Root")
        }
    }

    /// On iOS a title bound to a string is a control (#649): pressing it opens the title menu,
    /// whose Rename turns the title into a field that writes the binding as the user types and
    /// gives the title back on submit.
    @Test func anIOSBoundTitleRenamesFromItsMenu() throws {
        struct Renamable: View {
            @State var name = "Reading List"
            var body: some View {
                NavigationStack {
                    Text(name)
                        .navigationTitle($name)
                        .navigationBarTitleDisplayMode(.inline)
                }
            }
        }
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let runtime = Runtime(environment: environment)
        runtime.textEngine = MetricsTextEngine()
        let size = CGSize(width: 390, height: 600)
        runtime.mount(Renamable())
        runtime.layout(in: size)
        #expect(runtime.navigationTitle == "Reading List")
        // The title is drawn by its control, once.
        #expect(runtime.render(scale: 1).commands.map(\.description).filter { $0.hasPrefix("drawText(\"Reading List\"") }.count == 2)
        let title = try #require(runtime.semanticsTree().first { $0.role == .popUpButton })
        #expect(abs(title.frame.midX - 195) < 1)
        #expect(runtime.semanticsTree().first { $0.role == .textField } == nil)
        // Pressing the title opens its menu: the system's Rename.
        runtime.pointerDown(at: CGPoint(x: title.frame.midX, y: title.frame.midY))
        runtime.pointerUp(at: CGPoint(x: title.frame.midX, y: title.frame.midY))
        runtime.layout(in: size)
        let rename = try #require(runtime.semanticsTree().first { $0.label == "Rename" })
        runtime.activate(semanticsIdentifier: rename.identifier)
        runtime.layout(in: size)
        let field = try #require(runtime.semanticsTree().first { $0.role == .textField })
        #expect(runtime.semanticsTree().first { $0.role == .popUpButton } == nil)
        runtime.textField(field.identifier, didChange: "Later")
        runtime.layout(in: size)
        #expect(runtime.navigationTitle == "Later")
        runtime.textFieldDidSubmit(field.identifier)
        runtime.layout(in: size)
        #expect(runtime.semanticsTree().first { $0.role == .textField } == nil)
        #expect(runtime.semanticsTree().first { $0.role == .popUpButton } != nil)
    }

    /// `toolbarTitleMenu` gives the title its menu; its `RenameButton` renames a bound title, and
    /// a fixed title's `RenameButton` is disabled.
    @Test func aTitleMenuCarriesTheAppsRenameButton() throws {
        struct Renamable: View {
            @State var name = "Notes"
            var body: some View {
                NavigationStack {
                    Text(name)
                        .navigationTitle($name)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbarTitleMenu {
                            Button("Duplicate") {}
                            RenameButton()
                        }
                }
            }
        }
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let runtime = Runtime(environment: environment)
        runtime.textEngine = MetricsTextEngine()
        let size = CGSize(width: 390, height: 600)
        runtime.mount(Renamable())
        runtime.layout(in: size)
        let title = try #require(runtime.semanticsTree().first { $0.role == .popUpButton })
        runtime.activate(semanticsIdentifier: title.identifier)
        runtime.layout(in: size)
        #expect(runtime.semanticsTree().contains { $0.label == "Duplicate" })
        let rename = try #require(runtime.semanticsTree().first { $0.label == "Rename" })
        runtime.activate(semanticsIdentifier: rename.identifier)
        runtime.layout(in: size)
        let field = try #require(runtime.semanticsTree().first { $0.role == .textField })
        runtime.textField(field.identifier, didChange: "Ideas")
        runtime.textFieldDidSubmit(field.identifier)
        runtime.layout(in: size)
        #expect(runtime.navigationTitle == "Ideas")

        // Outside a bar, a RenameButton runs `renameAction` and is disabled without one.
        var renamed = 0
        let plain = Runtime(environment: environment)
        plain.textEngine = MetricsTextEngine()
        plain.mount(VStack { RenameButton().renameAction { renamed += 1 }; RenameButton() })
        plain.layout(in: size)
        let buttons = plain.semanticsTree().filter { $0.label == "Rename" }
        #expect(buttons.count == 2)
        for button in buttons { plain.activate(semanticsIdentifier: button.identifier) }
        #expect(renamed == 1)
    }

    /// `NSItemProvider(contentsOf:)` carries a file, named after it, as the type its extension
    /// names and then as a file URL; a web URL gives nil.
    @Test func anItemProviderForAFile() {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("photo-\(UUID().uuidString).png")
        #expect(FileManager.default.createFile(atPath: file.path, contents: Data([0x89, 0x50, 0x4E, 0x47])))
        defer { try? FileManager.default.removeItem(at: file) }
        let provider = NSItemProvider(contentsOf: file)
        #expect(provider != nil)
        #if !canImport(Darwin)
        #expect(provider?.suggestedName == file.lastPathComponent && provider?.registeredTypeIdentifiers == ["public.png", "public.file-url"])
        #expect(NSItemProvider(contentsOf: URL(string: "https://example.com/photo.png")) == nil)
        #endif
    }

    /// A PNG file's provider hands an image importer the file's bytes (#650), as IceCubes' editor
    /// tries before it falls back to inserting the URL as text; a file of no declared type is data.
    @Test func aFileItemProviderLoadsAsAnImage() throws {
        #if !canImport(Darwin)
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0x0D, 0x49, 0x48, 0x44, 0x52])
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("sample-\(UUID().uuidString).png")
        try png.write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        let provider = try #require(NSItemProvider(contentsOf: file))
        #expect(provider.hasItemConformingToTypeIdentifier(UTType.png.identifier))
        var received: Data?
        provider.loadTransferable(type: ImportedImage.self) { result in received = try? result.get().data }
        #expect(received == png)
        var bytes: Data?
        provider.loadDataRepresentation(for: .image) { data, _ in bytes = data }
        #expect(bytes == png)

        let odd = FileManager.default.temporaryDirectory.appendingPathComponent("blob-\(UUID().uuidString).zzq")
        try Data([1, 2, 3]).write(to: odd)
        defer { try? FileManager.default.removeItem(at: odd) }
        #expect(NSItemProvider(contentsOf: odd)?.registeredTypeIdentifiers == ["public.data", "public.file-url"])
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

    /// `annotations(in:)` gives the annotations inside a map rect as the objects the app added,
    /// so CriticalMaps counts the riders on screen by casting each back to its own type.
    @Test func annotationsInAMapRect() {
        let map = MKMapView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let berlin = MKPointAnnotation(coordinate: CLLocationCoordinate2D(latitude: 52.5, longitude: 13.4), title: "Berlin")
        let potsdam = MKPointAnnotation(coordinate: CLLocationCoordinate2D(latitude: 52.39, longitude: 13.06), title: "Potsdam")
        let paris = MKPointAnnotation(coordinate: CLLocationCoordinate2D(latitude: 48.86, longitude: 2.35), title: "Paris")
        map.addAnnotations([berlin, potsdam, paris])
        map.region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 52.45, longitude: 13.2),
                                        span: MKCoordinateSpan(latitudeDelta: 0.4, longitudeDelta: 0.8))
        let shown = map.annotations(in: map.visibleMapRect).compactMap { $0 as? MKPointAnnotation }
        #expect(Set(shown.compactMap(\.title)) == ["Berlin", "Potsdam"])
        #expect(map.annotations(in: .null).isEmpty)
    }

    /// A binding of a sendable value is itself sendable, so a `@Sendable` closure can capture it,
    /// as Hipstapaper's URL-to-string mirror does.
    @Test func aBindingOfASendableValueIsSendable() {
        final class Box: @unchecked Sendable { var text = "start" }
        let box = Box()
        let binding = Binding<String>(get: { box.text }, set: { box.text = $0 })
        func sendable<T: Sendable>(_ value: T) -> T { value }
        let write: @Sendable (String) -> Void = { binding.wrappedValue = $0 }
        write("written")
        #expect(sendable(binding).wrappedValue == "written")
    }
}
#endif
