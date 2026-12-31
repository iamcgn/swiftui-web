// The Metal Shading Language's text to tokens: comments and line continuations out, macros
// expanded, conditionals taken. Metal's own headers (`metal_stdlib`, `simd/simd.h`) are what the
// compiler knows already; a header of the app's own (`ShaderTypes.h`) comes from the caller.

/// Why a shader, or one function of it, can't be translated.
public struct MSLError: Error, Equatable, Sendable, CustomStringConvertible {
    public let reason: String
    public let line: Int
    public init(_ reason: String, line: Int = 0) {
        self.reason = reason
        self.line = line
    }
    public var description: String { line > 0 ? "line \(line): \(reason)" : reason }
}

struct Tok: Equatable, Sendable {
    enum Kind: Sendable { case ident, int, float, string, punct, end }
    var kind: Kind
    var text: String
    var line: Int
    /// Whether white space came before it (what tells `#define F (x)` from `#define F(x)`).
    var spaced = false
}

struct Lexer {
    static let punctuation3 = ["<<=", ">>=", "...", "->*"]
    static let punctuation2 = ["[[", "]]", "::", "->", "++", "--", "<<", ">>", "<=", ">=", "==", "!=", "&&", "||", "+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=", "##"]

    static func isIdentStart(_ c: UInt8) -> Bool { (c >= 97 && c <= 122) || (c >= 65 && c <= 90) || c == 95 }
    static func isDigit(_ c: UInt8) -> Bool { c >= 48 && c <= 57 }

    /// The tokens of one logical line.
    static func tokens(_ line: ArraySlice<UInt8>, number: Int) -> [Tok] {
        var out: [Tok] = []
        let bytes = Array(line)
        var i = 0
        var spaced = false
        func text(_ a: Int, _ b: Int) -> String { String(decoding: bytes[a..<b], as: UTF8.self) }
        while i < bytes.count {
            let c = bytes[i]
            if c == 32 || c == 9 || c == 13 {
                spaced = true
                i += 1
                continue
            }
            let start = i
            var kind = Tok.Kind.punct
            if isIdentStart(c) {
                kind = .ident
                while i < bytes.count, isIdentStart(bytes[i]) || isDigit(bytes[i]) { i += 1 }
            } else if isDigit(c) || (c == 46 && i + 1 < bytes.count && isDigit(bytes[i + 1])) {
                kind = .int
                if c == 48, i + 1 < bytes.count, bytes[i + 1] == 120 || bytes[i + 1] == 88 {
                    i += 2
                    while i < bytes.count, isDigit(bytes[i]) || isIdentStart(bytes[i]) { i += 1 }
                } else {
                    while i < bytes.count {
                        let d = bytes[i]
                        if d == 46 { kind = .float } else if d == 101 || d == 69 {
                            kind = .float
                            if i + 1 < bytes.count, bytes[i + 1] == 43 || bytes[i + 1] == 45 { i += 1 }
                        } else if d == 102 || d == 70 || d == 104 || d == 72 {
                            kind = .float
                        } else if !(isDigit(d) || d == 117 || d == 85 || d == 108 || d == 76) {
                            break
                        }
                        i += 1
                    }
                }
            } else if c == 34 || c == 39 {
                kind = .string
                i += 1
                while i < bytes.count, bytes[i] != c { i += bytes[i] == 92 ? 2 : 1 }
                i = min(i + 1, bytes.count)
            } else {
                let three = i + 3 <= bytes.count ? text(i, i + 3) : ""
                let two = i + 2 <= bytes.count ? text(i, i + 2) : ""
                if punctuation3.contains(three) { i += 3 } else if punctuation2.contains(two) { i += 2 } else { i += 1 }
            }
            out.append(Tok(kind: kind, text: text(start, i), line: number, spaced: spaced))
            spaced = false
        }
        return out
    }
}

struct Macro {
    var parameters: [String]?
    var body: [Tok]
}

struct Preprocessor {
    var headers: [String: String] = [:]
    var macros: [String: Macro] = [:]
    private var included: Set<String> = []

