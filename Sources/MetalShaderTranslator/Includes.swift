// A Metal file's own headers (`#include "Common.h"`), read in where the line stands, as Metal's
// compiler does; the GLSL a translation writes has no includes of its own. A header comes in once
// per library, whichever file names it first, as most guard themselves; one the build didn't copy
// leaves its line, which translation then drops, so the functions that need its types say so.
// Angle-bracket includes (`<metal_stdlib>`) are Metal's own and stay as they are.
extension MetalShaderTranslator {
    /// `source` with each quoted include replaced by the header it names, found by its path
    /// beside `directory` (the including file's folder, relative to the library's), then from the
    /// library's root, then by its file name alone; `included` keeps the headers already read in.
    public static func inlineIncludes(_ source: String, directory: String = "", headers: [String: String],
                                      included: inout Set<String>) -> String {
        var out: [Substring] = []
        for line in source.split(separator: "\n", omittingEmptySubsequences: false) {
            guard let name = quotedInclude(line) else { out.append(line); continue }
            guard let path = resolve(name, directory: directory, in: headers) else { out.append(line); continue }
            guard !included.contains(path) else { continue }
            included.insert(path)
            let folder = path.split(separator: "/").dropLast().joined(separator: "/")
            out.append(Substring(inlineIncludes(headers[path]!, directory: folder, headers: headers, included: &included)))
        }
        return out.joined(separator: "\n")
    }

    /// The name in `#include "name"`, or nil for any other line.
    static func quotedInclude(_ line: Substring) -> String? {
        let text = line.drop(while: { $0 == " " || $0 == "\t" })
        guard text.hasPrefix("#") else { return nil }
        let rest = text.dropFirst().drop(while: { $0 == " " || $0 == "\t" })
        guard rest.hasPrefix("include") else { return nil }
        let after = rest.dropFirst("include".count).drop(while: { $0 == " " || $0 == "\t" })
        guard after.first == "\"", let end = after.dropFirst().firstIndex(of: "\"") else { return nil }
        return String(after[after.index(after: after.startIndex)..<end])
    }

    private static func resolve(_ name: String, directory: String, in headers: [String: String]) -> String? {
        func normalized(_ path: String) -> String {
            var parts: [Substring] = []
            for part in path.split(separator: "/") where part != "." {
                if part == "..", !parts.isEmpty { parts.removeLast() } else if part != ".." { parts.append(part) }
            }
            return parts.joined(separator: "/")
        }
        let beside = normalized(directory.isEmpty ? name : directory + "/" + name)
        if headers[beside] != nil { return beside }
        let root = normalized(name)
        if headers[root] != nil { return root }
        let file = String(name.split(separator: "/").last ?? "")
        return headers.keys.sorted().first { $0 == file || $0.hasSuffix("/" + file) }
    }
}
