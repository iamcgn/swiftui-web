// MailCore2's web version (decision 0029): the Objective-C mail library OldOS's Mail app reads
// and sends mail with, under its module name and with the Swift names its headers import as.
// What a page can do is real: index sets and ranges, message headers, addresses, building a
// message into RFC 5322 text and parsing one back, archiving messages. A page can't open the
// IMAP or SMTP connection a session uses (no sockets), so each network operation completes with
// MailCore's connection error, its underlying error ENETDOWN, as on a device with no network.
@_exported import WebFoundation

/// A range of message numbers or UIDs: `location` and the `length` numbers after it (a length
/// of 0 is the one number at `location`, as in MailCore).
public struct MCORange: Equatable, Sendable {
    public var location: UInt64
    public var length: UInt64
    public init() { location = 0; length = 0 }
    public init(location: UInt64, length: UInt64) {
        self.location = location
        self.length = length
    }
}

public func MCORangeMake(_ location: UInt64, _ length: UInt64) -> MCORange {
    MCORange(location: location, length: length)
}

/// The empty range, which an empty index set has.
public let MCORangeEmpty = MCORange(location: UInt64.max, length: 0)

/// The last number in `range`.
public func MCORangeRightBound(_ range: MCORange) -> UInt64 {
    range.length == UInt64.max ? UInt64.max : range.location &+ range.length
}

/// A set of message numbers or UIDs, kept as sorted, merged ranges.
open class MCOIndexSet: NSObject, NSCopying, NSSecureCoding, @unchecked Sendable {
    public static var supportsSecureCoding: Bool { true }
    private var ranges: [(UInt64, UInt64)] = []  // inclusive bounds, sorted, not touching

    public override init() { super.init() }
    // MailCore's `+indexSetWithRange:` and `+indexSetWithIndex:` carry no nullability, so Swift
    // sees them as implicitly unwrapped initializers, and OldOS checks them with `guard let`.
    public convenience init!(range: MCORange) {
        self.init()
        add(range)
    }
    public convenience init!(index: UInt64) {
        self.init()
        add(index)
    }

    /// How many numbers the set holds.
    open func count() -> UInt32 {
        UInt32(clamping: ranges.reduce(UInt64(0)) { $0 &+ ($1.1 &- $1.0 &+ 1) })
    }

    open func add(_ index: UInt64) { insert(index, index) }
    open func add(_ range: MCORange) {
        guard range != MCORangeEmpty else { return }
        insert(range.location, MCORangeRightBound(range))
    }
    open func add(_ indexSet: MCOIndexSet) {
        for (low, high) in indexSet.ranges { insert(low, high) }
    }

    open func remove(_ index: UInt64) { erase(index, index) }
    open func remove(_ range: MCORange) { erase(range.location, MCORangeRightBound(range)) }
    open func remove(_ indexSet: MCOIndexSet) {
        for (low, high) in indexSet.ranges { erase(low, high) }
    }
    open func removeAllIndexes() { ranges.removeAll() }

    open func contains(_ index: UInt64) -> Bool { ranges.contains { $0.0 <= index && index <= $0.1 } }
    open func contains(_ range: MCORange) -> Bool {
        let high = MCORangeRightBound(range)
        return ranges.contains { $0.0 <= range.location && high <= $0.1 }
    }
    open func contains(_ indexSet: MCOIndexSet) -> Bool {
        indexSet.ranges.allSatisfy { r in ranges.contains { $0.0 <= r.0 && r.1 <= $0.1 } }
    }

    /// Keeps only the numbers also in `indexSet`.
    open func intersects(_ indexSet: MCOIndexSet) {
        var kept: [(UInt64, UInt64)] = []
        for a in ranges {
            for b in indexSet.ranges where max(a.0, b.0) <= min(a.1, b.1) {
                kept.append((max(a.0, b.0), min(a.1, b.1)))
            }
        }
        ranges = []
        for (low, high) in kept { insert(low, high) }
    }

    open func rangesCount() -> UInt32 { UInt32(ranges.count) }
    open func allRanges() -> [MCORange] { ranges.map { MCORange(location: $0.0, length: $0.1 - $0.0) } }

