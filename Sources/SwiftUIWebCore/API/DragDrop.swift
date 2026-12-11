// Drag and drop inside the app: `draggable` starts a drag session from a press that moves,
// `dropDestination` receives the payload. Payloads are `Transferable` values carried as they are;
// a destination for another type reads them through the payload's proxy representation.
import WebFoundation
import WebCombine

// MARK: - Uniform type identifiers (the subset the representations name)

// `UTType` lives in WebGraphics (Input/UTType.swift) so UIKitWeb's document picker can take
// it too; SwiftUIWebCore re-exports WebGraphics, so apps see it here as before.

// MARK: - Transferable

/// A type that can be dragged, dropped, copied and pasted.
public protocol Transferable {
    /// As in SwiftUI, not constrained to represent `Self`: a conformance may declare its
    /// representation as a plain `some TransferRepresentation`, which the builder makes one of
    /// `Self` (`_representationExporters` recovers that).
    associatedtype Representation: TransferRepresentation
    @TransferRepresentationBuilder<Self> static var transferRepresentation: Representation { get }
}

extension Transferable {
    /// The exporters of `transferRepresentation`, which the builder makes exporters of `Self`
    /// (a representation of another item exports nothing for this type).
    static var _representationExporters: [_TransferExporter<Self>] {
        let exporters = transferRepresentation._exporters
        return exporters as? [_TransferExporter<Self>] ?? []
    }
}

/// How a transferable value is exported to, and imported from, other forms.
public protocol TransferRepresentation<Item> {
    associatedtype Item
    var _exporters: [_TransferExporter<Item>] { get }
}

/// One way of exporting an item: as a value of another type (proxies), or as data.
public struct _TransferExporter<Item> {
    package let contentType: UTType?
    package let exportedType: Any.Type
    package let export: (Item) -> Any?
    package let importer: ((Any) -> Item?)?
    /// An export that waits (a `DataRepresentation` with an `async` closure), where `export`
    /// has nothing at once.
    package var asyncExport: ((Item) async -> Any?)? = nil
}

/// Exports the item as another transferable value (and imports it back).
public struct ProxyRepresentation<Item, ProxyRepresentation: Transferable>: TransferRepresentation {
    package let exporting: (Item) -> ProxyRepresentation
    package let importing: ((ProxyRepresentation) -> Item)?

    public init(exporting: @escaping (Item) -> ProxyRepresentation) {
        self.exporting = exporting
        self.importing = nil
    }

    public init(exporting: @escaping (Item) -> ProxyRepresentation, importing: @escaping (ProxyRepresentation) -> Item) {
        self.exporting = exporting
        self.importing = importing
    }

    public var _exporters: [_TransferExporter<Item>] {
        let exporting = exporting, importing = importing
        return [_TransferExporter(contentType: nil, exportedType: ProxyRepresentation.self,
                                  export: { exporting($0) },
                                  importer: importing.map { imp in { ($0 as? ProxyRepresentation).map(imp) } })]
    }
}

/// Exports the item as JSON (`_TransferJSONEncoder`, the coder of `TransferJSON.swift`).
public struct CodableRepresentation<Item: Codable>: TransferRepresentation {
    package let contentType: UTType
    private let encode: (Item) -> Data?
    private let decode: (Data) -> Item?
    public init(for itemType: Item.Type = Item.self, contentType: UTType = .json) {
        self.contentType = contentType
        encode = { try? _TransferJSONEncoder().encode($0) }
        decode = { try? _TransferJSONDecoder().decode(Item.self, from: $0) }
    }
    /// Exports the item with the app's own coders (a pretty-printing `JSONEncoder`, RevenueCat's
    /// debug screen).
    public init<E: TopLevelEncoder, D: TopLevelDecoder>(for itemType: Item.Type = Item.self, contentType: UTType = .json,
                                                        encoder: E, decoder: D)
        where E.Output == Data, D.Input == Data {
        self.contentType = contentType
        encode = { try? encoder.encode($0) }
        decode = { try? decoder.decode(Item.self, from: $0) }
    }
    public var _exporters: [_TransferExporter<Item>] {
        let encode = encode, decode = decode
        return [_TransferExporter(contentType: contentType, exportedType: Data.self,
                                  export: { encode($0) },
                                  importer: { ($0 as? Data).flatMap(decode) })]
    }
}

