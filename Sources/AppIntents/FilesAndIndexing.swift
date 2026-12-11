// More of AppIntents' values: an entity property that names the Spotlight attribute it fills,
// an `OpenURLIntent` made from an entity, case or intent that has a URL, and an intent file
// written to disk for code that wants a file URL. Nothing indexes entities on the web, so a
// property's Spotlight key is accepted and not used.
import WebFoundation
import SwiftUI
import CoreSpotlight

// MARK: Properties and Spotlight

extension EntityProperty {
    /// A property that fills one of Spotlight's attributes: `@Property(indexingKey: \.displayName)`.
    public convenience init<IndexingValue>(indexingKey: KeyPath<CSSearchableItemAttributeSet, IndexingValue>) {
        self.init(title: "")
    }

    public convenience init<IndexingValue>(title: LocalizedStringResource, indexingKey: KeyPath<CSSearchableItemAttributeSet, IndexingValue>) {
        self.init(title: title)
    }

    public convenience init<IndexingValue>(identifier: String, indexingKey: KeyPath<CSSearchableItemAttributeSet, IndexingValue>) {
        self.init(identifier: identifier)
    }

    public convenience init<IndexingValue>(identifier: String, title: LocalizedStringResource, indexingKey: KeyPath<CSSearchableItemAttributeSet, IndexingValue>) {
        self.init(identifier: identifier, title: title)
    }

    /// A property that fills one of the app's own Spotlight attributes.
    public convenience init(customIndexingKey: CSCustomAttributeKey) {
        self.init(title: LocalizedStringResource(stringLiteral: customIndexingKey.keyName))
    }

    public convenience init(title: LocalizedStringResource, customIndexingKey: CSCustomAttributeKey) {
        self.init(title: title)
    }

    public convenience init(identifier: String, customIndexingKey: CSCustomAttributeKey) {
        self.init(identifier: identifier)
    }

    public convenience init(identifier: String, title: LocalizedStringResource, customIndexingKey: CSCustomAttributeKey) {
        self.init(identifier: identifier, title: title)
    }
}

// MARK: Opening a URL

extension OpenURLIntent {
    /// Opens an entity's URL, from its type's `urlRepresentation`.
    public init<Entity: URLRepresentableEntity>(urlRepresentable entity: Entity) {
        self.init()
        if let url = Entity.urlRepresentation._url(for: entity) { self.url = url }
    }

    /// Opens a case's URL, from its type's `urlRepresentation`.
    public init<Enum: URLRepresentableEnum>(urlRepresentable value: Enum) {
        self.init()
        if let url = Enum.urlRepresentation._url(for: value) { self.url = url }
    }

    /// Opens an intent's URL, its parameters in place.
    public init<Intent: URLRepresentableIntent>(urlRepresentable intent: Intent) {
        self.init()
        if let url = Intent.urlRepresentation._url(for: intent) { self.url = url }
    }
}

// MARK: Files

extension IntentFile.IntentFileError: CustomNSError {
    public static var errorDomain: String { "AppIntents.IntentFile.IntentFileError" }

    public var errorCode: Int {
        switch self {
        case .failedToLoadData: 0
        case .failedToLoadFile: 1
        }
    }

    public var errorUserInfo: [String: Any] { [:] }
}

extension IntentFile {
    /// The file on disk, at the file's own URL or in a copy: `destinationDirectory`, or the
    /// temporary directory when there is none. The copy is the caller's to remove.
    public func file(contentType: UTType? = nil, destinationDirectory: URL? = nil) async throws -> URL {
        if destinationDirectory == nil, let fileURL { return fileURL }
        return try await copy(contentType: contentType, to: destinationDirectory ?? FileManager.default.temporaryDirectory,
                              named: filename.isEmpty ? "File" : filename)
    }

    /// Writes the file's contents to `directory`; never over the file itself.
    private func copy(contentType: UTType?, to directory: URL, named name: String) async throws -> URL {
        let contents = try await data(contentType: contentType ?? type ?? .data)
        var destination = directory.appendingPathComponent(name)
        if let fileURL, destination.standardizedFileURL == fileURL.standardizedFileURL {
            destination = directory.appendingPathComponent("\(UUID().uuidString)-\(name)")
        }
        do { try contents.write(to: destination) } catch { throw IntentFileError.failedToLoadData }
        return destination
    }

    /// Hands the file to `fileHandler` as a URL, and whether that is the file itself (only when
    /// `allowOpenInPlace` and the file has a URL); a copy is removed once the handler returns.
    public func withFile<Result>(contentType: UTType? = nil, allowOpenInPlace: Bool = false,
                                 fileHandler: (URL, Bool) async throws -> Result) async throws -> Result {
        if allowOpenInPlace, let fileURL { return try await fileHandler(fileURL, true) }
        let copied = try await copy(contentType: contentType, to: FileManager.default.temporaryDirectory,
                                  named: "\(UUID().uuidString)-\(filename.isEmpty ? "File" : filename)")
        defer { try? FileManager.default.removeItem(at: copied) }
        return try await fileHandler(copied, false)
    }
}

extension IntentFile: Codable {
    private enum CodingKeys: String, CodingKey {
        case filename, fileURL, type, data, removedOnCompletion
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let filename = try container.decode(String.self, forKey: .filename)
        let type = try container.decodeIfPresent(UTType.self, forKey: .type)
        if let fileURL = try container.decodeIfPresent(URL.self, forKey: .fileURL) {
            self.init(fileURL: fileURL, filename: filename, type: type)
        } else {
            self.init(data: try container.decode(Data.self, forKey: .data), filename: filename, type: type)
        }
        removedOnCompletion = try container.decodeIfPresent(Bool.self, forKey: .removedOnCompletion) ?? false
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(filename, forKey: .filename)
        try container.encodeIfPresent(type, forKey: .type)
        if let fileURL {
            try container.encode(fileURL, forKey: .fileURL)
        } else {
            try container.encode(data, forKey: .data)
        }
        try container.encode(removedOnCompletion, forKey: .removedOnCompletion)
    }
}
