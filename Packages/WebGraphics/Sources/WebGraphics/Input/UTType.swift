// A uniform type identifier, shared by SwiftUIWeb's transfer representations and UIKitWeb's
// document picker (uk-system-sheets); the SwiftUI package adds the MIME lookups and conformance.

#if os(WASI)
import WebFoundation   // its URL; never full Foundation on wasm: it links ICU (decisions 0006, 0017)
#else
import Foundation
#endif

/// A uniform type identifier.
public struct UTType: Hashable, Sendable, CustomStringConvertible {
    public let identifier: String
    /// The type with the identifier; nil for an empty one. Apple's initializer is failable
    /// (nil for a type the system doesn't declare), and apps chain on it (Gifu's
    /// `UTType(type)?.conforms(to: .gif)`); here every non-empty identifier counts as declared.
    public init?(_ identifier: String) {
        guard !identifier.isEmpty else { return nil }
        self.identifier = identifier
    }
    /// The type with an identifier the SDK declares itself (its constants, MIME and drag lookups).
    public init(_declared identifier: String) { self.identifier = identifier }
    /// A type the app declares (its Info.plist's exported types on iOS; here the identifier).
    public init(exportedAs identifier: String, conformingTo parentType: UTType? = nil) { self.identifier = identifier }
    /// A type another app declares, which this one uses.
    public init(importedAs identifier: String, conformingTo parentType: UTType? = nil) { self.identifier = identifier }

    public static let item = UTType(_declared: "public.item")
    public static let data = UTType(_declared: "public.data")
    public static let content = UTType(_declared: "public.content")
    public static let text = UTType(_declared: "public.text")
    public static let plainText = UTType(_declared: "public.plain-text")
    public static let utf8PlainText = UTType(_declared: "public.utf8-plain-text")
    public static let url = UTType(_declared: "public.url")
    public static let fileURL = UTType(_declared: "public.file-url")
    public static let json = UTType(_declared: "public.json")
    public static let image = UTType(_declared: "public.image")
    public static let png = UTType(_declared: "public.png")
    public static let jpeg = UTType(_declared: "public.jpeg")
    public static let pdf = UTType(_declared: "com.adobe.pdf")
    public static let html = UTType(_declared: "public.html")
    public static let rtf = UTType(_declared: "public.rtf")
    public static let commaSeparatedText = UTType(_declared: "public.comma-separated-values-text")
    public static let folder = UTType(_declared: "public.folder")
    public static let directory = UTType(_declared: "public.directory")
    public static let compositeContent = UTType(_declared: "public.composite-content")
    public static let utf16PlainText = UTType(_declared: "public.utf16-plain-text")
    public static let delimitedText = UTType(_declared: "public.delimited-values-text")
    public static let tabSeparatedText = UTType(_declared: "public.tab-separated-values-text")
    public static let sourceCode = UTType(_declared: "public.source-code")
    public static let swiftSource = UTType(_declared: "public.swift-source")
    public static let javaScript = UTType(_declared: "com.netscape.javascript-source")
    public static let propertyList = UTType(_declared: "com.apple.property-list")
    public static let yaml = UTType(_declared: "public.yaml")
    public static let log = UTType(_declared: "public.log")
    public static let gif = UTType(_declared: "com.compuserve.gif")
    public static let heic = UTType(_declared: "public.heic")
    public static let tiff = UTType(_declared: "public.tiff")
    public static let bmp = UTType(_declared: "com.microsoft.bmp")
    public static let svg = UTType(_declared: "public.svg-image")
    public static let webP = UTType(_declared: "org.webmproject.webp")
    public static let audiovisualContent = UTType(_declared: "public.audiovisual-content")
    public static let movie = UTType(_declared: "public.movie")
    public static let video = UTType(_declared: "public.video")
    public static let mpeg4Movie = UTType(_declared: "public.mpeg-4")
    public static let quickTimeMovie = UTType(_declared: "com.apple.quicktime-movie")
    public static let audio = UTType(_declared: "public.audio")
    public static let mp3 = UTType(_declared: "public.mp3")
    public static let mpeg4Audio = UTType(_declared: "public.mpeg-4-audio")
    public static let wav = UTType(_declared: "com.microsoft.waveform-audio")
    public static let archive = UTType(_declared: "public.archive")
    public static let zip = UTType(_declared: "public.zip-archive")
    public static let gzip = UTType(_declared: "org.gnu.gnu-zip-archive")
    public static let vCard = UTType(_declared: "public.vcard")
    public static let emailMessage = UTType(_declared: "public.email-message")
    public static let spreadsheet = UTType(_declared: "public.spreadsheet")
    public static let presentation = UTType(_declared: "public.presentation")
    public static let epub = UTType(_declared: "org.idpf.epub-container")
    public static let font = UTType(_declared: "public.font")