/// Exports the item as data through closures. An `async` exporter (Apple's closures are all
/// `async`; a synchronous one is what a drag, a copy or a share link can hand on at once) runs
/// only where the export can wait: `_TransferExporter.asyncExport`. The rest skip it.
public struct DataRepresentation<Item>: TransferRepresentation {
    package let contentType: UTType
    package let exporting: ((Item) throws -> Data)?
    package let asyncExporting: (@Sendable (Item) async throws -> Data)?
    package let importing: ((Data) throws -> Item)?

    public init(contentType: UTType, exporting: @escaping (Item) throws -> Data, importing: @escaping (Data) throws -> Item) {
        self.contentType = contentType
        self.exporting = exporting
        asyncExporting = nil
        self.importing = importing
    }

    public init(exportedContentType: UTType, exporting: @escaping (Item) throws -> Data) {
        self.contentType = exportedContentType
        self.exporting = exporting
        asyncExporting = nil
        self.importing = nil
    }

    /// An exporter that waits (fetching the bytes first, as IceCubes' image transferable does).
    @_disfavoredOverload
    public init(exportedContentType: UTType, exporting: @escaping @Sendable (Item) async throws -> Data) {
        self.contentType = exportedContentType
        self.exporting = nil
        asyncExporting = exporting
        self.importing = nil
    }

    /// Imports the item from data and exports nothing.
    public init(importedContentType: UTType, importing: @escaping (Data) throws -> Item) {
        self.contentType = importedContentType
        exporting = nil
        asyncExporting = nil
        self.importing = importing
    }

    public var _exporters: [_TransferExporter<Item>] {
        let exporting = exporting, asyncExporting = asyncExporting, importing = importing
        return [_TransferExporter(contentType: contentType, exportedType: Data.self,
                                  export: { item in exporting.flatMap { try? $0(item) } },
                                  importer: importing.map { imp in { ($0 as? Data).flatMap { try? imp($0) } } },
                                  asyncExport: asyncExporting.map { exp in { item -> Any? in try? await exp(item) } })]
    }
}

/// A file sent by a `FileRepresentation` export.
public struct SentTransferredFile: Sendable {
    public let file: URL
    public let allowAccessingOriginalFile: Bool
    public init(_ file: URL, allowAccessingOriginalFile: Bool = false) {
        self.file = file
        self.allowAccessingOriginalFile = allowAccessingOriginalFile
    }
}

/// A file received by a `FileRepresentation` import: a copy the app may read (`Data(contentsOf:)`;
/// on wasm a `memory:` URL, there being no file system).
public struct ReceivedTransferredFile: Sendable {
    public let file: URL
    public let isOriginalFile: Bool
    public init(_ file: URL, isOriginalFile: Bool = false) {
        self.file = file
        self.isOriginalFile = isOriginalFile
    }
}

/// Exports the item as a file and imports it from one. The closures are synchronous here (Apple's
/// are `async`): a drag's payload must be ready when the host hands it to the system.
public struct FileRepresentation<Item>: TransferRepresentation {
    package let contentType: UTType
    package let exporting: ((Item) throws -> SentTransferredFile)?
    package let importing: ((ReceivedTransferredFile) throws -> Item)?
    /// Whether the file is sent as its own bytes (the browser's `DownloadURL`, a pasteboard
    /// file promise) or by its URL alone.
    package let shouldAllowToOpenInPlace: Bool

    public init(contentType: UTType, shouldAllowToOpenInPlace: Bool = false,
                exporting: @escaping (Item) throws -> SentTransferredFile, importing: @escaping (ReceivedTransferredFile) throws -> Item) {
        self.contentType = contentType
        self.shouldAllowToOpenInPlace = shouldAllowToOpenInPlace
        self.exporting = exporting
        self.importing = importing
    }

    public init(exportedContentType: UTType, shouldAllowToOpenInPlace: Bool = false, exporting: @escaping (Item) throws -> SentTransferredFile) {
        contentType = exportedContentType
        self.shouldAllowToOpenInPlace = shouldAllowToOpenInPlace
        self.exporting = exporting
        importing = nil
    }

    public init(importedContentType: UTType, shouldAllowToOpenInPlace: Bool = false, importing: @escaping (ReceivedTransferredFile) throws -> Item) {
        contentType = importedContentType
        self.shouldAllowToOpenInPlace = shouldAllowToOpenInPlace
        exporting = nil
        self.importing = importing
    }

    public var _exporters: [_TransferExporter<Item>] {
        let exporting = exporting, importing = importing
        return [_TransferExporter(contentType: contentType, exportedType: SentTransferredFile.self,
                                  export: exporting.map { exp in { try? exp($0) } } ?? { _ in nil },
                                  importer: importing.map { imp in { ($0 as? ReceivedTransferredFile).flatMap { try? imp($0) } } })]
    }
}

