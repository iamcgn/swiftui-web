// The rest of Apple's system type catalog (UTCoreTypes), `UTTagClass` and the tag lookups,
// `UTType`'s coding and its descriptions.
import Testing
import SwiftUI
import SwiftUIWebCore
import WebFoundation

#if !os(WASI)
import Foundation

@Suite struct UTTypeCatalogTests {
    @Test func constantsCarryApplesIdentifiers() {
        #expect(UTType.heif.identifier == "public.heif")
        #expect(UTType.usdz.identifier == "com.pixar.universal-scene-description-mobile")
        #expect(UTType.`package`.identifier == "com.apple.package")
        #expect(UTType.pythonScript.identifier == "public.python-script")
        #expect(UTType.calendarEvent.identifier == "public.calendar-event")
    }

    @Test func newTypesConformThroughTheirParents() {
        #expect(UTType.pythonScript.conforms(to: .script))
        #expect(UTType.pythonScript.conforms(to: .sourceCode))
        #expect(UTType.pythonScript.conforms(to: .text))
        #expect(UTType.heif.conforms(to: .image))
        #expect(UTType.dng.conforms(to: .rawImage))
        #expect(UTType.dng.conforms(to: .image))
        #expect(UTType.mpeg2TransportStream.conforms(to: .movie))
        #expect(UTType.midi.conforms(to: .audio))
        #expect(UTType.usdz.conforms(to: .threeDContent))
        #expect(UTType.tarArchive.conforms(to: .archive))
        #expect(UTType.applicationBundle.conforms(to: .bundle))
        #expect(UTType.applicationBundle.conforms(to: .executable))
        #expect(UTType.symbolicLink.conforms(to: .resolvable))
        #expect(UTType.geoJSON.conforms(to: .json))
        #expect(!UTType.heif.conforms(to: .audio))
        #expect(UTType.pythonScript.supertypes.contains(.script))
    }

    @Test func extensionsAndMIMETypesRoundTrip() {
        #expect(UTType(filenameExtension: "py") == .pythonScript)
        #expect(UTType(filenameExtension: "USDZ") == .usdz)
        #expect(UTType(filenameExtension: "ics") == .calendarEvent)
        #expect(UTType.css.preferredFilenameExtension == "css")
        #expect(UTType.css.preferredMIMEType == "text/css")
        #expect(UTType(mimeType: "image/heif") == .heif)
        #expect(UTType(mimeType: "text/calendar") == .calendarEvent)
        #expect(UTType.script.preferredFilenameExtension == nil)
    }

    @Test func tagLookups() {
        #expect(UTTagClass.filenameExtension.rawValue == "public.filename-extension")
        #expect(UTTagClass.mimeType.rawValue == "public.mime-type")
        #expect(UTType(tag: "png", tagClass: .filenameExtension, conformingTo: nil) == .png)
        #expect(UTType(tag: "png", tagClass: .filenameExtension, conformingTo: .image) == .png)
        #expect(UTType(tag: "png", tagClass: .filenameExtension, conformingTo: .audio) == nil)
        #expect(UTType(tag: "text/css", tagClass: .mimeType, conformingTo: .text) == .css)
        #expect(UTType(tag: "nope-not-a-type", tagClass: .filenameExtension, conformingTo: nil) == nil)
        #expect(UTType.types(tag: "jpg", tagClass: .filenameExtension, conformingTo: .image) == [.jpeg])
        #expect(UTType.types(tag: "jpg", tagClass: .filenameExtension, conformingTo: .movie).isEmpty)
        #expect(UTType.png.tags[.filenameExtension] == ["png"])
        #expect(UTType.png.tags[.mimeType] == ["image/png"])
        #expect(UTType.script.tags.isEmpty)
    }

    /// The tag list names every extension the catalog recognizes, the preferred one first (#664).
    @Test func tagListsHoldEveryExtensionALookupAccepts() {
        #expect(UTType.jpeg.tags[.filenameExtension] == ["jpg", "jpeg", "jpe"])
        #expect(UTType.jpeg.preferredFilenameExtension == "jpg")
        for type in [UTType.jpeg, .html, .tiff, .yaml, .mpeg4Movie, .quickTimeMovie, .wav, .plainText, .png] {
            let extensions = type.tags[.filenameExtension] ?? []
            #expect(extensions.first == type.preferredFilenameExtension)
            for ext in extensions { #expect(UTType(filenameExtension: ext) == type, "\(ext)") }
        }
        let filter = UTType.jpeg.tags[.filenameExtension] ?? []
        for name in ["a.jpg", "b.jpeg", "c.JPE"] {
            let ext = URL(fileURLWithPath: name).pathExtension.lowercased()
            #expect(filter.contains(ext) == (UTType(filenameExtension: ext) == .jpeg), "\(name)")
        }
    }

    @Test func codingAndDescriptions() throws {
        let data = try JSONEncoder().encode([UTType.heif, .pdf])
        #expect(String(decoding: data, as: UTF8.self) == #"["public.heif","com.adobe.pdf"]"#)
        #expect(try JSONDecoder().decode([UTType].self, from: data) == [.heif, .pdf])
        #expect(throws: DecodingError.self) { try JSONDecoder().decode([UTType].self, from: Data(#"[""]"#.utf8)) }
        #expect(UTType.png.localizedDescription == "PNG Image")
        #expect(UTType.usdz.localizedDescription == "USDZ Model")
        #expect(UTType(exportedAs: "com.example.notes").localizedDescription == "com.example.notes")
        #expect(UTType.png.debugDescription == "<public.png>")
        #expect(UTType.png.referenceURL == nil)
        #expect(UTType.png.version == nil)
    }
}
#endif
