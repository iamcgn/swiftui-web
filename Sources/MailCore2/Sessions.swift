// MailCore2's IMAP and SMTP sessions and their operations. A page has no sockets, so an
// operation that would talk to the server completes, on its callback queue (main by default),
// with MailCore's connection error, its underlying error ENETDOWN: what the app sees on a device
// with no network. Rendering a message the app already has, and cancelling, work as in MailCore.
// Starting an operation that talks to the server is a stub only in a page, warning once per
// operation class; the desktop app could open real sockets later.
import WebFoundation

/// An operation a session runs: started with a completion, cancellable.
open class MCOOperation: NSObject, @unchecked Sendable {
    /// The queue the completion runs on.
    open var callbackDispatchQueue: DispatchQueue! = .main
    open var shouldRunWhenCancelled = false
    open private(set) var isCancelled = false

    public override init() { super.init() }

    open func cancel() { isCancelled = true }

    /// Runs `body` on the callback queue, unless the operation was cancelled first.
    func complete(_ body: @escaping () -> Void) {
        nonisolated(unsafe) let work = body
        (callbackDispatchQueue ?? .main).async { [self] in
            if !isCancelled || shouldRunWhenCancelled { work() }
        }
    }
}

/// An IMAP operation whose completion takes only an error.
open class MCOIMAPBaseOperation: MCOOperation, @unchecked Sendable {}

open class MCOIMAPOperation: MCOIMAPBaseOperation, @unchecked Sendable {
    open func start(_ completionBlock: ((Error?) -> Void)?) {
        // Stub only (SwiftUI Web): a page can't open a socket to an IMAP server.
        _WebStub.pageOnly("MCOIMAPOperation.start(_:)", "the completion gets MailCore's connection error (ENETDOWN)")
        complete { completionBlock?(_MCONetworkDown()) }
    }
}

open class MCOIMAPCheckAccountOperation: MCOIMAPOperation, @unchecked Sendable {}

/// Waits for changes to a folder; `interruptIdle()` ends the wait.
open class MCOIMAPIdleOperation: MCOIMAPBaseOperation, @unchecked Sendable {
    open func start(_ completionBlock: ((Error?) -> Void)?) {
        // Stub only (SwiftUI Web): a page can't open a socket to an IMAP server.
        _WebStub.pageOnly("MCOIMAPIdleOperation.start(_:)", "the completion gets MailCore's connection error (ENETDOWN)")
        complete { completionBlock?(_MCONetworkDown()) }
    }
    open func interruptIdle() { cancel() }
}

/// A folder's state: its next UID, UID validity, message count and highest mod-sequence.
open class MCOIMAPFolderInfo: NSObject, @unchecked Sendable {
    open var uidNext: UInt32 = 0
    open var uidValidity: UInt32 = 0
    open var modSequenceValue: UInt64 = 0
    open var messageCount: Int32 = 0
    open var firstUnseenUid: UInt32 = 0
    open var allowsNewPermanentFlags = false
}

open class MCOIMAPFolderInfoOperation: MCOIMAPBaseOperation, @unchecked Sendable {
    open func start(_ completionBlock: ((Error?, MCOIMAPFolderInfo?) -> Void)?) {
        // Stub only (SwiftUI Web): a page can't open a socket to an IMAP server.
        _WebStub.pageOnly("MCOIMAPFolderInfoOperation.start(_:)", "the completion gets MailCore's connection error (ENETDOWN)")
        complete { completionBlock?(_MCONetworkDown(), nil) }
    }
}

/// A folder's counts, as the STATUS command gives them.
open class MCOIMAPFolderStatus: NSObject, @unchecked Sendable {
    open var uidNext: UInt32 = 0
    open var uidValidity: UInt32 = 0
    open var recentCount: UInt32 = 0
    open var highestModSeqValue: UInt64 = 0
    open var messageCount: UInt32 = 0
    open var unseenCount: UInt32 = 0
}