    // The rest of the system types (Apple's UTCoreTypes).
    public static let ahap = UTType(_declared: "com.apple.haptics.ahap")
    public static let aiff = UTType(_declared: "public.aiff-audio")
    public static let aliasFile = UTType(_declared: "com.apple.alias-file")
    public static let appleArchive = UTType(_declared: "com.apple.archive")
    public static let appleProtectedMPEG4Audio = UTType(_declared: "com.apple.protected-mpeg-4-audio")
    public static let appleProtectedMPEG4Video = UTType(_declared: "com.apple.protected-mpeg-4-video")
    public static let appleScript = UTType(_declared: "com.apple.applescript.text")
    public static let application = UTType(_declared: "com.apple.application")
    public static let applicationBundle = UTType(_declared: "com.apple.application-bundle")
    public static let applicationExtension = UTType(_declared: "com.apple.application-and-system-extension")
    public static let arReferenceObject = UTType(_declared: "com.apple.arobject")
    public static let assemblyLanguageSource = UTType(_declared: "public.assembly-source")
    public static let avi = UTType(_declared: "public.avi")
    public static let binaryPropertyList = UTType(_declared: "com.apple.binary-property-list")
    public static let bookmark = UTType(_declared: "public.bookmark")
    public static let bundle = UTType(_declared: "com.apple.bundle")
    public static let bz2 = UTType(_declared: "public.bzip2-archive")
    public static let cHeader = UTType(_declared: "public.c-header")
    public static let cPlusPlusHeader = UTType(_declared: "public.c-plus-plus-header")
    public static let cPlusPlusSource = UTType(_declared: "public.c-plus-plus-source")
    public static let cSource = UTType(_declared: "public.c-source")
    public static let calendarEvent = UTType(_declared: "public.calendar-event")
    public static let contact = UTType(_declared: "public.contact")
    public static let css = UTType(_declared: "public.css")
    public static let database = UTType(_declared: "public.database")
    public static let diskImage = UTType(_declared: "public.disk-image")
    public static let dng = UTType(_declared: "com.adobe.raw-image")
    public static let exe = UTType(_declared: "com.microsoft.windows-executable")
    public static let executable = UTType(_declared: "public.executable")
    public static let exr = UTType(_declared: "com.ilm.openexr-image")
    public static let flatRTFD = UTType(_declared: "com.apple.flat-rtfd")
    public static let framework = UTType(_declared: "com.apple.framework")
    public static let geoJSON = UTType(_declared: "public.geojson")
    public static let heics = UTType(_declared: "public.heics")
    public static let heif = UTType(_declared: "public.heif")
    public static let icns = UTType(_declared: "com.apple.icns")
    public static let ico = UTType(_declared: "com.microsoft.ico")
    public static let internetLocation = UTType(_declared: "com.apple.internet-location")
    public static let internetShortcut = UTType(_declared: "com.microsoft.internet-shortcut")
    public static let jpegxl = UTType(_declared: "public.jpeg-xl")
    public static let linkPresentationMetadata = UTType(_declared: "com.apple.linkpresentation.metadata")
    public static let livePhoto = UTType(_declared: "com.apple.live-photo")
    public static let m3uPlaylist = UTType(_declared: "public.m3u-playlist")
    public static let makefile = UTType(_declared: "public.make-source")
    public static let midi = UTType(_declared: "public.midi-audio")
    public static let mountPoint = UTType(_declared: "com.apple.mount-point")
    public static let mpeg = UTType(_declared: "public.mpeg")
    public static let mpeg2TransportStream = UTType(_declared: "public.mpeg-2-transport-stream")
    public static let mpeg2Video = UTType(_declared: "public.mpeg-2-video")
    public static let objectiveCPlusPlusSource = UTType(_declared: "public.objective-c-plus-plus-source")
    public static let objectiveCSource = UTType(_declared: "public.objective-c-source")
    public static let osaScript = UTType(_declared: "com.apple.applescript.script")
    public static let osaScriptBundle = UTType(_declared: "com.apple.applescript.script-bundle")
    public static let `package` = UTType(_declared: "com.apple.package")
    public static let perlScript = UTType(_declared: "public.perl-script")
    public static let phpScript = UTType(_declared: "public.php-script")
    public static let pkcs12 = UTType(_declared: "com.rsa.pkcs-12")
    public static let playlist = UTType(_declared: "public.playlist")
    public static let pluginBundle = UTType(_declared: "com.apple.plugin")
    public static let pythonScript = UTType(_declared: "public.python-script")
    public static let quickLookGenerator = UTType(_declared: "com.apple.quicklook-generator")
    public static let rawImage = UTType(_declared: "public.camera-raw-image")
    public static let realityFile = UTType(_declared: "com.apple.reality")
    public static let resolvable = UTType(_declared: "com.apple.resolvable")
    public static let rtfd = UTType(_declared: "com.apple.rtfd")
    public static let rubyScript = UTType(_declared: "public.ruby-script")
    public static let sceneKitScene = UTType(_declared: "com.apple.scenekit.scene")
    public static let script = UTType(_declared: "public.script")
    public static let shellScript = UTType(_declared: "public.shell-script")
    public static let spotlightImporter = UTType(_declared: "com.apple.metadata-importer")
    public static let symbolicLink = UTType(_declared: "public.symlink")
    public static let systemPreferencesPane = UTType(_declared: "com.apple.systempreference.prefpane")
    public static let tarArchive = UTType(_declared: "public.tar-archive")
    public static let threeDContent = UTType(_declared: "public.3d-content")
    public static let toDoItem = UTType(_declared: "public.to-do-item")
    public static let unixExecutable = UTType(_declared: "public.unix-executable")
    public static let urlBookmarkData = UTType(_declared: "com.apple.bookmark")
    public static let usd = UTType(_declared: "com.pixar.universal-scene-description")
    public static let usdz = UTType(_declared: "com.pixar.universal-scene-description-mobile")
    public static let utf16ExternalPlainText = UTType(_declared: "public.utf16-external-plain-text")
    public static let utf8TabSeparatedText = UTType(_declared: "public.utf8-tab-separated-values-text")
    public static let volume = UTType(_declared: "public.volume")
    public static let webArchive = UTType(_declared: "com.apple.webarchive")
    public static let x509Certificate = UTType(_declared: "public.x509-certificate")
    public static let xmlPropertyList = UTType(_declared: "com.apple.xml-property-list")
    public static let xpcService = UTType(_declared: "com.apple.xpc-service")

