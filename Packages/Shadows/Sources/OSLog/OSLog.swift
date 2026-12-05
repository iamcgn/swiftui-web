// Apple's `OSLog` module for wasm (Docs/coverage.md: 6 apps): on iOS it re-exports `os`, where
// `Logger` lives, and adds reading the log store back. Apple's also re-exports Foundation, so a
// file that imports only OSLog (and Combine) names `ProcessInfo` and formats a `String` as a
// `CVarArg` (the Composable Architecture's Logger and SignpostReducer).
// A page is one process, so its store, whichever scope an app asks for, holds the messages the
// page itself has written through `Logger` and `os_log`, newest last (the newest few thousand,
// as `os` keeps them). An app's debug screen reads them back as Harbour's does: from a position,
// matching a predicate on the entries' subsystem, category or message (with the `CoreData`
// trait, which brings `NSPredicate`), as `OSLogEntryLog`s with their level and date.
// An entry's payload splits its format string into components, each a literal run and the
// placeholder after it, with the argument read back from the composed message. A page writes no
// activities, signposts or boundaries to its store, but the entry classes are there for code that
// switches over them.
#if os(WASI)
@_exported import os
@_exported import Foundation

// MARK: Entries

/// An entry in the log store.
open class OSLogEntry: @unchecked Sendable {
    /// Where an entry is kept, by how long the system keeps it.
    public enum StoreCategory: Int, Sendable {
        case undefined = 0, metadata, shortTerm, longTermAuto, longTerm1, longTerm3, longTerm7, longTerm14, longTerm30
    }

    /// The message with its arguments in place.
    public let composedMessage: String
    /// When the entry was written.
    public let date: Date
    public var storeCategory: StoreCategory { .shortTerm }

    init(composedMessage: String, date: Date) {
        self.composedMessage = composedMessage
        self.date = date
    }
}

/// A message written to a log: the subsystem and category it was filed under, and its level.
public final class OSLogEntryLog: OSLogEntry, OSLogEntryFromProcess, OSLogEntryWithPayload, @unchecked Sendable {
    /// A message's level, as the store reports it.
    public enum Level: Int, Sendable {
        case undefined = 0, debug, info, notice, error, fault
    }

    public let level: Level
    public let subsystem: String
    public let category: String
    /// The format string the message was written with (an `os_log` call's), or the message.
    public let formatString: String
    /// The page's one process.
    public var process: String { ProcessInfo.processInfo.processName }
    public var processIdentifier: Int32 { ProcessInfo.processInfo.processIdentifier }
    public var sender: String { process }
    public var threadIdentifier: UInt64 { 1 }
    /// A page runs no activities.
    public var activityIdentifier: os_activity_id_t { 0 }
    /// The format string's literal runs and placeholders, with the arguments the message shows.
    public var components: [OSLogMessageComponent] { OSLogMessageComponent.components(formatString, composedMessage) }

    init(_ record: _OSLogRecord) {
        switch record.type {
        case .debug: level = .debug
        case .info: level = .info
        case .error: level = .error
        case .fault: level = .fault
        default: level = .notice
        }
        subsystem = record.subsystem
        category = record.category
        formatString = record.format
        super.init(composedMessage: record.message, date: Date(timeIntervalSince1970: record.time))
    }
}

/// An activity's identifier, as `os_activity` numbers them.
public typealias os_activity_id_t = UInt64
/// A signpost's identifier, as `os_signpost` numbers them.
public typealias os_signpost_id_t = UInt64

/// An entry written by a process: which one, on which thread, in which activity.
public protocol OSLogEntryFromProcess {
    var activityIdentifier: os_activity_id_t { get }
    var process: String { get }
    var processIdentifier: Int32 { get }
    var sender: String { get }
    var threadIdentifier: UInt64 { get }
}

/// An entry with a message: where it was filed, its format string and its parts.
public protocol OSLogEntryWithPayload {
    var category: String { get }
    var components: [OSLogMessageComponent] { get }
    var formatString: String { get }
    var subsystem: String { get }
}

/// An activity's start. A page's store holds none.
public final class OSLogEntryActivity: OSLogEntry, OSLogEntryFromProcess, @unchecked Sendable {
    public let parentActivityIdentifier: os_activity_id_t
    public var activityIdentifier: os_activity_id_t { 0 }
    public var process: String { ProcessInfo.processInfo.processName }
    public var processIdentifier: Int32 { ProcessInfo.processInfo.processIdentifier }
    public var sender: String { process }
    public var threadIdentifier: UInt64 { 1 }

    init(parentActivityIdentifier: os_activity_id_t, composedMessage: String, date: Date) {
        self.parentActivityIdentifier = parentActivityIdentifier
        super.init(composedMessage: composedMessage, date: date)
    }
}

/// A point where the store's record starts again, as after a reboot. A page's store holds none.
public final class OSLogEntryBoundary: OSLogEntry, @unchecked Sendable {}