open class MCOIMAPFolderStatusOperation: MCOIMAPBaseOperation, @unchecked Sendable {
    open func start(_ completionBlock: ((Error?, MCOIMAPFolderStatus?) -> Void)?) {
        // Stub only (SwiftUI Web): a page can't open a socket to an IMAP server.
        _WebStub.pageOnly("MCOIMAPFolderStatusOperation.start(_:)", "the completion gets MailCore's connection error (ENETDOWN)")
        complete { completionBlock?(_MCONetworkDown(), nil) }
    }
}

/// A folder on the server: its path, the delimiter between path components and its flags.
open class MCOIMAPFolder: NSObject, @unchecked Sendable {
    open var path: String!
    open var delimiter: CChar = 47  // "/"
    open var flags: Int = 0
}

open class MCOIMAPFetchFoldersOperation: MCOIMAPBaseOperation, @unchecked Sendable {
    open func start(_ completionBlock: ((Error?, [MCOIMAPFolder]?) -> Void)?) {
        // Stub only (SwiftUI Web): a page can't open a socket to an IMAP server.
        _WebStub.pageOnly("MCOIMAPFetchFoldersOperation.start(_:)", "the completion gets MailCore's connection error (ENETDOWN)")
        complete { completionBlock?(_MCONetworkDown(), nil) }
    }
}

open class MCOIMAPFetchMessagesOperation: MCOIMAPBaseOperation, @unchecked Sendable {
    open var extraHeaders: [String]!
    /// Progress through the fetch: the messages so far (MailCore's item progress block).
    open var progress: ((UInt32) -> Void)?
    open func start(_ completionBlock: ((Error?, [MCOIMAPMessage]?, MCOIndexSet?) -> Void)?) {
        // Stub only (SwiftUI Web): a page can't open a socket to an IMAP server.
        _WebStub.pageOnly("MCOIMAPFetchMessagesOperation.start(_:)", "the completion gets MailCore's connection error (ENETDOWN)")
        complete { completionBlock?(_MCONetworkDown(), nil, nil) }
    }
}

open class MCOIMAPFetchContentOperation: MCOIMAPBaseOperation, @unchecked Sendable {
    /// Progress through the transfer: bytes so far and in all.
    open var progress: ((UInt32, UInt32) -> Void)?
    open func start(_ completionBlock: ((Error?, Data?) -> Void)?) {
        // Stub only (SwiftUI Web): a page can't open a socket to an IMAP server.
        _WebStub.pageOnly("MCOIMAPFetchContentOperation.start(_:)", "the completion gets MailCore's connection error (ENETDOWN)")
        complete { completionBlock?(_MCONetworkDown(), nil) }
    }
}

open class MCOIMAPFetchParsedContentOperation: MCOIMAPBaseOperation, @unchecked Sendable {
    /// Progress through the transfer: bytes so far and in all.
    open var progress: ((UInt32, UInt32) -> Void)?
    open func start(_ completionBlock: ((Error?, MCOMessageParser?) -> Void)?) {
        // Stub only (SwiftUI Web): a page can't open a socket to an IMAP server.
        _WebStub.pageOnly("MCOIMAPFetchParsedContentOperation.start(_:)", "the completion gets MailCore's connection error (ENETDOWN)")
        complete { completionBlock?(_MCONetworkDown(), nil) }
    }
}

open class MCOIMAPCopyMessagesOperation: MCOIMAPBaseOperation, @unchecked Sendable {
    open func start(_ completionBlock: ((Error?, [AnyHashable: Any]?) -> Void)?) {
        // Stub only (SwiftUI Web): a page can't open a socket to an IMAP server.
        _WebStub.pageOnly("MCOIMAPCopyMessagesOperation.start(_:)", "the completion gets MailCore's connection error (ENETDOWN)")
        complete { completionBlock?(_MCONetworkDown(), nil) }
    }
}