/// Several representations, tried in order.
public struct _TransferRepresentationGroup<Item>: TransferRepresentation {
    public let _exporters: [_TransferExporter<Item>]
}

@resultBuilder
public enum TransferRepresentationBuilder<Item> {
    public static func buildExpression<R: TransferRepresentation>(_ expression: R) -> _TransferRepresentationGroup<Item> where R.Item == Item {
        _TransferRepresentationGroup(_exporters: expression._exporters)
    }
    public static func buildBlock(_ components: _TransferRepresentationGroup<Item>...) -> _TransferRepresentationGroup<Item> {
        _TransferRepresentationGroup(_exporters: components.flatMap(\._exporters))
    }
    public static func buildOptional(_ component: _TransferRepresentationGroup<Item>?) -> _TransferRepresentationGroup<Item> {
        component ?? _TransferRepresentationGroup(_exporters: [])
    }
    public static func buildEither(first component: _TransferRepresentationGroup<Item>) -> _TransferRepresentationGroup<Item> { component }
    public static func buildEither(second component: _TransferRepresentationGroup<Item>) -> _TransferRepresentationGroup<Item> { component }
}

extension String: Transferable {
    public static var transferRepresentation: some TransferRepresentation<String> {
        DataRepresentation(contentType: .utf8PlainText, exporting: { Data($0.utf8) }, importing: { String(decoding: $0, as: UTF8.self) })
    }
}

extension Data: Transferable {
    public static var transferRepresentation: some TransferRepresentation<Data> {
        DataRepresentation(contentType: .data, exporting: { $0 }, importing: { $0 })
    }
}

extension URL: Transferable {
    public static var transferRepresentation: some TransferRepresentation<URL> {
        DataRepresentation(contentType: .url, exporting: { Data($0.absoluteString.utf8) },
                           importing: { URL(string: String(decoding: $0, as: UTF8.self)) ?? URL(string: "about:blank")! })
    }
}

/// A dragged value: the payload as it is, plus its type's representations for destinations of
/// other types; or the items of a drag from outside the app (`external`), typed by what the
/// host reported and loaded through the destination type's importers.
public struct _TransferItem {
    package let value: Any
    package let exporters: [_TransferExporter<Any>]
    /// The items of a drag from outside, else empty.
    package let external: [ExternalDragItem]

    package init<T: Transferable>(_ value: T) {
        self.value = value
        external = []
        exporters = T._representationExporters.map { exporter in
            // A waiting export comes along too, so a share link can run it when tapped.
            let asyncExport: ((Any) async -> Any?)? = exporter.asyncExport.map { exportLater in
                { item in
                    guard let item = item as? T else { return nil }
                    return await exportLater(item)
                }
            }
            return _TransferExporter<Any>(contentType: exporter.contentType, exportedType: exporter.exportedType,
                                          export: { ($0 as? T).flatMap(exporter.export) }, importer: nil, asyncExport: asyncExport)
        }
    }

    /// A drag from outside: every item exports its text (`String`), a URL for `text/uri-list`,
    /// its bytes (`Data`) under its content type, and a file as a received file.
    package init(external items: [ExternalDragItem]) {
        value = items
        external = items
        var exporters: [_TransferExporter<Any>] = []
        for item in items {
            let type = UTType(_mime: item.type)
            if let text = item.text, type.isText {
                exporters.append(_TransferExporter(contentType: type, exportedType: String.self, export: { _ in text }, importer: nil))
            }
            if type == .url || type == .fileURL, let text = item.text, let url = URL(string: text.split(whereSeparator: \.isNewline).first.map(String.init) ?? text) {
                exporters.append(_TransferExporter(contentType: type, exportedType: URL.self, export: { _ in url }, importer: nil))
            }
            if let data = item.data ?? item.text.map({ Data($0.utf8) }) {
                exporters.append(_TransferExporter(contentType: type, exportedType: Data.self, export: { _ in data }, importer: nil))
                if let name = item.fileName {
                    // A file: stored where the destination's importer can read it.
                    exporters.append(_TransferExporter(contentType: type, exportedType: SentTransferredFile.self,
                                                       export: { _ in SentTransferredFile(_TransferItem.storeFile(data, name: name)) }, importer: nil))
                }
            }
        }
        self.exporters = exporters
    }

    package var isExternal: Bool { !external.isEmpty }
    /// An outside drag that was only announced: its types are known, its data comes with the drop.
    package var isAnnouncement: Bool { isExternal && external.allSatisfy { ($0.data?.isEmpty ?? true) && ($0.text?.isEmpty ?? true) } }