/// A signpost: an event, or an interval's beginning or end. A page's store holds none, since
/// `os_signpost` writes nothing there.
public final class OSLogEntrySignpost: OSLogEntry, OSLogEntryFromProcess, OSLogEntryWithPayload, @unchecked Sendable {
    public enum SignpostType: Int, Sendable {
        case undefined = 0, intervalBegin, intervalEnd, event
    }

    public let signpostIdentifier: os_signpost_id_t
    public let signpostName: String
    public let signpostType: SignpostType
    public let subsystem: String
    public let category: String
    public let formatString: String
    public var components: [OSLogMessageComponent] { OSLogMessageComponent.components(formatString, composedMessage) }
    public var activityIdentifier: os_activity_id_t { 0 }
    public var process: String { ProcessInfo.processInfo.processName }
    public var processIdentifier: Int32 { ProcessInfo.processInfo.processIdentifier }
    public var sender: String { process }
    public var threadIdentifier: UInt64 { 1 }

    init(identifier: os_signpost_id_t, name: String, type: SignpostType, subsystem: String, category: String,
         formatString: String, composedMessage: String, date: Date) {
        signpostIdentifier = identifier
        signpostName = name
        signpostType = type
        self.subsystem = subsystem
        self.category = category
        self.formatString = formatString
        super.init(composedMessage: composedMessage, date: date)
    }
}

// MARK: Message components

/// A run of a format string's literal text and the placeholder after it, with that argument.
public final class OSLogMessageComponent: @unchecked Sendable {
    /// What kind of value a placeholder takes.
    public enum ArgumentCategory: Int, Sendable {
        case undefined = 0, data, double, int64, string, uInt64
    }

    /// A placeholder's value.
    public enum Argument: Sendable {
        case data(Data)
        case double(Double)
        case signed(Int64)
        case string(String)
        case undefined
        case unsigned(UInt64)
    }

    /// The literal text before the placeholder.
    public let formatSubstring: String
    /// The placeholder, as the format string writes it (`%{public}d`), or empty after the last.
    public let placeholder: String
    public let argument: Argument

    init(formatSubstring: String, placeholder: String, argument: Argument) {
        self.formatSubstring = formatSubstring
        self.placeholder = placeholder
        self.argument = argument
    }

    public var argumentCategory: ArgumentCategory {
        switch argument {
        case .data: .data
        case .double: .double
        case .signed: .int64
        case .string: .string
        case .unsigned: .uInt64
        case .undefined: .undefined
        }
    }

    public var argumentDataValue: Data? { if case .data(let value) = argument { value } else { nil } }
    public var argumentDoubleValue: Double { if case .double(let value) = argument { value } else { 0 } }
    public var argumentInt64Value: Int64 { if case .signed(let value) = argument { value } else { 0 } }
    public var argumentUInt64Value: UInt64 { if case .unsigned(let value) = argument { value } else { 0 } }
    public var argumentStringValue: String? { if case .string(let value) = argument { value } else { nil } }
    public var argumentNumberValue: NSNumber? {
        switch argument {
        case .double(let value): NSNumber(value: value)
        case .signed(let value): NSNumber(value: value)
        case .unsigned(let value): NSNumber(value: value)
        default: nil
        }
    }

    /// Splits `format` at its placeholders and reads each argument from `message` between the
    /// literal runs around it. A message that doesn't follow its format is one literal run.
    static func components(_ format: String, _ message: String) -> [OSLogMessageComponent] {
        // A `Logger` message is kept as its own format: its text is all literal.
        guard format != message else { return [OSLogMessageComponent(formatSubstring: message, placeholder: "", argument: .undefined)] }
        var parts: [(literal: String, placeholder: String, conversion: Character?)] = []
        var literal = ""
        var index = format.startIndex
        while index < format.endIndex {
            let character = format[index]
            index = format.index(after: index)
            guard character == "%", index < format.endIndex else { literal.append(character); continue }
            if format[index] == "%" { literal.append("%"); index = format.index(after: index); continue }
            var placeholder = "%"
            var conversion: Character?
            while index < format.endIndex {
                let next = format[index]
                placeholder.append(next)
                index = format.index(after: index)
                if next == "{" {
                    while index < format.endIndex, format[index] != "}" {
                        placeholder.append(format[index])
                        index = format.index(after: index)
                    }
                    continue
                }
                if next.isLetter && !"hlqjztL".contains(next) || next == "@" {
                    conversion = next
                    break
                }
            }
            parts.append((literal, placeholder, conversion))
            literal = ""
        }
        parts.append((literal, "", nil))
        guard parts.count > 1 else { return [OSLogMessageComponent(formatSubstring: message, placeholder: "", argument: .undefined)] }
        // Each argument is the message's text from the end of its literal run to the next run.
        var rest = Substring(message)
        var result: [OSLogMessageComponent] = []
        for (offset, part) in parts.enumerated() {
            guard rest.hasPrefix(part.literal) else {
                return [OSLogMessageComponent(formatSubstring: message, placeholder: "", argument: .undefined)]
            }
            rest = rest.dropFirst(part.literal.count)
            guard !part.placeholder.isEmpty else {
                result.append(OSLogMessageComponent(formatSubstring: part.literal, placeholder: "", argument: .undefined))
                break
            }
            let following = parts[offset + 1].literal
            let end = following.isEmpty ? (offset + 2 == parts.count ? rest.endIndex : rest.startIndex)
                : rest.range(of: following)?.lowerBound ?? rest.endIndex
            let text = String(rest[..<end])
            rest = rest[end...]
            result.append(OSLogMessageComponent(formatSubstring: part.literal, placeholder: part.placeholder,
                                                    argument: argument(text, part.conversion)))
        }
        return result
    }