    /// The identifier, as Apple's description gives it.
    public var description: String { identifier }
    /// Whether the system declares the type: the `public.` and `com.apple.` ones.
    public var isPublic: Bool { identifier.hasPrefix("public.") }
    public var isDeclared: Bool { true }
    public var isDynamic: Bool { identifier.hasPrefix("dyn.") }

    /// The type for a filename extension, where one is known here.
    public init?(filenameExtension: String) {
        let lower = filenameExtension.lowercased()
        let aliases: [String: String] = ["txt": "public.plain-text", "jpeg": "public.jpeg", "jpe": "public.jpeg", "htm": "public.html", "text": "public.plain-text",
                                         "tif": "public.tiff", "yml": "public.yaml", "m4v": "public.mpeg-4", "qt": "com.apple.quicktime-movie",
                                         "wave": "com.microsoft.waveform-audio"]
        guard let identifier = aliases[lower] ?? Self._preferredExtensions.first(where: { $0.value == lower })?.key else { return nil }
        self.identifier = identifier
    }

    /// The file extension for the common types (a download's name, the open panel's filter,
    /// `URL.appendingPathComponent(_:conformingTo:)`): each declared type's preferred tag in
    /// Apple's system type table, nil for the abstract ones (data, image, movie, archive…).
    public var preferredFilenameExtension: String? {
        if let known = Self._preferredExtensions[identifier] { return known }
        // An exported type's identifier ends with its extension by convention ("com.example.notes").
        guard !identifier.hasPrefix("public."), !identifier.hasPrefix("com.apple."), !identifier.hasPrefix("dyn.") else { return nil }
        return identifier.split(separator: ".").last.map(String.init)
    }