    /// Whether a destination for `T` takes the item: it loads, or it is an announced outside
    /// drag whose types one of `T`'s importers (or `T` itself, for text, URLs and data) reads.
    package func canLoad<T: Transferable>(as type: T.Type) -> Bool {
        if isAnnouncement {
            let types = external.map { UTType(_mime: $0.type) }
            if T.self == String.self { return types.contains { $0.isText } }
            if T.self == URL.self { return types.contains { $0 == .url || $0 == .fileURL } }
            if T.self == Data.self { return true }
            let wanted = T._representationExporters.filter { $0.importer != nil }.compactMap(\.contentType)
            return types.contains { type in wanted.contains { type.conforms(to: $0) || $0.conforms(to: type) } }
        }
        return load(as: T.self) != nil
    }

    /// The item as `T`: the value itself, a proxy export to `T`, a data export `T` can import,
    /// or a proxy export `T` can import. Data imports match the exporter's content type when
    /// both name one (a JSON importer does not take plain text).
    package func load<T: Transferable>(as type: T.Type) -> T? {
        if let direct = value as? T { return direct }
        for exporter in exporters where exporter.exportedType == T.self {
            if let exported = exporter.export(value) as? T { return exported }
        }
        let importers: [(Any.Type, UTType?, (Any) -> T?)] = T._representationExporters.compactMap { exporter in
            exporter.importer.map { importer in (exporter.exportedType, exporter.contentType, importer) }
        }
        for exporter in exporters {
            // A file representation names `SentTransferredFile` both ways; its importer takes the received file.
            let candidates = importers.filter { $0.0 == exporter.exportedType }
            guard !candidates.isEmpty, let exported = exporter.export(value) else { continue }
            for (_, importedType, importer) in candidates {
                if let importedType, let exportedType = exporter.contentType, !importedType.conforms(to: exportedType), !exportedType.conforms(to: importedType) { continue }
                let payload: Any = (exported as? SentTransferredFile).map { ReceivedTransferredFile($0.file, isOriginalFile: $0.allowAccessingOriginalFile) } ?? exported
                if let imported = importer(payload) { return imported }
            }
        }
        return nil
    }

    /// The item for a host's system drag: its text, URL, bytes under each content type, files.
    package func externalItems() -> [ExternalDragItem] {
        if isExternal { return external }
        var items: [ExternalDragItem] = []
        if let text = value as? String { items.append(ExternalDragItem(type: "text/plain", text: text)) }
        if let url = value as? URL { items.append(ExternalDragItem(type: "text/uri-list", text: url.absoluteString)) }
        for exporter in exporters {
            guard let type = exporter.contentType else { continue }
            if exporter.exportedType == Data.self, let data = exporter.export(value) as? Data {
                let text = type.isText ? String(decoding: data, as: UTF8.self) : nil
                if !(value is String && type.isText) { items.append(ExternalDragItem(type: type._mime, text: text, data: data)) }
            } else if exporter.exportedType == SentTransferredFile.self, let file = exporter.export(value) as? SentTransferredFile {
                items.append(ExternalDragItem(type: type._mime, text: file.file.absoluteString, data: try? Data(contentsOf: file.file), fileName: file.file.lastPathComponent))
            }
        }
        return items
    }

    /// Stores a received file's bytes where `Data(contentsOf:)` reads them: a temporary file, or
    /// an in-memory file on wasm.
    package static func storeFile(_ data: Data, name: String) -> URL {
        #if os(WASI)
        return _MemoryFiles.store(data, name: name)
        #else
        // A folder of its own for each file, so two drops (or pickers) of files with the same
        // name don't write over each other, and a reader never sees a half-written file.
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("swiftui-web-drops-\(ProcessInfo.processInfo.processIdentifier)", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(name)
        try? data.write(to: url, options: .atomic)
        return url
        #endif
    }
}

extension UTType {
    /// The MIME type a browser's `DataTransfer` names, or the identifier itself for the rest.
    package var _mime: String {
        switch identifier {
        case "public.plain-text", "public.text": return "text/plain"
        case "public.utf8-plain-text": return "text/plain"
        case "public.url", "public.file-url": return "text/uri-list"
        case "public.html": return "text/html"
        case "public.json": return "application/json"
        case "public.png": return "image/png"
        case "public.jpeg": return "image/jpeg"
        case "public.rtf": return "text/rtf"
        case "public.xml": return "application/xml"
        case "public.comma-separated-values-text": return "text/csv"
        case "public.data", "public.item", "public.content": return "application/octet-stream"
        default: return identifier
        }
    }