    init(headers: [String: String] = [:], defines: [String: String] = [:]) {
        self.headers = headers
        for (name, value) in [("__METAL__", "1"), ("__METAL_VERSION__", "310"), ("__METAL_IOS__", "1")] + defines.map({ ($0.key, $0.value) }) {
            macros[name] = Macro(parameters: nil, body: Lexer.tokens(ArraySlice(value.utf8), number: 0))
        }
    }

    /// The source's lines with comments out and continued lines joined, each with its number.
    static func lines(_ source: String) -> [(number: Int, bytes: [UInt8])] {
        let input = Array(source.utf8)
        var out: [(Int, [UInt8])] = []
        var current: [UInt8] = []
        var line = 1, start = 1
        var i = 0
        while i < input.count {
            let c = input[i]
            let next = i + 1 < input.count ? input[i + 1] : 0
            if c == 47, next == 47 {
                while i < input.count, input[i] != 10 { i += 1 }
                continue
            }
            if c == 47, next == 42 {
                i += 2
                while i + 1 < input.count, !(input[i] == 42 && input[i + 1] == 47) {
                    if input[i] == 10 { line += 1 }
                    i += 1
                }
                i += 2
                current.append(32)
                continue
            }
            if c == 92, next == 10 || (next == 13 && i + 2 < input.count && input[i + 2] == 10) {
                line += 1
                i += next == 10 ? 2 : 3
                continue
            }
            if c == 10 {
                out.append((start, current))
                current = []
                line += 1
                start = line
            } else {
                current.append(c)
            }
            i += 1
        }
        out.append((start, current))
        return out
    }

    mutating func run(_ source: String) throws -> [Tok] {
        var out: [Tok] = []
        // Each open `#if`: whether its text is taken, and whether a branch of it has been.
        var conditions: [(taken: Bool, done: Bool)] = []
        var pending: [Tok] = []
        for (number, bytes) in Self.lines(source) {
            let tokens = Lexer.tokens(bytes[...], number: number)
            let active = conditions.allSatisfy(\.taken)
            guard let first = tokens.first, first.text == "#" else {
                if active { pending.append(contentsOf: tokens) }
                continue
            }
            out.append(contentsOf: try expand(pending, hidden: []))
            pending = []
            guard tokens.count > 1 else { continue }
            let rest = Array(tokens.dropFirst(2))
            switch tokens[1].text {
            case "if":
                let value = active ? try condition(rest) : false
                conditions.append((value, value || !active))
            case "ifdef", "ifndef":
                let known = rest.first.map { macros[$0.text] != nil } ?? false
                let value = active && known == (tokens[1].text == "ifdef")
                conditions.append((value, value || !active))
            case "elif":
                guard let last = conditions.popLast() else { throw MSLError("#elif without #if", line: number) }
                let value = !last.done && conditions.allSatisfy(\.taken) ? try condition(rest) : false
                conditions.append((value, last.done || value))
            case "else":
                guard let last = conditions.popLast() else { throw MSLError("#else without #if", line: number) }
                conditions.append((!last.done, true))
            case "endif":
                _ = conditions.popLast()
            case "define" where active:
                guard let name = rest.first else { continue }
                if rest.count > 1, rest[1].text == "(", !rest[1].spaced {
                    var parameters: [String] = []
                    var k = 2
                    while k < rest.count, rest[k].text != ")" {
                        if rest[k].text != "," { parameters.append(rest[k].text) }
                        k += 1
                    }
                    macros[name.text] = Macro(parameters: parameters, body: Array(rest.dropFirst(k + 1)))
                } else {
                    macros[name.text] = Macro(parameters: nil, body: Array(rest.dropFirst()))
                }
            case "undef" where active:
                if let name = rest.first { macros[name.text] = nil }
            case "include" where active, "import" where active:
                guard let name = rest.first, name.kind == .string else { continue }   // <metal_stdlib> and the like
                let path = String(name.text.dropFirst().dropLast())
                let file = path.split(separator: "/").last.map(String.init) ?? path
                guard let text = headers[path] ?? headers[file] else {
                    throw MSLError("it includes \"\(path)\", which isn't among its headers", line: number)
                }
                if included.insert(file).inserted || !text.contains("#pragma once") { out.append(contentsOf: try run(text)) }
            default:
                continue
            }
        }
        out.append(contentsOf: try expand(pending, hidden: []))
        return out
    }