    /// Each declared type's preferred filename extension (the system type table's first tag).
    private static let _preferredExtensions: [String: String] = [
        "public.plain-text": "txt", "public.utf8-plain-text": "txt", "public.utf16-plain-text": "txt", "public.text": "txt",
        "public.json": "json", "public.png": "png", "public.jpeg": "jpg", "com.adobe.pdf": "pdf", "public.rtf": "rtf",
        "public.html": "html", "public.xml": "xml", "public.comma-separated-values-text": "csv",
        "public.tab-separated-values-text": "tsv", "public.swift-source": "swift", "com.netscape.javascript-source": "js",
        "com.apple.property-list": "plist", "public.yaml": "yaml", "public.log": "log", "com.compuserve.gif": "gif",
        "public.heic": "heic", "public.tiff": "tiff", "com.microsoft.bmp": "bmp", "public.svg-image": "svg",
        "org.webmproject.webp": "webp", "public.mpeg-4": "mp4", "com.apple.quicktime-movie": "mov", "public.mp3": "mp3",
        "public.mpeg-4-audio": "m4a", "com.microsoft.waveform-audio": "wav", "public.zip-archive": "zip",
        "org.gnu.gnu-zip-archive": "gz", "public.vcard": "vcf", "public.email-message": "eml", "org.idpf.epub-container": "epub",
        "com.apple.haptics.ahap": "ahap", "public.aiff-audio": "aiff", "com.apple.archive": "aar", "com.apple.protected-mpeg-4-audio": "m4p", "com.apple.applescript.text": "applescript", "com.apple.application-bundle": "app", "com.apple.application-and-system-extension": "appex", "com.apple.arobject": "arobject", "public.assembly-source": "s", "public.avi": "avi", "public.bzip2-archive": "bz2", "public.c-header": "h", "public.c-plus-plus-header": "hpp", "public.c-plus-plus-source": "cpp", "public.c-source": "c", "public.calendar-event": "ics", "public.css": "css", "com.adobe.raw-image": "dng", "com.microsoft.windows-executable": "exe", "com.ilm.openexr-image": "exr", "com.apple.framework": "framework", "public.geojson": "geojson", "public.heics": "heics", "public.heif": "heif", "com.apple.icns": "icns", "com.microsoft.ico": "ico", "com.apple.internet-location": "webloc", "com.microsoft.internet-shortcut": "url", "public.jpeg-xl": "jxl", "public.m3u-playlist": "m3u", "public.midi-audio": "mid", "public.mpeg": "mpg", "public.mpeg-2-transport-stream": "ts", "public.mpeg-2-video": "m2v", "public.objective-c-plus-plus-source": "mm", "public.objective-c-source": "m", "com.apple.applescript.script": "scpt", "com.apple.applescript.script-bundle": "scptd", "public.perl-script": "pl", "public.php-script": "php", "com.rsa.pkcs-12": "p12", "com.apple.plugin": "plugin", "public.python-script": "py", "com.apple.quicklook-generator": "qlgenerator", "com.apple.reality": "reality", "public.ruby-script": "rb", "com.apple.scenekit.scene": "scn", "public.shell-script": "sh", "com.apple.metadata-importer": "mdimporter", "com.apple.systempreference.prefpane": "prefPane", "public.tar-archive": "tar", "com.pixar.universal-scene-description": "usd", "com.pixar.universal-scene-description-mobile": "usdz", "com.apple.webarchive": "webarchive", "public.x509-certificate": "cer", "com.apple.xpc-service": "xpc",
    ]

    /// Whether a URL of the type names a directory: folders, packages, bundles and volumes.
    fileprivate var _isDirectoryType: Bool {
        switch identifier {
        case "public.directory", "public.folder", "public.volume", "com.apple.package", "com.apple.bundle", "com.apple.application-bundle": return true
        default: return false
        }
    }
}

/// A kind of tag a type carries: a filename extension or a MIME type (Apple's `UTTagClass`).
public struct UTTagClass: RawRepresentable, Hashable, Codable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let filenameExtension = UTTagClass(rawValue: "public.filename-extension")
    public static let mimeType = UTTagClass(rawValue: "public.mime-type")
    public var description: String { rawValue }
    public var debugDescription: String { "UTTagClass(\(rawValue))" }
}