    /// The type for a MIME type (or an identifier) a host reported.
    package init(_mime mime: String) {
        let lower = mime.lowercased()
        let identifier: String
        switch lower.split(separator: ";").first.map(String.init) ?? lower {
        case "text/plain", "text": identifier = "public.utf8-plain-text"
        case "text/uri-list", "url": identifier = "public.url"
        case "text/html": identifier = "public.html"
        case "application/json": identifier = "public.json"
        case "image/png": identifier = "public.png"
        case "image/jpeg", "image/jpg": identifier = "public.jpeg"
        case "text/rtf", "application/rtf": identifier = "public.rtf"
        case "application/xml", "text/xml": identifier = "public.xml"
        case "text/csv": identifier = "public.comma-separated-values-text"
        case "application/octet-stream", "files": identifier = "public.data"
        default: identifier = mime
        }
        self.init(_declared: identifier)
    }

    /// Whether the type is text (its bytes are UTF-8 to read as a string).
    package var isText: Bool {
        // The "text" scan is by UTF-8 bytes: `String.contains(String)` is _StringProcessing's,
        // and any reference to it links that library and the Regex parser (about 1.5 MB of
        // Counter's wasm, decision 0006).
        let utf8 = identifier.utf8
        return identifier.hasPrefix("public.") && (utf8.indices.contains { utf8[$0...].starts(with: "text".utf8) } || identifier == "public.json" || identifier == "public.html" || identifier == "public.xml" || identifier == "public.url")
    }

    /// Whether the type conforms to another: itself, its parents' chain (PNG to image, Swift
    /// source to source code to plain text to text, MPEG-4 to movie to audiovisual content),
    /// the text types (but URLs) to `text`, and everything to `data`, `item` and `content`.
    public func conforms(to other: UTType) -> Bool {
        if self == other { return true }
        if other == .data || other == .item || other == .content { return true }
        if other == .plainText && self == .utf8PlainText { return true }
        if other == .text && isText && self != .url && self != .fileURL { return true }
        return _ancestors.contains(other.identifier)
    }

    /// Every identifier up the type's parents, following both a type's parent and, for the few
    /// types with more than one (an app bundle is a bundle and an application), the others.
    private var _ancestors: Set<String> {
        var found: Set<String> = []
        var pending = [identifier]
        while let current = pending.popLast() {
            let parents = (Self._parents[current].map { [$0] } ?? []) + (Self._otherParents[current] ?? [])
            for parent in parents where found.insert(parent).inserted { pending.append(parent) }
        }
        return found
    }

    /// The further parents of the types with more than one.
    private static let _otherParents: [String: [String]] = [
        "com.apple.application-bundle": ["com.apple.bundle", "com.apple.package"],
        "com.apple.rtfd": ["public.composite-content"],
    ]

    /// Whether the type is a subtype of another (conforms to it and is not it).
    public func isSubtype(of type: UTType) -> Bool { self != type && conforms(to: type) }
    /// Whether another type is a subtype of this one.
    public func isSupertype(of type: UTType) -> Bool { type.isSubtype(of: self) }

    /// The types this one conforms to, through its parents.
    public var supertypes: Set<UTType> {
        var found: Set<UTType> = [.data, .item, .content]
        for parent in _ancestors { found.insert(UTType(_declared: parent)) }
        if isText && self != .url && self != .fileURL { found.insert(.text) }
        found.remove(self)
        return found
    }

