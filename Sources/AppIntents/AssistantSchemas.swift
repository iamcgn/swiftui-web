// Apple Intelligence's assistant schemas: the shapes of intents, entities and enums Siri
// already understands (open a photo, create a slide, send a draft), named as
// `.photos.openAsset` in `@AssistantIntent(schema:)`, `@AssistantEntity(schema:)` and
// `@AssistantEnum(schema:)`. The macros mark the type as conforming to its schema; on the web
// no assistant reads them, so a schema intent runs like any other intent, from the app's own
// buttons, shortcuts and widgets.
import WebFoundation

/// The schemas an app's intents, entities and enums can take on, by domain.
public struct AssistantSchemas: Sendable {
    /// A schema an intent can take on.
    public protocol IntentSchema: Sendable {}
    /// A schema an entity can take on.
    public protocol EntitySchema: Sendable {}
    /// A schema an enum can take on.
    public protocol EnumSchema: Sendable {}

    /// An intent schema, as `.domain.name`.
    public struct Intent: IntentSchema, Hashable, CustomStringConvertible {
        /// The domain and name, as `photos.openAsset` or `photos.asset`.
        public let identifier: String
        package init(_ domain: String, _ name: String) { identifier = domain + "." + name }
        public var description: String { identifier }
        public static var assistant: AssistantIntent { AssistantIntent() }
        public static var books: BooksIntent { BooksIntent() }
        public static var browser: BrowserIntent { BrowserIntent() }
        public static var camera: CameraIntent { CameraIntent() }
        public static var files: FilesIntent { FilesIntent() }
        public static var journal: JournalIntent { JournalIntent() }
        public static var mail: MailIntent { MailIntent() }
        public static var photos: PhotosIntent { PhotosIntent() }
        public static var presentation: PresentationIntent { PresentationIntent() }
        public static var reader: ReaderIntent { ReaderIntent() }
        public static var spreadsheet: SpreadsheetIntent { SpreadsheetIntent() }
        public static var system: SystemIntent { SystemIntent() }
        public static var visualIntelligence: VisualIntelligenceIntent { VisualIntelligenceIntent() }
        public static var whiteboard: WhiteboardIntent { WhiteboardIntent() }
        public static var wordProcessor: WordProcessorIntent { WordProcessorIntent() }
    }

    /// An entity schema, as `.domain.name`.
    public struct Entity: EntitySchema, Hashable, CustomStringConvertible {
        /// The domain and name, as `photos.openAsset` or `photos.asset`.
        public let identifier: String
        package init(_ domain: String, _ name: String) { identifier = domain + "." + name }
        public var description: String { identifier }
        public static var books: BooksEntity { BooksEntity() }
        public static var browser: BrowserEntity { BrowserEntity() }
        public static var files: FilesEntity { FilesEntity() }
        public static var journal: JournalEntity { JournalEntity() }
        public static var mail: MailEntity { MailEntity() }
        public static var photos: PhotosEntity { PhotosEntity() }
        public static var presentation: PresentationEntity { PresentationEntity() }
        public static var reader: ReaderEntity { ReaderEntity() }
        public static var spreadsheet: SpreadsheetEntity { SpreadsheetEntity() }
        public static var whiteboard: WhiteboardEntity { WhiteboardEntity() }
        public static var wordProcessor: WordProcessorEntity { WordProcessorEntity() }
    }

    /// An enum schema, as `.domain.name`.
    public struct Enum: EnumSchema, Hashable, CustomStringConvertible {
        /// The domain and name, as `photos.openAsset` or `photos.asset`.
        public let identifier: String
        package init(_ domain: String, _ name: String) { identifier = domain + "." + name }
        public var description: String { identifier }
        public static var books: BooksEnum { BooksEnum() }
        public static var browser: BrowserEnum { BrowserEnum() }
        public static var camera: CameraEnum { CameraEnum() }
        public static var photos: PhotosEnum { PhotosEnum() }
        public static var reader: ReaderEnum { ReaderEnum() }
        public static var whiteboard: WhiteboardEnum { WhiteboardEnum() }
    }

    /// The assistant domain's intent schemas.
    public struct AssistantIntent: Sendable {
        public var activate: Intent { Intent("assistant", "activate") }
    }