    /// Calls `block` with each number, lowest first.
    open func enumerateIndexes(_ block: (UInt64) -> Void) {
        for (low, high) in ranges {
            var i = low
            while true {
                block(i)
                if i == high { break }
                i += 1
            }
        }
    }

    /// The numbers as an `IndexSet` (those that fit an `Int`).
    open func nsIndexSet() -> IndexSet {
        var result = IndexSet()
        for (low, high) in ranges where low <= UInt64(Int.max) {
            result.insert(integersIn: Int(low)..<Int(min(high, UInt64(Int.max - 1))) + 1)
        }
        return result
    }

    /// The set in IMAP's sequence-set syntax: `1:5,9`, with `*` for the open end.
    open override var description: String {
        ranges.map { low, high in
            let top = high == UInt64.max ? "*" : String(high)
            return low == high ? String(low) : "\(low):\(top)"
        }.joined(separator: ",")
    }

    open override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? MCOIndexSet else { return false }
        return other.ranges.elementsEqual(ranges) { $0 == $1 }
    }
    open override var hash: Int { description.hashValue }

    public func copy(with zone: NSZone? = nil) -> Any {
        let copy = MCOIndexSet()
        copy.ranges = ranges
        return copy
    }

    public func encode(with coder: NSCoder) {
        coder.encode(ranges.flatMap { [$0.0, $0.1] }, forKey: "ranges")
    }
    public required init?(coder: NSCoder) {
        super.init()
        let bounds = (coder.decodeObject(forKey: "ranges") as? [UInt64]) ?? []
        var i = 0
        while i + 1 < bounds.count {
            insert(bounds[i], bounds[i + 1])
            i += 2
        }
    }

    private func insert(_ low: UInt64, _ high: UInt64) {
        var low = low, high = high
        var kept: [(UInt64, UInt64)] = []
        for r in ranges {
            // Ranges that overlap or touch merge; one with a gap of a number or more stays apart.
            let apart = (r.1 < low && low - r.1 > 1) || (high < r.0 && r.0 - high > 1)
            if apart {
                kept.append(r)
            } else {
                low = min(low, r.0)
                high = max(high, r.1)
            }
        }
        kept.append((low, high))
        ranges = kept.sorted { $0.0 < $1.0 }
    }

    private func erase(_ low: UInt64, _ high: UInt64) {
        var kept: [(UInt64, UInt64)] = []
        for r in ranges {
            if r.1 < low || high < r.0 {
                kept.append(r)
                continue
            }
            if r.0 < low { kept.append((r.0, low - 1)) }
            if high < r.1 { kept.append((high + 1, r.1)) }
        }
        ranges = kept
    }
}

// MARK: - Options

/// How a session's connection is secured.
public struct MCOConnectionType: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let clear = MCOConnectionType(rawValue: 1 << 0)
    public static let startTLS = MCOConnectionType(rawValue: 1 << 1)
    public static let TLS = MCOConnectionType(rawValue: 1 << 2)
}

/// How a session signs in.
public struct MCOAuthType: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let saslNone = MCOAuthType([])
    public static let saslCRAMMD5 = MCOAuthType(rawValue: 1 << 0)
    public static let saslPlain = MCOAuthType(rawValue: 1 << 1)
    public static let saslGSSAPI = MCOAuthType(rawValue: 1 << 2)
    public static let saslDIGESTMD5 = MCOAuthType(rawValue: 1 << 3)
    public static let saslLogin = MCOAuthType(rawValue: 1 << 4)
    public static let saslSRP = MCOAuthType(rawValue: 1 << 5)
    public static let saslNTLM = MCOAuthType(rawValue: 1 << 6)
    public static let saslKerberosV4 = MCOAuthType(rawValue: 1 << 7)
    public static let xoAuth2 = MCOAuthType(rawValue: 1 << 8)
    public static let xoAuth2Outlook = MCOAuthType(rawValue: 1 << 9)
}

/// What a connection logger is told about.
public enum MCOConnectionLogType: Int, Sendable {
    case received, sent, sentPrivate, errorParse, errorReceived, errorSent
}

/// A session's connection log: the connection, what happened and the bytes.
public typealias MCOConnectionLogger = (UnsafeMutableRawPointer?, MCOConnectionLogType, Data?) -> Void