extension UTType: Codable, CustomDebugStringConvertible {
    /// Coded as its identifier, so a saved document type reads back as the same type.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let identifier = try container.decode(String.self)
        guard !identifier.isEmpty else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "An empty type identifier")
        }
        self.init(_declared: identifier)
    }
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(identifier)
    }

    public var debugDescription: String { "<\(identifier)>" }

    /// The type's name as the Files app shows it ("PNG Image"); an app's own type reads as its
    /// identifier, since its Info.plist's description isn't read here.
    public var localizedDescription: String? { Self._descriptions[identifier] ?? (isDynamic ? nil : identifier) }

    /// The page that documents the type (an app's Info.plist entry); none is declared here.
    public var referenceURL: URL? { nil }
    /// The declaration's version (an app's Info.plist entry); none is declared here.
    public var version: NSNumber? { nil }

    private static let _descriptions: [String: String] = [
        "public.item": "Item", "public.data": "Data", "public.content": "Content", "public.text": "Text",
        "public.plain-text": "Plain Text", "public.utf8-plain-text": "Plain Text", "public.utf16-plain-text": "Plain Text",
        "public.url": "URL", "public.file-url": "File URL", "public.json": "JSON", "public.image": "Image",
        "public.png": "PNG Image", "public.jpeg": "JPEG Image", "com.adobe.pdf": "PDF Document", "public.html": "HTML Text",
        "public.rtf": "Rich Text Document", "public.xml": "XML Text", "public.comma-separated-values-text": "Comma-Separated Text",
        "public.tab-separated-values-text": "Tab-Separated Text", "public.swift-source": "Swift Source",
        "com.netscape.javascript-source": "JavaScript Source", "com.apple.property-list": "Property List", "public.yaml": "YAML",
        "public.log": "Log File", "com.compuserve.gif": "GIF Image", "public.heic": "HEIC Image", "public.tiff": "TIFF Image",
        "com.microsoft.bmp": "BMP Image", "public.svg-image": "SVG Image", "org.webmproject.webp": "WebP Image",
        "public.movie": "Movie", "public.video": "Video", "public.audio": "Audio", "public.audiovisual-content": "Audiovisual Content",
        "public.mpeg-4": "MPEG-4 Movie", "com.apple.quicktime-movie": "QuickTime Movie", "public.mp3": "MP3 Audio",
        "public.mpeg-4-audio": "MPEG-4 Audio", "com.microsoft.waveform-audio": "Waveform Audio", "public.archive": "Archive",
        "public.zip-archive": "ZIP Archive", "org.gnu.gnu-zip-archive": "Gzip Archive", "public.vcard": "vCard",
        "public.email-message": "Email Message", "org.idpf.epub-container": "EPUB Document", "public.folder": "Folder",
        "public.directory": "Directory", "public.font": "Font", "public.source-code": "Source Code", "public.presentation": "Presentation",
        "public.spreadsheet": "Spreadsheet", "public.composite-content": "Composite Content", "public.message": "Message",
        "com.apple.haptics.ahap": "Haptic Pattern",
        "public.aiff-audio": "AIFF Audio",
        "com.apple.alias-file": "Alias",
        "com.apple.archive": "Apple Archive",
        "com.apple.protected-mpeg-4-audio": "Protected MPEG-4 Audio",
        "com.apple.protected-mpeg-4-video": "Protected MPEG-4 Video",
        "com.apple.applescript.text": "AppleScript",
        "com.apple.application": "Application",
        "com.apple.application-bundle": "Application",
        "com.apple.application-and-system-extension": "App Extension",
        "com.apple.arobject": "AR Reference Object",
        "public.assembly-source": "Assembly Source",
        "public.avi": "AVI Movie",
        "com.apple.binary-property-list": "Binary Property List",
        "public.bookmark": "Bookmark",
        "com.apple.bundle": "Bundle",
        "public.bzip2-archive": "Bzip2 Archive",
        "public.c-header": "C Header",
        "public.c-plus-plus-header": "C++ Header",
        "public.c-plus-plus-source": "C++ Source",
        "public.c-source": "C Source",
        "public.calendar-event": "Calendar Event",
        "public.contact": "Contact",
        "public.css": "CSS Style Sheet",
        "public.database": "Database",
        "public.disk-image": "Disk Image",
        "com.adobe.raw-image": "DNG Image",
        "com.microsoft.windows-executable": "Windows Executable",
        "public.executable": "Executable",
        "com.ilm.openexr-image": "OpenEXR Image",
        "com.apple.flat-rtfd": "Flat RTFD",
        "com.apple.framework": "Framework",
        "public.geojson": "GeoJSON",
        "public.heics": "HEIC Image Sequence",
        "public.heif": "HEIF Image",
        "com.apple.icns": "Apple Icon Image",
        "com.microsoft.ico": "Windows Icon Image",
        "com.apple.internet-location": "Internet Location",
        "com.microsoft.internet-shortcut": "Internet Shortcut",
        "public.jpeg-xl": "JPEG XL Image",
        "com.apple.linkpresentation.metadata": "Link Metadata",
        "com.apple.live-photo": "Live Photo",
        "public.m3u-playlist": "M3U Playlist",
        "public.make-source": "Makefile",
        "public.midi-audio": "MIDI Audio",
        "com.apple.mount-point": "Mount Point",
        "public.mpeg": "MPEG Movie",
        "public.mpeg-2-transport-stream": "MPEG-2 Transport Stream",
        "public.mpeg-2-video": "MPEG-2 Video",
        "public.objective-c-plus-plus-source": "Objective-C++ Source",
        "public.objective-c-source": "Objective-C Source",
        "com.apple.applescript.script": "Compiled Script",
        "com.apple.applescript.script-bundle": "Script Bundle",
        "com.apple.package": "Package",
        "public.perl-script": "Perl Script",
        "public.php-script": "PHP Script",
        "com.rsa.pkcs-12": "Personal Information Exchange",
        "public.playlist": "Playlist",
        "com.apple.plugin": "Plug-in",
        "public.python-script": "Python Script",
        "com.apple.quicklook-generator": "Quick Look Generator",
        "public.camera-raw-image": "Camera Raw Image",
        "com.apple.reality": "Reality File",
        "com.apple.resolvable": "Resolvable",
        "com.apple.rtfd": "RTFD Document",
        "public.ruby-script": "Ruby Script",
        "com.apple.scenekit.scene": "SceneKit Scene",
        "public.script": "Script",
        "public.shell-script": "Shell Script",
        "com.apple.metadata-importer": "Spotlight Importer",
        "public.symlink": "Symbolic Link",
        "com.apple.systempreference.prefpane": "Settings Pane",
        "public.tar-archive": "Tar Archive",
        "public.3d-content": "3D Content",
        "public.to-do-item": "To-Do Item",
        "public.unix-executable": "Unix Executable",
        "com.apple.bookmark": "URL Bookmark Data",
        "com.pixar.universal-scene-description": "Universal Scene Description",
        "com.pixar.universal-scene-description-mobile": "USDZ Model",
        "public.utf16-external-plain-text": "UTF-16 Text",
        "public.utf8-tab-separated-values-text": "UTF-8 Tab-Separated Text",
        "public.volume": "Volume",
        "com.apple.webarchive": "Web Archive",
        "public.x509-certificate": "Certificate",
        "com.apple.xml-property-list": "XML Property List",
        "com.apple.xpc-service": "XPC Service",
    ]
}

#if os(WASI)
/// The URL methods UniformTypeIdentifiers adds (Mlem names its settings files with them).
extension URL {
    /// The URL with a path component added, given the type's filename extension unless the name
    /// already has one of that type; a directory type adds it as a directory.
    public func appendingPathComponent(_ partialName: String, conformingTo contentType: UTType) -> URL {
        if contentType._isDirectoryType { return appendingPathComponent(partialName, isDirectory: true) }
        return appendingPathComponent(partialName).appendingPathExtension(for: contentType)
    }

    public mutating func appendPathComponent(_ partialName: String, conformingTo contentType: UTType) {
        self = appendingPathComponent(partialName, conformingTo: contentType)
    }

    /// The URL with the type's filename extension added, unless it already has one of that type.
    public func appendingPathExtension(for contentType: UTType) -> URL {
        guard let wanted = contentType.preferredFilenameExtension else { return self }
        let current = pathExtension.lowercased()
        if !current.isEmpty, current == wanted || UTType(filenameExtension: current) == contentType { return self }
        return appendingPathExtension(wanted)
    }

    public mutating func appendPathExtension(for contentType: UTType) {
        self = appendingPathExtension(for: contentType)
    }
}
#endif