    /// Each type's parent, for the common types.
    private static let _parents: [String: String] = [
        "public.utf8-plain-text": "public.plain-text", "public.utf16-plain-text": "public.plain-text",
        "public.plain-text": "public.text", "public.html": "public.text", "public.xml": "public.text",
        "public.json": "public.text", "public.rtf": "public.text", "public.yaml": "public.text", "public.log": "public.text",
        "public.comma-separated-values-text": "public.delimited-values-text", "public.tab-separated-values-text": "public.delimited-values-text",
        "public.delimited-values-text": "public.text", "public.source-code": "public.plain-text",
        "public.swift-source": "public.source-code", "com.netscape.javascript-source": "public.source-code",
        "public.png": "public.image", "public.jpeg": "public.image", "com.compuserve.gif": "public.image",
        "public.heic": "public.image", "public.tiff": "public.image", "com.microsoft.bmp": "public.image",
        "public.svg-image": "public.image", "org.webmproject.webp": "public.image",
        "public.movie": "public.audiovisual-content", "public.video": "public.movie",
        "public.mpeg-4": "public.movie", "com.apple.quicktime-movie": "public.movie",
        "public.audio": "public.audiovisual-content", "public.mp3": "public.audio",
        "public.mpeg-4-audio": "public.audio", "com.microsoft.waveform-audio": "public.audio",
        "com.adobe.pdf": "public.composite-content", "org.idpf.epub-container": "public.composite-content",
        "public.zip-archive": "public.archive", "org.gnu.gnu-zip-archive": "public.archive",
        "public.folder": "public.directory", "public.file-url": "public.url",
        "com.apple.haptics.ahap": "public.json", "public.aiff-audio": "public.audio", "com.apple.alias-file": "com.apple.resolvable", "com.apple.archive": "public.archive", "com.apple.protected-mpeg-4-audio": "public.audio", "com.apple.protected-mpeg-4-video": "public.movie", "com.apple.applescript.text": "public.script", "com.apple.application": "public.executable", "com.apple.application-bundle": "com.apple.application", "com.apple.application-and-system-extension": "com.apple.bundle", "public.assembly-source": "public.source-code", "public.avi": "public.movie", "com.apple.binary-property-list": "com.apple.property-list", "com.apple.bundle": "public.directory", "public.bzip2-archive": "public.archive", "public.c-header": "public.source-code", "public.c-plus-plus-header": "public.source-code", "public.c-plus-plus-source": "public.source-code", "public.c-source": "public.source-code", "public.css": "public.text", "public.disk-image": "public.archive", "com.adobe.raw-image": "public.camera-raw-image", "com.microsoft.windows-executable": "public.executable", "com.ilm.openexr-image": "public.image", "com.apple.framework": "com.apple.bundle", "public.geojson": "public.json", "public.heics": "public.image", "public.heif": "public.image", "com.apple.icns": "public.image", "com.microsoft.ico": "public.image", "public.jpeg-xl": "public.image", "public.m3u-playlist": "public.playlist", "public.make-source": "public.source-code", "public.midi-audio": "public.audio", "com.apple.mount-point": "public.folder", "public.mpeg": "public.movie", "public.mpeg-2-transport-stream": "public.movie", "public.mpeg-2-video": "public.movie", "public.objective-c-plus-plus-source": "public.source-code", "public.objective-c-source": "public.source-code", "com.apple.applescript.script": "public.script", "com.apple.applescript.script-bundle": "com.apple.bundle", "com.apple.package": "public.directory", "public.perl-script": "public.script", "public.php-script": "public.script", "com.apple.plugin": "com.apple.bundle", "public.python-script": "public.script", "com.apple.quicklook-generator": "com.apple.bundle", "public.camera-raw-image": "public.image", "com.apple.rtfd": "com.apple.package", "public.ruby-script": "public.script", "public.script": "public.source-code", "public.shell-script": "public.script", "com.apple.metadata-importer": "com.apple.bundle", "public.symlink": "com.apple.resolvable", "com.apple.systempreference.prefpane": "com.apple.bundle", "public.tar-archive": "public.archive", "public.unix-executable": "public.executable", "com.pixar.universal-scene-description": "public.3d-content", "com.pixar.universal-scene-description-mobile": "public.3d-content", "public.utf16-external-plain-text": "public.plain-text", "public.utf8-tab-separated-values-text": "public.tab-separated-values-text", "public.volume": "public.folder", "com.apple.xml-property-list": "com.apple.property-list", "com.apple.xpc-service": "com.apple.bundle",
    ]

