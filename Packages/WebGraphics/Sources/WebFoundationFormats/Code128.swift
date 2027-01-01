// Code 128 barcodes, as Core Image's `CICode128BarcodeGenerator` draws them (WebCoreImage),
// written from ISO/IEC 15417's description of the symbology: each symbol is three bars and
// three spaces 11 modules wide, the message is coded in code sets A (capitals and control
// characters), B (printable ASCII) or C (pairs of digits), switching where that is shorter,
// and a modulo-103 check symbol and the 13-module stop pattern end it. Not limited to wasm, so
// the host tests hold the bars to Apple's Core Image.

public enum _Code128 {
    /// The widths of the bars and spaces of symbols 0 to 105, bar first.
    static let patterns: [String] = """
        212222 222122 222221 121223 121322 131222 122213 122312 132212 221213 221312 231212 112232 122132 122231 113222 \
        123122 123221 223211 221132 221231 213212 223112 312131 311222 321122 321221 312212 322112 322211 212123 212321 \
        232121 111323 131123 131321 112313 132113 132311 211313 231113 231311 112133 112331 132131 113123 113321 133121 \
        313121 211331 231131 213113 213311 213131 311123 311321 331121 312113 312311 332111 314111 221411 431111 111224 \
        111422 121124 121421 141122 141221 112214 112412 122114 122411 142112 142211 241211 221114 413111 241112 134111 \
        111242 121142 121241 114212 124112 124211 411212 421112 421211 212141 214121 412121 111143 111341 131141 114113 \
        114311 411113 411311 113141 114131 311141 411131 211412 211214 211232
        """.split(separator: " ").map(String.init)
    /// The stop pattern: seven elements, 13 modules.
    static let stop = "2331112"

    enum CodeSet: Equatable { case a, b, c }

    static let startValue: [CodeSet: Int] = [.a: 103, .b: 104, .c: 105]
    /// The value that switches to a code set, from within another.
    static let switchValue: [CodeSet: Int] = [.a: 101, .b: 100, .c: 99]

    /// The symbol values of `message` (bytes below 128), start and check symbols included and
    /// the stop left out; nil for a byte past 127 or an empty message.
    public static func values(_ message: [UInt8]) -> [Int]? {
        guard !message.isEmpty, message.allSatisfy({ $0 < 128 }) else { return nil }
        var symbols: [Int] = []
        var set: CodeSet? = nil
        var i = 0
        func isDigit(_ k: Int) -> Bool { k < message.count && message[k] >= 48 && message[k] <= 57 }
        func digitRun(_ k: Int) -> Int {
            var end = k
            while isDigit(end) { end += 1 }
            return end - k
        }
        func letterSet(_ k: Int) -> CodeSet {
            // A control character needs A; a lower-case letter or one past 95 needs B. The first
            // of the two to come decides, and B when neither does.
            var j = k
            while j < message.count {
                if message[j] < 32 { return .a }
                if message[j] >= 96 { return .b }
                j += 1
            }
            return .b
        }
        func enter(_ next: CodeSet) {
            if let current = set {
                if current != next { symbols.append(switchValue[next]!) }
            } else {
                symbols.append(startValue[next]!)
            }
            set = next
        }
        while i < message.count {
            let run = digitRun(i)
            let atStart = set == nil, reachesEnd = i + run == message.count
            // Pairs of digits go in C from the start for 4 or more (or 2 or more that are the
            // whole message), and after other characters for 6 or more, at the end too: Core
            // Image keeps "abc123def4567"'s last four digits in B.
            let wantsC = set == .c ? run >= 2 : (atStart ? (run >= 4 || (run >= 2 && reachesEnd)) : run >= 6)
            if wantsC {
                // An odd run after other characters starts with one digit in A or B; at the start
                // the pairs come first and the odd digit after them ("123" is C 12, B 3, as Core
                // Image writes it).
                if run % 2 == 1 && set != nil && set != .c {
                    enter(set ?? letterSet(i))
                    symbols.append(Int(message[i]) - 32)
                    i += 1
                }
                enter(.c)
                while digitRun(i) >= 2 {
                    symbols.append((Int(message[i]) - 48) * 10 + Int(message[i + 1]) - 48)
                    i += 2
                }
                continue
            }
            let byte = Int(message[i])
            if set == nil || set == .c {
                enter(letterSet(i))
            } else if set == .a && byte >= 96 {
                enter(.b)
            } else if set == .b && byte < 32 {
                enter(.a)
            }
            symbols.append(set == .a ? (byte < 32 ? byte + 64 : byte - 32) : byte - 32)
            i += 1
        }
        var sum = symbols[0]
        for (k, value) in symbols.enumerated().dropFirst() { sum += value * k }
        symbols.append(sum % 103)
        return symbols
    }

    /// The modules of `message`, dark or light, from the first bar to the last: 11 for each
    /// symbol and 13 for the stop, without the quiet space.
    public static func modules(_ message: [UInt8]) -> [Bool]? {
        guard let symbols = Self.values(message) else { return nil }
        var modules: [Bool] = []
        for pattern in symbols.map({ patterns[$0] }) + [stop] {
            for (k, width) in pattern.enumerated() {
                let count = Int(String(width))!
                for _ in 0..<count { modules.append(k % 2 == 0) }
            }
        }
        return modules
    }
}