/// What a fetch of messages asks the server for.
public struct MCOIMAPMessagesRequestKind: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let uid = MCOIMAPMessagesRequestKind([])
    public static let flags = MCOIMAPMessagesRequestKind(rawValue: 1 << 0)
    public static let headers = MCOIMAPMessagesRequestKind(rawValue: 1 << 1)
    public static let structure = MCOIMAPMessagesRequestKind(rawValue: 1 << 2)
    public static let internalDate = MCOIMAPMessagesRequestKind(rawValue: 1 << 3)
    public static let fullHeaders = MCOIMAPMessagesRequestKind(rawValue: 1 << 4)
    public static let headerSubject = MCOIMAPMessagesRequestKind(rawValue: 1 << 5)
    public static let gmailLabels = MCOIMAPMessagesRequestKind(rawValue: 1 << 6)
    public static let gmailMessageID = MCOIMAPMessagesRequestKind(rawValue: 1 << 7)
    public static let gmailThreadID = MCOIMAPMessagesRequestKind(rawValue: 1 << 8)
    public static let extraHeaders = MCOIMAPMessagesRequestKind(rawValue: 1 << 9)
    public static let size = MCOIMAPMessagesRequestKind(rawValue: 1 << 10)
}

/// A message's flags.
public struct MCOMessageFlag: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let seen = MCOMessageFlag(rawValue: 1 << 0)
    public static let answered = MCOMessageFlag(rawValue: 1 << 1)
    public static let flagged = MCOMessageFlag(rawValue: 1 << 2)
    public static let deleted = MCOMessageFlag(rawValue: 1 << 3)
    public static let draft = MCOMessageFlag(rawValue: 1 << 4)
    public static let MDNSent = MCOMessageFlag(rawValue: 1 << 5)
    public static let forwarded = MCOMessageFlag(rawValue: 1 << 6)
    public static let submitPending = MCOMessageFlag(rawValue: 1 << 7)
    public static let submitted = MCOMessageFlag(rawValue: 1 << 8)
}

/// How a store of flags changes them.
public enum MCOIMAPStoreFlagsRequestKind: Int, Sendable {
    case add, remove, set
}

/// How a part's bytes are encoded.
public enum MCOEncoding: Int, Sendable {
    case encoding7Bit = 0, encoding8Bit, binary, base64, quotedPrintable, other
    case uuEncode = -1
}

// MARK: - Errors

public let MCOErrorDomain = "MCOErrorDomain"

/// MailCore's error codes.
public enum MCOErrorCode: Int, Sendable {
    case none = 0, connection, tlsNotAvailable, parse, certificate, authentication, gmailIMAPNotEnabled,
         gmailExceededBandwidthLimit, gmailTooManySimultaneousConnections, mobileMeMoved, yahooUnavailable,
         nonExistantFolder, rename, delete, create, subscribe, append, copy, expunge, fetch, idle, identity,
         namespace, store, capability, startTLSNotAvailable, sendMessageIllegalAttachment, storageLimit,
         sendMessageNotAllowed, needsConnectToWebmail, sendMessage, authenticationRequired, fetchMessageList,
         deleteMessage, invalidAccount, file, compression, noSender, noRecipient, noop, gmailApplicationSpecificPasswordRequired,
         serverDate, noValidServerFound, customCommand, yahooSendMessageSpamSuspected, yahooSendMessageDailyLimitExceeded,
         outlookLoginViaWebBrowser, tiscaliSimplePassword
}

/// The error a network operation ends with: a page can't open the connection.
func _MCONetworkDown() -> NSError {
    #if os(WASI)
    let networkIsDown = 38
    #elseif os(Linux)
    let networkIsDown = 100
    #else
    let networkIsDown = 50
    #endif
    let down = NSError(domain: NSPOSIXErrorDomain, code: networkIsDown, userInfo: [NSLocalizedDescriptionKey: "Network is down"])
    return NSError(domain: MCOErrorDomain, code: MCOErrorCode.connection.rawValue,
                   userInfo: [NSLocalizedDescriptionKey: "A stable connection to the server could not be established.",
                              NSUnderlyingErrorKey: down])
}