open class MCOIMAPMoveMessagesOperation: MCOIMAPBaseOperation, @unchecked Sendable {
    open func start(_ completionBlock: ((Error?, [AnyHashable: Any]?) -> Void)?) {
        // Stub only (SwiftUI Web): a page can't open a socket to an IMAP server.
        _WebStub.pageOnly("MCOIMAPMoveMessagesOperation.start(_:)", "the completion gets MailCore's connection error (ENETDOWN)")
        complete { completionBlock?(_MCONetworkDown(), nil) }
    }
}

open class MCOIMAPAppendMessageOperation: MCOIMAPBaseOperation, @unchecked Sendable {
    /// Progress through the transfer: bytes so far and in all.
    open var progress: ((UInt32, UInt32) -> Void)?
    open var date: Date!
    open func start(_ completionBlock: ((Error?, UInt32) -> Void)?) {
        // Stub only (SwiftUI Web): a page can't open a socket to an IMAP server.
        _WebStub.pageOnly("MCOIMAPAppendMessageOperation.start(_:)", "the completion gets MailCore's connection error (ENETDOWN)")
        complete { completionBlock?(_MCONetworkDown(), 0) }
    }
}

open class MCOIMAPSearchOperation: MCOIMAPBaseOperation, @unchecked Sendable {
    open func start(_ completionBlock: ((Error?, MCOIndexSet?) -> Void)?) {
        // Stub only (SwiftUI Web): a page can't open a socket to an IMAP server.
        _WebStub.pageOnly("MCOIMAPSearchOperation.start(_:)", "the completion gets MailCore's connection error (ENETDOWN)")
        complete { completionBlock?(_MCONetworkDown(), nil) }
    }
}

/// What a search matches.
open class MCOIMAPSearchExpression: NSObject, @unchecked Sendable {
    let text: String
    init(_ text: String) { self.text = text }
    open class func searchAll() -> MCOIMAPSearchExpression { MCOIMAPSearchExpression("ALL") }
    open class func search(from value: String) -> MCOIMAPSearchExpression { MCOIMAPSearchExpression("FROM \"\(value)\"") }
    open class func search(to value: String) -> MCOIMAPSearchExpression { MCOIMAPSearchExpression("TO \"\(value)\"") }
    open class func search(subject value: String) -> MCOIMAPSearchExpression { MCOIMAPSearchExpression("SUBJECT \"\(value)\"") }
    open class func search(content value: String) -> MCOIMAPSearchExpression { MCOIMAPSearchExpression("TEXT \"\(value)\"") }
    open class func searchUnread() -> MCOIMAPSearchExpression { MCOIMAPSearchExpression("UNSEEN") }
    open class func searchOr(_ a: MCOIMAPSearchExpression, other b: MCOIMAPSearchExpression) -> MCOIMAPSearchExpression {
        MCOIMAPSearchExpression("OR (\(a.text)) (\(b.text))")
    }
    open class func searchAnd(_ a: MCOIMAPSearchExpression, other b: MCOIMAPSearchExpression) -> MCOIMAPSearchExpression {
        MCOIMAPSearchExpression("(\(a.text)) (\(b.text))")
    }
    open override var description: String { text }
}

/// What a simple search matches against.
public struct MCOIMAPSearchKind: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let all = MCOIMAPSearchKind([])
    public static let from = MCOIMAPSearchKind(rawValue: 1 << 0)
    public static let to = MCOIMAPSearchKind(rawValue: 1 << 1)
    public static let cc = MCOIMAPSearchKind(rawValue: 1 << 2)
    public static let subject = MCOIMAPSearchKind(rawValue: 1 << 3)
    public static let content = MCOIMAPSearchKind(rawValue: 1 << 4)
}