    /// The books domain's intent schemas.
    public struct BooksIntent: Sendable {
        public var navigatePage: Intent { Intent("books", "navigatePage") }
        public var openBook: Intent { Intent("books", "openBook") }
        public var playAudiobook: Intent { Intent("books", "playAudiobook") }
        public var search: Intent { Intent("books", "search") }
        public var updateCharacterSpacing: Intent { Intent("books", "updateCharacterSpacing") }
        public var updateFontSize: Intent { Intent("books", "updateFontSize") }
        public var updateLineSpacing: Intent { Intent("books", "updateLineSpacing") }
        public var updateSettings: Intent { Intent("books", "updateSettings") }
        public var updateWordSpacing: Intent { Intent("books", "updateWordSpacing") }
    }

    /// The browser domain's intent schemas.
    public struct BrowserIntent: Sendable {
        public var bookmarkTab: Intent { Intent("browser", "bookmarkTab") }
        public var bookmarkURL: Intent { Intent("browser", "bookmarkURL") }
        public var clearHistory: Intent { Intent("browser", "clearHistory") }
        public var closeTabs: Intent { Intent("browser", "closeTabs") }
        public var closeWindows: Intent { Intent("browser", "closeWindows") }
        public var createTab: Intent { Intent("browser", "createTab") }
        public var createWindow: Intent { Intent("browser", "createWindow") }
        public var deleteBookmarks: Intent { Intent("browser", "deleteBookmarks") }
        public var findOnPage: Intent { Intent("browser", "findOnPage") }
        public var openBookmark: Intent { Intent("browser", "openBookmark") }
        public var openURLInTab: Intent { Intent("browser", "openURLInTab") }
        public var search: Intent { Intent("browser", "search") }
        public var switchTab: Intent { Intent("browser", "switchTab") }
    }

    /// The camera domain's intent schemas.
    public struct CameraIntent: Sendable {
        public var openInCaptureMode: Intent { Intent("camera", "openInCaptureMode") }
        public var setDevice: Intent { Intent("camera", "setDevice") }
        public var startCapture: Intent { Intent("camera", "startCapture") }
        public var stopCapture: Intent { Intent("camera", "stopCapture") }
        public var switchDevice: Intent { Intent("camera", "switchDevice") }
    }

    /// The files domain's intent schemas.
    public struct FilesIntent: Sendable {
        public var createFolder: Intent { Intent("files", "createFolder") }
        public var deleteFiles: Intent { Intent("files", "deleteFiles") }
        public var moveFiles: Intent { Intent("files", "moveFiles") }
        public var openFile: Intent { Intent("files", "openFile") }
        public var renameFile: Intent { Intent("files", "renameFile") }
    }

    /// The journal domain's intent schemas.
    public struct JournalIntent: Sendable {
        public var createAudioEntry: Intent { Intent("journal", "createAudioEntry") }
        public var createEntry: Intent { Intent("journal", "createEntry") }
        public var deleteEntry: Intent { Intent("journal", "deleteEntry") }
        public var search: Intent { Intent("journal", "search") }
        public var updateEntry: Intent { Intent("journal", "updateEntry") }
    }

    /// The mail domain's intent schemas.
    public struct MailIntent: Sendable {
        public var archiveMail: Intent { Intent("mail", "archiveMail") }
        public var createDraft: Intent { Intent("mail", "createDraft") }
        public var deleteDraft: Intent { Intent("mail", "deleteDraft") }
        public var deleteMail: Intent { Intent("mail", "deleteMail") }
        public var forwardMail: Intent { Intent("mail", "forwardMail") }
        public var replyMail: Intent { Intent("mail", "replyMail") }
        public var saveDraft: Intent { Intent("mail", "saveDraft") }
        public var sendDraft: Intent { Intent("mail", "sendDraft") }
        public var updateDraft: Intent { Intent("mail", "updateDraft") }
        public var updateMail: Intent { Intent("mail", "updateMail") }
    }