    /// The MIME type a browser or a server names the type with; nil when none is known.
    public var preferredMIMEType: String? {
        switch identifier {
        case "public.data", "public.item", "public.content": return nil
        case "com.compuserve.gif": return "image/gif"
        case "public.heic": return "image/heic"
        case "public.tiff": return "image/tiff"
        case "com.microsoft.bmp": return "image/bmp"
        case "public.svg-image": return "image/svg+xml"
        case "org.webmproject.webp": return "image/webp"
        case "public.mpeg-4": return "video/mp4"
        case "com.apple.quicktime-movie": return "video/quicktime"
        case "public.mp3": return "audio/mpeg"
        case "public.mpeg-4-audio": return "audio/mp4"
        case "com.microsoft.waveform-audio": return "audio/wav"
        case "public.zip-archive": return "application/zip"
        case "org.gnu.gnu-zip-archive": return "application/gzip"
        case "com.adobe.pdf": return "application/pdf"
        case "public.vcard": return "text/vcard"
        case "public.yaml": return "application/x-yaml"
        case "com.netscape.javascript-source": return "text/javascript"
        case "public.tab-separated-values-text": return "text/tab-separated-values"
        case "org.idpf.epub-container": return "application/epub+zip"
        case "public.aiff-audio": return "audio/aiff"
        case "public.avi": return "video/avi"
        case "public.bzip2-archive": return "application/x-bzip2"
        case "public.calendar-event": return "text/calendar"
        case "public.css": return "text/css"
        case "com.adobe.raw-image": return "image/x-adobe-dng"
        case "com.ilm.openexr-image": return "image/x-exr"
        case "public.geojson": return "application/geo+json"
        case "public.heics": return "image/heic-sequence"
        case "public.heif": return "image/heif"
        case "com.microsoft.ico": return "image/vnd.microsoft.icon"
        case "public.jpeg-xl": return "image/jxl"
        case "public.m3u-playlist": return "audio/mpegurl"
        case "public.midi-audio": return "audio/midi"
        case "public.mpeg": return "video/mpeg"
        case "public.mpeg-2-transport-stream": return "video/mp2t"
        case "public.perl-script": return "text/x-perl-script"
        case "public.php-script": return "text/php"
        case "com.rsa.pkcs-12": return "application/x-pkcs12"
        case "public.python-script": return "text/x-python-script"
        case "public.ruby-script": return "text/x-ruby-script"
        case "public.shell-script": return "application/x-sh"
        case "public.tar-archive": return "application/x-tar"
        case "com.pixar.universal-scene-description-mobile": return "model/vnd.usdz+zip"
        case "com.apple.webarchive": return "application/x-webarchive"
        case "public.x509-certificate": return "application/x-x509-ca-cert"
        default:
            let mime = _mime
            return mime == identifier ? nil : mime
        }
    }

    /// The type a MIME type names, where one is known.
    public init?(mimeType: String, conformingTo supertype: UTType = .data) {
        let lower = String((mimeType.lowercased().split(separator: ";").first ?? "").filter { $0 != " " })
        let extra: [String: String] = [
            "image/gif": "com.compuserve.gif", "image/heic": "public.heic", "image/tiff": "public.tiff", "image/bmp": "com.microsoft.bmp",
            "image/svg+xml": "public.svg-image", "image/webp": "org.webmproject.webp", "video/mp4": "public.mpeg-4",
            "video/quicktime": "com.apple.quicktime-movie", "audio/mpeg": "public.mp3", "audio/mp4": "public.mpeg-4-audio",
            "audio/wav": "com.microsoft.waveform-audio", "application/zip": "public.zip-archive", "application/gzip": "org.gnu.gnu-zip-archive",
            "application/pdf": "com.adobe.pdf", "text/vcard": "public.vcard", "text/javascript": "com.netscape.javascript-source",
            "text/tab-separated-values": "public.tab-separated-values-text", "application/epub+zip": "org.idpf.epub-container",
            "audio/aiff": "public.aiff-audio", "video/avi": "public.avi", "application/x-bzip2": "public.bzip2-archive", "text/calendar": "public.calendar-event", "text/css": "public.css", "image/x-adobe-dng": "com.adobe.raw-image", "image/x-exr": "com.ilm.openexr-image", "application/geo+json": "public.geojson", "image/heic-sequence": "public.heics", "image/heif": "public.heif", "image/vnd.microsoft.icon": "com.microsoft.ico", "image/jxl": "public.jpeg-xl", "audio/mpegurl": "public.m3u-playlist", "audio/midi": "public.midi-audio", "video/mpeg": "public.mpeg", "video/mp2t": "public.mpeg-2-transport-stream", "text/x-perl-script": "public.perl-script", "text/php": "public.php-script", "application/x-pkcs12": "com.rsa.pkcs-12", "text/x-python-script": "public.python-script", "text/x-ruby-script": "public.ruby-script", "application/x-sh": "public.shell-script", "application/x-tar": "public.tar-archive", "model/vnd.usdz+zip": "com.pixar.universal-scene-description-mobile", "application/x-webarchive": "com.apple.webarchive", "application/x-x509-ca-cert": "public.x509-certificate",
        ]
        if let identifier = extra[lower] {
            self = UTType(_declared: identifier)
        } else {
            let type = UTType(_mime: lower)
            guard type.identifier != lower, type != .data else { return nil }
            self = type
        }
        guard conforms(to: supertype) else { return nil }
    }

    /// The type for a filename extension that conforms to the given type.
    public init?(filenameExtension: String, conformingTo supertype: UTType) {
        guard let type = UTType(filenameExtension: filenameExtension), type.conforms(to: supertype) else { return nil }
        self = type
    }