/// Renders a message as HTML or text. It needs the message's parts from the server, so it
/// ends with the connection error; a parsed message renders with `MCOMessageParser`.
open class MCOIMAPMessageRenderingOperation: MCOIMAPBaseOperation, @unchecked Sendable {
    open func start(_ completionBlock: ((String?, Error?) -> Void)?) {
        // Stub only (SwiftUI Web): a page can't open a socket to an IMAP server.
        _WebStub.pageOnly("MCOIMAPMessageRenderingOperation.start(_:)", "the completion gets MailCore's connection error (ENETDOWN)")
        complete { completionBlock?(nil, _MCONetworkDown()) }
    }
}

/// A session with an IMAP server.
open class MCOIMAPSession: NSObject, @unchecked Sendable {
    open var hostname: String!
    open var port: UInt32 = 0
    open var username: String!
    open var password: String!
    open var oAuth2Token: String!
    open var authType: MCOAuthType = .saslNone
    open var connectionType: MCOConnectionType = .clear
    open var timeout: TimeInterval = 30
    open var isCheckCertificateEnabled = true
    open var isVoIPEnabled = true
    open var allowsFolderConcurrentAccessEnabled = false
    open var maximumConnections: UInt32 = 0
    open var connectionLogger: MCOConnectionLogger?
    open var dispatchQueue: DispatchQueue!
    open var defaultNamespace: Any?

    public override init() { super.init() }

    private func make<Operation: MCOOperation>(_ operation: Operation) -> Operation {
        if let dispatchQueue { operation.callbackDispatchQueue = dispatchQueue }
        return operation
    }

    open func checkAccountOperation() -> MCOIMAPOperation! { make(MCOIMAPCheckAccountOperation()) }
    open func connectOperation() -> MCOIMAPOperation! { make(MCOIMAPOperation()) }
    open func noopOperation() -> MCOIMAPOperation! { make(MCOIMAPOperation()) }
    open func disconnectOperation() -> MCOIMAPOperation! { make(MCOIMAPOperation()) }

    open func folderInfoOperation(_ folder: String!) -> MCOIMAPFolderInfoOperation! { make(MCOIMAPFolderInfoOperation()) }
    open func folderStatusOperation(_ folder: String!) -> MCOIMAPFolderStatusOperation! { make(MCOIMAPFolderStatusOperation()) }
    open func fetchAllFoldersOperation() -> MCOIMAPFetchFoldersOperation! { make(MCOIMAPFetchFoldersOperation()) }
    open func fetchSubscribedFoldersOperation() -> MCOIMAPFetchFoldersOperation! { make(MCOIMAPFetchFoldersOperation()) }
    open func createFolderOperation(_ folder: String!) -> MCOIMAPOperation! { make(MCOIMAPOperation()) }
    open func deleteFolderOperation(_ folder: String!) -> MCOIMAPOperation! { make(MCOIMAPOperation()) }
    open func renameFolderOperation(_ folder: String!, otherName: String!) -> MCOIMAPOperation! { make(MCOIMAPOperation()) }
    open func subscribeFolderOperation(_ folder: String!) -> MCOIMAPOperation! { make(MCOIMAPOperation()) }
    open func unsubscribeFolderOperation(_ folder: String!) -> MCOIMAPOperation! { make(MCOIMAPOperation()) }
    open func expungeOperation(_ folder: String!) -> MCOIMAPOperation! { make(MCOIMAPOperation()) }

