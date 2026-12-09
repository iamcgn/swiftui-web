// The grammar of `os_log`'s format strings, for the `os` and `OSLog` shadows. It is here so the
// test runner can check it: the shadows build only for wasm apps. `os_log` writes a message by
// putting each argument in place of the next placeholder, and keeps the arguments as it wrote
// them, so a log entry read back later gives each placeholder its own value. An entry written
// without its arguments is read back from the message, between the literal runs around each
// placeholder, and where two placeholders have no text between them the message can't say where
// one value ends, so neither is given.
// Character by character, with no string searching, as the rest of WebFoundation's text code.

/// The format strings `os_log` takes: literal runs, each followed by a placeholder.
public enum _OSLogFormat {
    /// A literal run and the placeholder after it. The last run has no placeholder.
    public struct Run: Equatable, Sendable {
        /// The literal text, with `%%` as a percent sign.
        public let literal: String
        /// The placeholder as written (`%{public}d`), or empty for the last run.
        public let placeholder: String
        /// The placeholder's conversion character (`d`, `@`, `f`), if it has one.
        public let conversion: Character?
    }

    /// The length modifiers a placeholder can have between its flags and its conversion.
    private static func isLengthModifier(_ character: Character) -> Bool {
        character == "h" || character == "l" || character == "q" || character == "L"
            || character == "j" || character == "z" || character == "t"
    }

    /// The format's literal runs, each with the placeholder after it, and the run after the last.
    public static func runs(_ format: String) -> [Run] {
        var runs: [Run] = []
        var literal = ""
        var index = format.startIndex
        while index < format.endIndex {
            let character = format[index]
            index = format.index(after: index)
            guard character == "%", index < format.endIndex else { literal.append(character); continue }
            if format[index] == "%" { literal.append("%"); index = format.index(after: index); continue }
            // The privacy braces, flags, width, precision and length, up to the conversion character.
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
                if next == "@" || next.isLetter && !isLengthModifier(next) {
                    conversion = next
                    break
                }
            }
            runs.append(Run(literal: literal, placeholder: placeholder, conversion: conversion))
            literal = ""
        }
        runs.append(Run(literal: literal, placeholder: "", conversion: nil))
        return runs
    }

    /// The message: the format with each placeholder replaced by the next argument, and the
    /// arguments that went in (a placeholder past the last argument is left empty).
    public static func render(_ format: String, _ arguments: [String]) -> (message: String, arguments: [String]) {
        var message = ""
        var used: [String] = []
        for run in runs(format) {
            message += run.literal
            guard !run.placeholder.isEmpty, used.count < arguments.count else { continue }
            let argument = arguments[used.count]
            used.append(argument)
            message += argument
        }
        return (message, used)
    }

    /// Each placeholder's value as the message shows it, in order. With the arguments the message
    /// was written with, those (nil past the last); otherwise the message's text between the
    /// literal runs, nil for a value the message can't separate from its neighbour. Nil when the
    /// message doesn't follow the format.
    public static func arguments(_ runs: [Run], message: String, recorded: [String]?) -> [String?]? {
        if let recorded {
            var values: [String?] = []
            for run in runs where !run.placeholder.isEmpty {
                values.append(values.count < recorded.count ? recorded[values.count] : nil)
            }
            return values
        }
        let text = Array(message)
        var at = 0
        var values: [String?] = []
        // Set from a placeholder followed directly by another until a literal run separates them.
        var ambiguous = false
        for (offset, run) in runs.enumerated() {
            let literal = Array(run.literal)
            guard matches(literal, in: text, at: at) else { return nil }
            at += literal.count
            guard !run.placeholder.isEmpty else { break }
            let following = Array(runs[offset + 1].literal)
            let isLast = offset + 2 == runs.count
            if following.isEmpty && !isLast {
                values.append(nil)
                ambiguous = true
                continue
            }
            let end: Int
            if isLast {
                // The last value runs to the trailing literal, which the next run checks.
                end = text.count - following.count
                guard end >= at else { return nil }
            } else {
                guard let found = firstMatch(following, in: text, from: at) else { return nil }
                end = found
            }
            values.append(ambiguous ? nil : String(text[at..<end]))
            ambiguous = false
            at = end
        }
        return values
    }

    private static func matches(_ needle: [Character], in text: [Character], at start: Int) -> Bool {
        guard start + needle.count <= text.count else { return false }
        var offset = 0
        while offset < needle.count {
            if text[start + offset] != needle[offset] { return false }
            offset += 1
        }
        return true
    }

    private static func firstMatch(_ needle: [Character], in text: [Character], from start: Int) -> Int? {
        var position = start
        while position + needle.count <= text.count {
            if matches(needle, in: text, at: position) { return position }
            position += 1
        }
        return nil
    }
}