    /// Macros expanded; one being expanded isn't again inside itself.
    func expand(_ tokens: [Tok], hidden: Set<String>) throws -> [Tok] {
        var out: [Tok] = []
        var i = 0
        while i < tokens.count {
            let token = tokens[i]
            guard token.kind == .ident, !hidden.contains(token.text), let macro = macros[token.text] else {
                out.append(token)
                i += 1
                continue
            }
            var body = macro.body
            var end = i + 1
            if let parameters = macro.parameters {
                guard end < tokens.count, tokens[end].text == "(" else {
                    out.append(token)
                    i += 1
                    continue
                }
                var arguments: [[Tok]] = [[]]
                var depth = 0
                var k = end
                while k < tokens.count {
                    let t = tokens[k].text
                    if t == "(" || t == "[" || t == "{" || t == "[[" { depth += 1 }
                    if t == ")" || t == "]" || t == "}" || t == "]]" { depth -= 1 }
                    if depth == 0 { break }
                    if t == ",", depth == 1 { arguments.append([]) } else if !(t == "(" && depth == 1 && k == end) { arguments[arguments.count - 1].append(tokens[k]) }
                    k += 1
                }
                end = k + 1
                var map: [String: [Tok]] = [:]
                for (n, parameter) in parameters.enumerated() {
                    if parameter == "..." {
                        map["__VA_ARGS__"] = Array(arguments.dropFirst(n).joined(separator: [Tok(kind: .punct, text: ",", line: token.line)]))
                    } else {
                        map[parameter] = n < arguments.count ? arguments[n] : []
                    }
                }
                var filled: [Tok] = []
                var j = 0
                while j < body.count {
                    // `a ## b` pastes the two into one token.
                    if j + 2 < body.count, body[j + 1].text == "##" {
                        var text = (map[body[j].text] ?? [body[j]]).map(\.text).joined()
                        while j + 2 < body.count, body[j + 1].text == "##" {
                            text += (map[body[j + 2].text] ?? [body[j + 2]]).map(\.text).joined()
                            j += 2
                        }
                        filled.append(contentsOf: Lexer.tokens(ArraySlice(text.utf8), number: token.line))
                        j += 1
                        continue
                    }
                    if let argument = map[body[j].text] { filled.append(contentsOf: try expand(argument, hidden: hidden)) } else { filled.append(body[j]) }
                    j += 1
                }
                body = filled
            }
            for n in body.indices { body[n].line = token.line }
            // What the expansion leaves may be a function-like macro's name whose arguments follow.
            out.append(contentsOf: try expand(body, hidden: hidden.union([token.text])))
            i = end
        }
        return out
    }

    /// An `#if`'s value.
    func condition(_ tokens: [Tok]) throws -> Bool {
        var resolved: [Tok] = []
        var i = 0
        while i < tokens.count {
            if tokens[i].text == "defined" {
                let parenthesised = i + 1 < tokens.count && tokens[i + 1].text == "("
                let name = i + (parenthesised ? 2 : 1)
                let known = name < tokens.count && macros[tokens[name].text] != nil
                resolved.append(Tok(kind: .int, text: known ? "1" : "0", line: tokens[i].line))
                i = name + (parenthesised ? 2 : 1)
                continue
            }
            resolved.append(tokens[i])
            i += 1
        }
        resolved = try expand(resolved, hidden: []).map { $0.kind == .ident ? Tok(kind: .int, text: "0", line: $0.line) : $0 }
        guard !resolved.isEmpty else { return false }
        let parser = Parser(tokens: resolved)
        return try parser.constant(try parser.expression()) != 0
    }
}