    open func fetchMessagesOperation(withFolder folder: String!, requestKind: MCOIMAPMessagesRequestKind,
                                     uids: MCOIndexSet!) -> MCOIMAPFetchMessagesOperation! {
        make(MCOIMAPFetchMessagesOperation())
    }
    open func fetchMessagesByNumberOperation(withFolder folder: String!, requestKind: MCOIMAPMessagesRequestKind,
                                             numbers: MCOIndexSet) -> MCOIMAPFetchMessagesOperation! {
        make(MCOIMAPFetchMessagesOperation())
    }
    open func syncMessages(withFolder folder: String!, requestKind: MCOIMAPMessagesRequestKind, uids: MCOIndexSet!,
                           modSeq: UInt64) -> MCOIMAPFetchMessagesOperation! {
        make(MCOIMAPFetchMessagesOperation())
    }
    open func fetchMessageOperation(withFolder folder: String!, uid: UInt32) -> MCOIMAPFetchContentOperation! {
        make(MCOIMAPFetchContentOperation())
    }
    open func fetchMessageOperation(withFolder folder: String!, uid: UInt32, urgent: Bool) -> MCOIMAPFetchContentOperation! {
        make(MCOIMAPFetchContentOperation())
    }
    open func fetchMessageByNumberOperation(withFolder folder: String!, number: UInt32) -> MCOIMAPFetchContentOperation! {
        make(MCOIMAPFetchContentOperation())
    }
    open func fetchParsedMessageOperation(withFolder folder: String!, uid: UInt32) -> MCOIMAPFetchParsedContentOperation! {
        make(MCOIMAPFetchParsedContentOperation())
    }
    open func fetchParsedMessageOperation(withFolder folder: String!, uid: UInt32, urgent: Bool) -> MCOIMAPFetchParsedContentOperation! {
        make(MCOIMAPFetchParsedContentOperation())
    }
    open func fetchMessageAttachmentOperation(withFolder folder: String!, uid: UInt32, partID: String!,
                                              encoding: MCOEncoding) -> MCOIMAPFetchContentOperation! {
        make(MCOIMAPFetchContentOperation())
    }
    open func fetchMessageAttachmentOperation(withFolder folder: String!, uid: UInt32, partID: String!,
                                              encoding: MCOEncoding, urgent: Bool) -> MCOIMAPFetchContentOperation! {
        make(MCOIMAPFetchContentOperation())
    }

    open func storeFlagsOperation(withFolder folder: String!, uids: MCOIndexSet!, kind: MCOIMAPStoreFlagsRequestKind,
                                  flags: MCOMessageFlag) -> MCOIMAPOperation! {
        make(MCOIMAPOperation())
    }
    open func storeFlagsOperation(withFolder folder: String!, uids: MCOIndexSet!, kind: MCOIMAPStoreFlagsRequestKind,
                                  flags: MCOMessageFlag, customFlags: [String]?) -> MCOIMAPOperation! {
        make(MCOIMAPOperation())
    }
    open func storeLabelsOperation(withFolder folder: String!, uids: MCOIndexSet!, kind: MCOIMAPStoreFlagsRequestKind,
                                   labels: [String]) -> MCOIMAPOperation! {
        make(MCOIMAPOperation())
    }
    open func copyMessagesOperation(withFolder folder: String!, uids: MCOIndexSet!, destFolder: String!) -> MCOIMAPCopyMessagesOperation! {
        make(MCOIMAPCopyMessagesOperation())
    }
    open func moveMessagesOperation(withFolder folder: String!, uids: MCOIndexSet!, destFolder: String!) -> MCOIMAPMoveMessagesOperation! {
        make(MCOIMAPMoveMessagesOperation())
    }
    open func appendMessageOperation(withFolder folder: String!, messageData: Data, flags: MCOMessageFlag) -> MCOIMAPAppendMessageOperation! {
        make(MCOIMAPAppendMessageOperation())
    }
    open func appendMessageOperation(withFolder folder: String!, messageData: Data, flags: MCOMessageFlag,
                                     customFlags: [String]?) -> MCOIMAPAppendMessageOperation! {
        make(MCOIMAPAppendMessageOperation())
    }

    open func searchOperation(withFolder folder: String!, kind: MCOIMAPSearchKind, search searchString: String!) -> MCOIMAPSearchOperation! {
        make(MCOIMAPSearchOperation())
    }
    open func searchExpressionOperation(withFolder folder: String!, expression: MCOIMAPSearchExpression!) -> MCOIMAPSearchOperation! {
        make(MCOIMAPSearchOperation())
    }

