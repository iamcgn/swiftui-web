// NSString's path completion on wasm, over the page's file system (FileManager's): a file
// picker's or a shell-like field's "complete what I typed". In this module rather than
// WebFoundation, as the matches come back as an `NSArray`, which is declared here
// (NSObjects.swift). The pointers are autoreleasing with the Objective-C runtime, as
// Foundation's are; without it they are plain pointers, which `&name` passes the same way.
#if os(WASI)
import WebFoundation

#if canImport(ObjectiveC)
public typealias _PathCompletionName = AutoreleasingUnsafeMutablePointer<NSString?>
public typealias _PathCompletionMatches = AutoreleasingUnsafeMutablePointer<NSArray?>
#else
public typealias _PathCompletionName = UnsafeMutablePointer<NSString?>
public typealias _PathCompletionMatches = UnsafeMutablePointer<NSArray?>
#endif

extension _WebNSString {
    /// The paths in the file system that start with this one: the directory the path names up
    /// to its last slash is read, and each entry whose name starts with the rest (in any case
    /// unless `flag`) and, when `filterTypes` is given, has one of those extensions, is a
    /// match. `outputName` gets the longest path all the matches share and `outputArray` the
    /// matches, spelled with this path's own directory part ("~/Doc" completes to
    /// "~/Documents"). Returns the number of matches, 0 when there are none (leaving both as
    /// they were).
    public func completePath(into outputName: _PathCompletionName?, caseSensitive flag: Bool,
                             matchesInto outputArray: _PathCompletionMatches?, filterTypes: [String]?) -> Int {
        let typed = string
        let slash = typed.lastIndex(of: "/")
        let directoryPart = slash.map { String(typed[...$0]) } ?? ""
        let prefix = slash.map { String(typed[typed.index(after: $0)...]) } ?? typed
        let searched = NSString(string: directoryPart.isEmpty ? FileManager.default.currentDirectoryPath : directoryPart).expandingTildeInPath
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: searched) else { return 0 }
        let folded = flag ? prefix : prefix.lowercased()
        let types = filterTypes.map { wanted in Set(wanted.map { flag ? $0 : $0.lowercased() }) }
        var matches: [String] = []
        for name in names.sorted() {
            guard (flag ? name : name.lowercased()).hasPrefix(folded) else { continue }
            if let types {
                let pathExtension = Self.completionExtension(of: name)
                guard types.contains(flag ? pathExtension : pathExtension.lowercased()) else { continue }
            }
            matches.append(directoryPart + name)
        }
        guard let first = matches.first else { return 0 }
        var shared = first
        for match in matches.dropFirst() {
            var common = ""
            for (left, right) in zip(shared, match) {
                guard flag ? left == right : left.lowercased() == right.lowercased() else { break }
                common.append(left)
            }
            shared = common
        }
        outputName?.pointee = NSString(string: shared)
        outputArray?.pointee = NSArray(array: matches)
        return matches.count
    }

    /// A file name's extension, the text after its last dot ("" when it has none).
    private static func completionExtension(of name: String) -> String {
        guard let dot = name.lastIndex(of: "."), dot > name.startIndex else { return "" }
        return String(name[name.index(after: dot)...])
    }
}
#endif