    /// The photos domain's intent schemas.
    public struct PhotosIntent: Sendable {
        public var addAssetsToAlbum: Intent { Intent("photos", "addAssetsToAlbum") }
        public var cleanupPhoto: Intent { Intent("photos", "cleanupPhoto") }
        public var copyEdits: Intent { Intent("photos", "copyEdits") }
        public var createAlbum: Intent { Intent("photos", "createAlbum") }
        public var createAssets: Intent { Intent("photos", "createAssets") }
        public var crop: Intent { Intent("photos", "crop") }
        public var deleteAlbum: Intent { Intent("photos", "deleteAlbum") }
        public var deleteAssets: Intent { Intent("photos", "deleteAssets") }
        public var duplicateAssets: Intent { Intent("photos", "duplicateAssets") }
        public var openAlbum: Intent { Intent("photos", "openAlbum") }
        public var openAsset: Intent { Intent("photos", "openAsset") }
        public var pasteEdits: Intent { Intent("photos", "pasteEdits") }
        public var postToSharedAlbum: Intent { Intent("photos", "postToSharedAlbum") }
        public var removeAssetsFromAlbum: Intent { Intent("photos", "removeAssetsFromAlbum") }
        public var search: Intent { Intent("photos", "search") }
        public var setDepth: Intent { Intent("photos", "setDepth") }
        public var setExposure: Intent { Intent("photos", "setExposure") }
        public var setFilter: Intent { Intent("photos", "setFilter") }
        public var setRotation: Intent { Intent("photos", "setRotation") }
        public var setSaturation: Intent { Intent("photos", "setSaturation") }
        public var setWarmth: Intent { Intent("photos", "setWarmth") }
        public var straighten: Intent { Intent("photos", "straighten") }
        public var toggleDepth: Intent { Intent("photos", "toggleDepth") }
        public var toggleSuggestedEdits: Intent { Intent("photos", "toggleSuggestedEdits") }
        public var updateAlbum: Intent { Intent("photos", "updateAlbum") }
        public var updateAsset: Intent { Intent("photos", "updateAsset") }
        public var updateRecognizedPerson: Intent { Intent("photos", "updateRecognizedPerson") }
    }

    /// The presentation domain's intent schemas.
    public struct PresentationIntent: Sendable {
        public var addAudioToSlide: Intent { Intent("presentation", "addAudioToSlide") }
        public var addCommentToSlide: Intent { Intent("presentation", "addCommentToSlide") }
        public var addImageToSlide: Intent { Intent("presentation", "addImageToSlide") }
        public var addTextBoxToSlide: Intent { Intent("presentation", "addTextBoxToSlide") }
        public var addVideoToSlide: Intent { Intent("presentation", "addVideoToSlide") }
        public var addWebVideoToSlide: Intent { Intent("presentation", "addWebVideoToSlide") }
        public var create: Intent { Intent("presentation", "create") }
        public var createSlide: Intent { Intent("presentation", "createSlide") }
        public var deleteSlide: Intent { Intent("presentation", "deleteSlide") }
        public var `open`: Intent { Intent("presentation", "open") }
        public var openSlide: Intent { Intent("presentation", "openSlide") }
        public var setSlideTitle: Intent { Intent("presentation", "setSlideTitle") }
        public var startPlayback: Intent { Intent("presentation", "startPlayback") }
        public var stopPlayback: Intent { Intent("presentation", "stopPlayback") }
        public var update: Intent { Intent("presentation", "update") }
    }

    /// The reader domain's intent schemas.
    public struct ReaderIntent: Sendable {
        public var deletePages: Intent { Intent("reader", "deletePages") }
        public var enhanceDocuments: Intent { Intent("reader", "enhanceDocuments") }
        public var insertPages: Intent { Intent("reader", "insertPages") }
        public var openDocument: Intent { Intent("reader", "openDocument") }
        public var openPage: Intent { Intent("reader", "openPage") }
        public var resizeDocuments: Intent { Intent("reader", "resizeDocuments") }
        public var rotateDocuments: Intent { Intent("reader", "rotateDocuments") }
        public var rotatePages: Intent { Intent("reader", "rotatePages") }
        public var searchDocuments: Intent { Intent("reader", "searchDocuments") }
    }

    /// The spreadsheet domain's intent schemas.
    public struct SpreadsheetIntent: Sendable {
        public var addAudioToSheet: Intent { Intent("spreadsheet", "addAudioToSheet") }
        public var addCommentToSheet: Intent { Intent("spreadsheet", "addCommentToSheet") }
        public var addImageToSheet: Intent { Intent("spreadsheet", "addImageToSheet") }
        public var addTextBoxToSheet: Intent { Intent("spreadsheet", "addTextBoxToSheet") }
        public var addVideoToSheet: Intent { Intent("spreadsheet", "addVideoToSheet") }
        public var addWebVideoToSheet: Intent { Intent("spreadsheet", "addWebVideoToSheet") }
        public var create: Intent { Intent("spreadsheet", "create") }
        public var createSheet: Intent { Intent("spreadsheet", "createSheet") }
        public var delete: Intent { Intent("spreadsheet", "delete") }
        public var deleteSheet: Intent { Intent("spreadsheet", "deleteSheet") }
        public var `open`: Intent { Intent("spreadsheet", "open") }
        public var openSheet: Intent { Intent("spreadsheet", "openSheet") }
        public var update: Intent { Intent("spreadsheet", "update") }
        public var updateSheet: Intent { Intent("spreadsheet", "updateSheet") }
    }

    /// The system domain's intent schemas.
    public struct SystemIntent: Sendable {
        public var search: Intent { Intent("system", "search") }
    }