    open func idleOperation(withFolder folder: String!, lastKnownUID: UInt32) -> MCOIMAPIdleOperation! {
        make(MCOIMAPIdleOperation())
    }

    open func htmlRenderingOperation(with message: MCOIMAPMessage!, folder: String!) -> MCOIMAPMessageRenderingOperation! {
        make(MCOIMAPMessageRenderingOperation())
    }
    open func htmlBodyRenderingOperation(with message: MCOIMAPMessage!, folder: String!) -> MCOIMAPMessageRenderingOperation! {
        make(MCOIMAPMessageRenderingOperation())
    }
    open func plainTextRenderingOperation(with message: MCOIMAPMessage!, folder: String!) -> MCOIMAPMessageRenderingOperation! {
        make(MCOIMAPMessageRenderingOperation())
    }
    open func plainTextBodyRenderingOperation(with message: MCOIMAPMessage!, folder: String!) -> MCOIMAPMessageRenderingOperation! {
        make(MCOIMAPMessageRenderingOperation())
    }
    open func plainTextBodyRenderingOperation(with message: MCOIMAPMessage!, folder: String!,
                                              stripWhitespace: Bool) -> MCOIMAPMessageRenderingOperation! {
        make(MCOIMAPMessageRenderingOperation())
    }

    /// Cancels every operation the session runs and drops its connections.
    open func cancelAllOperations() {}
}

// MARK: - SMTP

open class MCOSMTPOperation: MCOOperation, @unchecked Sendable {
    open func start(_ completionBlock: ((Error?) -> Void)?) {
        // Stub only (SwiftUI Web): a page can't open a socket to an SMTP server.
        _WebStub.pageOnly("MCOSMTPOperation.start(_:)", "the completion gets MailCore's connection error (ENETDOWN) and nothing is sent")
        complete { completionBlock?(_MCONetworkDown()) }
    }
}

open class MCOSMTPSendOperation: MCOSMTPOperation, @unchecked Sendable {
    /// Progress through the send: bytes so far and in all.
    open var progress: ((UInt32, UInt32) -> Void)?
}

/// A session with an SMTP server.
open class MCOSMTPSession: NSObject, @unchecked Sendable {
    open var hostname: String!
    open var port: UInt32 = 0
    open var username: String!
    open var password: String!
    open var oAuth2Token: String!
    open var authType: MCOAuthType = .saslNone
    open var connectionType: MCOConnectionType = .clear
    open var timeout: TimeInterval = 30
    open var isCheckCertificateEnabled = true
    open var isUseHeloIPEnabled = false
    open var connectionLogger: MCOConnectionLogger?
    open var dispatchQueue: DispatchQueue!

    public override init() { super.init() }

    private func make<Operation: MCOOperation>(_ operation: Operation) -> Operation {
        if let dispatchQueue { operation.callbackDispatchQueue = dispatchQueue }
        return operation
    }

    open func sendOperation(with messageData: Data) -> MCOSMTPSendOperation! { make(MCOSMTPSendOperation()) }
    open func sendOperation(with messageData: Data, from: MCOAddress?, recipients: [MCOAddress]) -> MCOSMTPSendOperation! {
        make(MCOSMTPSendOperation())
    }
    open func sendOperation(withContentsOfFile path: String, from: MCOAddress?, recipients: [MCOAddress]) -> MCOSMTPSendOperation! {
        make(MCOSMTPSendOperation())
    }
    open func checkAccountOperationWith(from: MCOAddress?) -> MCOSMTPOperation! { make(MCOSMTPOperation()) }
    open func checkAccountOperation(from: MCOAddress?, to: MCOAddress?) -> MCOSMTPOperation! { make(MCOSMTPOperation()) }
    open func loginOperation() -> MCOSMTPOperation! { make(MCOSMTPOperation()) }
    open func noopOperation() -> MCOSMTPOperation! { make(MCOSMTPOperation()) }
    open func cancelAllOperations() {}
}