    private static func argument(_ text: String, _ conversion: Character?) -> Argument {
        switch conversion {
        case "d", "i": Int64(text).map { .signed($0) } ?? .string(text)
        case "u", "x", "X", "o":
            UInt64(text, radix: conversion == "u" ? 10 : conversion == "o" ? 8 : 16).map { .unsigned($0) } ?? .string(text)
        case "f", "F", "e", "E", "g", "G", "a", "A": Double(text).map { .double($0) } ?? .string(text)
        case nil: .undefined
        default: .string(text)
        }
    }
}

// MARK: The store

/// A place in the store that reading entries starts from.
public final class OSLogPosition: @unchecked Sendable {
    /// Seconds since 1970: entries written at or after it are read.
    let time: Double
    init(time: Double) { self.time = time }
}

/// How a store's entries are enumerated.
public enum OSLogEnumerator {
    public struct Options: OptionSet, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        /// Newest first.
        public static let reverse = Options(rawValue: 1)
    }
}

/// The messages the page has logged, read back.
public final class OSLogStore: @unchecked Sendable {
    /// Which process's messages a store reads: on a page, either one is the page's own.
    public enum Scope: Int, Sendable {
        case system = 0, currentProcessIdentifier = 1
    }

    public let scope: Scope

    public init(scope: Scope) throws { self.scope = scope }

    /// A log archive's store. A page has no files from a Mac's `log collect` to read, so this
    /// fails as a missing archive does.
    public init(url: URL) throws {
        throw CocoaError(.fileReadNoSuchFile, userInfo: [NSURLErrorKey: url])
    }

    /// The store of the page's own messages.
    public static func local() throws -> OSLogStore { try OSLogStore(scope: .system) }

    /// The position at a date.
    public func position(date: Date) -> OSLogPosition {
        OSLogPosition(time: date.timeIntervalSince1970)
    }

    /// The position the interval before the newest entry.
    public func position(timeIntervalSinceEnd interval: TimeInterval) -> OSLogPosition {
        OSLogPosition(time: (_OSLogRecords.records.last?.time ?? _OSLogRecords.now()) - interval)
    }

    /// The position the interval after the page started (its process's launch).
    public func position(timeIntervalSinceLatestBoot interval: TimeInterval) -> OSLogPosition {
        OSLogPosition(time: _OSLogRecords.now() - ProcessInfo.processInfo.systemUptime + interval)
    }

    /// The entries from the position on, oldest first (newest first with `.reverse`).
    public func getEntries(with options: OSLogEnumerator.Options = [], at position: OSLogPosition? = nil) throws -> AnySequence<OSLogEntry> {
        try entries(options, position) { _ in true }
    }

    func entries(_ options: OSLogEnumerator.Options, _ position: OSLogPosition?, _ keep: (OSLogEntryLog) -> Bool) throws -> AnySequence<OSLogEntry> {
        let start = position?.time ?? -.infinity
        var read: [OSLogEntry] = []
        for record in _OSLogRecords.records where record.time >= start {
            let entry = OSLogEntryLog(record)
            if keep(entry) { read.append(entry) }
        }
        if options.contains(.reverse) { read.reverse() }
        return AnySequence(read)
    }
}

#if CoreData
// A predicate reads an entry's subsystem, category, message, level and date by name, as Apple's
// store matches them.
extension OSLogEntry: _CDKeyValueCoding {
    public func value(forKey key: String) -> Any? {
        let log = self as? OSLogEntryLog
        switch key {
        case "composedMessage": return composedMessage
        case "date": return date
        case "subsystem": return log?.subsystem
        case "category": return log?.category
        case "level": return log?.level.rawValue
        case "formatString": return log?.formatString
        case "process", "sender": return log?.process
        case "processIdentifier": return log?.processIdentifier
        default: return nil
        }
    }
}

extension OSLogStore {
    /// The entries from the position on that match the predicate.
    public func getEntries(with options: OSLogEnumerator.Options = [], at position: OSLogPosition? = nil,
                           matching predicate: NSPredicate?) throws -> AnySequence<OSLogEntry> {
        try entries(options, position) { predicate?.evaluate(with: $0) ?? true }
    }
}
#endif
#endif