    /// The visualIntelligence domain's intent schemas.
    public struct VisualIntelligenceIntent: Sendable {
        public var semanticContentSearch: Intent { Intent("visualIntelligence", "semanticContentSearch") }
    }

    /// The whiteboard domain's intent schemas.
    public struct WhiteboardIntent: Sendable {
        public var createBoard: Intent { Intent("whiteboard", "createBoard") }
        public var createItem: Intent { Intent("whiteboard", "createItem") }
        public var deleteBoard: Intent { Intent("whiteboard", "deleteBoard") }
        public var deleteItem: Intent { Intent("whiteboard", "deleteItem") }
        public var openBoard: Intent { Intent("whiteboard", "openBoard") }
        public var updateBoard: Intent { Intent("whiteboard", "updateBoard") }
        public var updateItem: Intent { Intent("whiteboard", "updateItem") }
    }

    /// The wordProcessor domain's intent schemas.
    public struct WordProcessorIntent: Sendable {
        public var addAudioToPage: Intent { Intent("wordProcessor", "addAudioToPage") }
        public var addImageToPage: Intent { Intent("wordProcessor", "addImageToPage") }
        public var addTextBoxToPage: Intent { Intent("wordProcessor", "addTextBoxToPage") }
        public var addVideoToPage: Intent { Intent("wordProcessor", "addVideoToPage") }
        public var addWebVideoToPage: Intent { Intent("wordProcessor", "addWebVideoToPage") }
        public var create: Intent { Intent("wordProcessor", "create") }
        public var createPage: Intent { Intent("wordProcessor", "createPage") }
        public var `open`: Intent { Intent("wordProcessor", "open") }
        public var openPage: Intent { Intent("wordProcessor", "openPage") }
    }

    /// The books domain's entity schemas.
    public struct BooksEntity: Sendable {
        public var audiobook: Entity { Entity("books", "audiobook") }
        public var book: Entity { Entity("books", "book") }
        public var settings: Entity { Entity("books", "settings") }
    }

    /// The browser domain's entity schemas.
    public struct BrowserEntity: Sendable {
        public var bookmark: Entity { Entity("browser", "bookmark") }
        public var tab: Entity { Entity("browser", "tab") }
        public var window: Entity { Entity("browser", "window") }
    }

    /// The files domain's entity schemas.
    public struct FilesEntity: Sendable {
        public var file: Entity { Entity("files", "file") }
    }

    /// The journal domain's entity schemas.
    public struct JournalEntity: Sendable {
        public var entry: Entity { Entity("journal", "entry") }
    }

    /// The mail domain's entity schemas.
    public struct MailEntity: Sendable {
        public var account: Entity { Entity("mail", "account") }
        public var draft: Entity { Entity("mail", "draft") }
        public var mailbox: Entity { Entity("mail", "mailbox") }
        public var message: Entity { Entity("mail", "message") }
    }

    /// The photos domain's entity schemas.
    public struct PhotosEntity: Sendable {
        public var album: Entity { Entity("photos", "album") }
        public var asset: Entity { Entity("photos", "asset") }
        public var recognizedPerson: Entity { Entity("photos", "recognizedPerson") }
    }

    /// The presentation domain's entity schemas.
    public struct PresentationEntity: Sendable {
        public var document: Entity { Entity("presentation", "document") }
        public var slide: Entity { Entity("presentation", "slide") }
        public var template: Entity { Entity("presentation", "template") }
    }

    /// The reader domain's entity schemas.
    public struct ReaderEntity: Sendable {
        public var document: Entity { Entity("reader", "document") }
        public var page: Entity { Entity("reader", "page") }
    }

    /// The spreadsheet domain's entity schemas.
    public struct SpreadsheetEntity: Sendable {
        public var document: Entity { Entity("spreadsheet", "document") }
        public var sheet: Entity { Entity("spreadsheet", "sheet") }
        public var template: Entity { Entity("spreadsheet", "template") }
    }

    /// The whiteboard domain's entity schemas.
    public struct WhiteboardEntity: Sendable {
        public var board: Entity { Entity("whiteboard", "board") }
        public var item: Entity { Entity("whiteboard", "item") }
    }

    /// The wordProcessor domain's entity schemas.
    public struct WordProcessorEntity: Sendable {
        public var document: Entity { Entity("wordProcessor", "document") }
        public var page: Entity { Entity("wordProcessor", "page") }
        public var template: Entity { Entity("wordProcessor", "template") }
    }