    /// The type's tags: the filename extensions that name it (the preferred one first) and its
    /// MIME type, where it has them.
    public var tags: [UTTagClass: [String]] {
        var tags: [UTTagClass: [String]] = [:]
        let extensions = _filenameExtensionTags
        if !extensions.isEmpty { tags[.filenameExtension] = extensions }
        if let mime = preferredMIMEType { tags[.mimeType] = [mime] }
        return tags
    }

    /// The type a tag names (a filename extension or a MIME type), conforming to the given type.
    /// Apple's makes a dynamic type for a tag nobody declares; here that is nil, as it is for a
    /// tag class other than those two.
    public init?(tag: String, tagClass: UTTagClass, conformingTo supertype: UTType?) {
        let found: UTType?
        switch tagClass {
        case .filenameExtension: found = UTType(filenameExtension: tag)
        case .mimeType: found = UTType(mimeType: tag)
        default: found = nil
        }
        guard let type = found, supertype.map(type.conforms(to:)) ?? true else { return nil }
        self = type
    }

    /// The types a tag names that conform to the given type: the one known here, or none.
    public static func types(tag: String, tagClass: UTTagClass, conformingTo supertype: UTType?) -> [UTType] {
        UTType(tag: tag, tagClass: tagClass, conformingTo: supertype).map { [$0] } ?? []
    }
}

// MARK: - Modifiers

public struct _DraggableModifier<Payload: Transferable, Preview: View> {
    package let payload: () -> Payload
    package let preview: (() -> Preview)?
}

extension _DraggableModifier: ViewModifier {
    public typealias Body = Never
    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        DraggableNode(context)
    }
}

public struct _DropDestinationModifier<T: Transferable> {
    package let action: ([T], CGPoint) -> Bool
    package let isTargeted: (Bool) -> Void
    /// A disabled destination accepts nothing, so drags pass over it untargeted.
    package var isEnabled = true
    /// The iOS 26 form's action, which also gets the destination's size.
    package var sessionAction: (([T], CGPoint, CGSize) -> Void)?
}

extension _DropDestinationModifier: ViewModifier {
    public typealias Body = Never
    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        DropDestinationNode(context)
    }
}

extension View {
    /// macOS Services: accepted for API compatibility; there are no system services in a browser,
    /// and the native host does not register with them.
    nonisolated public func exportableToServices<T: Transferable>(_ payload: @autoclosure @escaping () -> [T]) -> some View { self }
    nonisolated public func exportableToServices<T: Transferable>(_ payload: @autoclosure @escaping () -> [T], onEdit: @escaping ([T]) -> Bool) -> some View { self }

    /// Makes this view a drag source for `payload`; the view itself is the drag preview.
    nonisolated public func draggable<T: Transferable>(_ payload: @autoclosure @escaping () -> T) -> some View {
        modifier(_DraggableModifier<T, EmptyView>(payload: payload, preview: nil))
    }

    /// Makes this view a drag source for `payload`, dragging `preview`. As in SwiftUI the preview
    /// closure is not escaping: it is built here, and the view it returns is what is dragged.
    nonisolated public func draggable<T: Transferable, V: View>(_ payload: @autoclosure @escaping () -> T, @ViewBuilder preview: () -> V) -> some View {
        let view = preview()
        return modifier(_DraggableModifier(payload: payload, preview: { view }))
    }

    /// Makes this view a drop destination for dragged values of `payloadType`. `action` gets the
    /// values and the drop point in the view's coordinates and returns whether it took them.
    nonisolated public func dropDestination<T: Transferable>(for payloadType: T.Type = T.self,
                                                             action: @escaping ([T], CGPoint) -> Bool,
                                                             isTargeted: @escaping (Bool) -> Void = { _ in }) -> some View {
        modifier(_DropDestinationModifier(action: action, isTargeted: isTargeted))
    }

    /// Makes this view a drop destination for dragged values of `type` (iOS 26). `action` gets
    /// the values and a drop session that has ended with a copy; while `isEnabled` is false the
    /// view takes no drops.
    nonisolated public func dropDestination<T: Transferable>(for type: T.Type = T.self, isEnabled: Bool = true,
                                                             action: @escaping ([T], DropSession) -> Void) -> some View {
        var destination = _DropDestinationModifier<T>(action: { _, _ in false }, isTargeted: { _ in })
        destination.isEnabled = isEnabled
        destination.sessionAction = { values, point, size in
            action(values, DropSession(location: point, size: size, itemsCount: values.count, phase: .ended(.copy)))
        }
        return modifier(destination)
    }
}