    /// The books domain's enum schemas.
    public struct BooksEnum: Sendable {
        public var contentType: Enum { Enum("books", "contentType") }
        public var font: Enum { Enum("books", "font") }
        public var fontSize: Enum { Enum("books", "fontSize") }
        public var navigationDirection: Enum { Enum("books", "navigationDirection") }
        public var pageNavigationSetting: Enum { Enum("books", "pageNavigationSetting") }
        public var relativeCharacterSpacingChange: Enum { Enum("books", "relativeCharacterSpacingChange") }
        public var relativeFontChange: Enum { Enum("books", "relativeFontChange") }
        public var relativeLineSpacingChange: Enum { Enum("books", "relativeLineSpacingChange") }
        public var relativeWordSpacingChange: Enum { Enum("books", "relativeWordSpacingChange") }
        public var theme: Enum { Enum("books", "theme") }
    }

    /// The browser domain's enum schemas.
    public struct BrowserEnum: Sendable {
        public var clearHistoryTimeFrame: Enum { Enum("browser", "clearHistoryTimeFrame") }
    }

    /// The camera domain's enum schemas.
    public struct CameraEnum: Sendable {
        public var captureDevice: Enum { Enum("camera", "captureDevice") }
        public var captureDuration: Enum { Enum("camera", "captureDuration") }
        public var captureMode: Enum { Enum("camera", "captureMode") }
    }

    /// The photos domain's enum schemas.
    public struct PhotosEnum: Sendable {
        public var albumType: Enum { Enum("photos", "albumType") }
        public var assetType: Enum { Enum("photos", "assetType") }
        public var filterType: Enum { Enum("photos", "filterType") }
        public var rotationDirection: Enum { Enum("photos", "rotationDirection") }
    }

    /// The reader domain's enum schemas.
    public struct ReaderEnum: Sendable {
        public var documentKind: Enum { Enum("reader", "documentKind") }
    }

    /// The whiteboard domain's enum schemas.
    public struct WhiteboardEnum: Sendable {
        public var color: Enum { Enum("whiteboard", "color") }
        public var itemType: Enum { Enum("whiteboard", "itemType") }
    }
}

/// An intent that takes on an assistant schema (`@AssistantIntent(schema:)` adds it).
public protocol AssistantSchemaIntent: AppIntent {
    /// Whether only the assistant offers the intent (Shortcuts and Spotlight leave it out).
    static var isAssistantOnly: Bool { get }
}

extension AssistantSchemaIntent {
    public static var isAssistantOnly: Bool { false }
    /// The schema names the intent, so it needs no title of its own.
    public static var title: LocalizedStringResource { LocalizedStringResource(stringLiteral: String(describing: Self.self)) }
}

/// An entity that takes on an assistant schema (`@AssistantEntity(schema:)` adds it).
public protocol AssistantSchemaEntity: AppEntity {
    static var isAssistantOnly: Bool { get }
}

extension AssistantSchemaEntity {
    public static var isAssistantOnly: Bool { false }
    /// The schema names the entity's type, so it needs no name of its own.
    public static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: LocalizedStringResource(stringLiteral: String(describing: Self.self)))
    }
}

/// An enum that takes on an assistant schema (`@AssistantEnum(schema:)` adds it).
public protocol AssistantSchemaEnum: AppEnum {
    static var isAssistantOnly: Bool { get }
}

extension AssistantSchemaEnum {
    public static var isAssistantOnly: Bool { false }
    /// The schema names the enum's type, so it needs no name of its own.
    public static var typeDisplayRepresentation: TypeDisplayRepresentation {
        TypeDisplayRepresentation(name: LocalizedStringResource(stringLiteral: String(describing: Self.self)))
    }
}

/// Makes an intent take on an assistant schema: `@AssistantIntent(schema: .photos.openAsset)`.
@attached(extension, conformances: AssistantSchemaIntent)
public macro AssistantIntent(schema: AssistantSchemas.Intent) = #externalMacro(module: "SwiftUIWebMacros", type: "ConformanceMacro")

/// Makes an entity take on an assistant schema: `@AssistantEntity(schema: .photos.asset)`.
@attached(extension, conformances: AssistantSchemaEntity)
public macro AssistantEntity(schema: AssistantSchemas.Entity) = #externalMacro(module: "SwiftUIWebMacros", type: "ConformanceMacro")

/// Makes an enum take on an assistant schema: `@AssistantEnum(schema: .photos.assetType)`.
@attached(extension, conformances: AssistantSchemaEnum)
public macro AssistantEnum(schema: AssistantSchemas.Enum) = #externalMacro(module: "SwiftUIWebMacros", type: "ConformanceMacro")
