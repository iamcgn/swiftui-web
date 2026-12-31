// mslc: a shader file's functions as WGSL, as JSON on standard output, for the checks that hand
// the modules to a browser's WebGPU (Playwright/webgpu-metal).
//
//   mslc [--headers dir] <file.metal>...
import Foundation
import MSLCompiler

func describe(_ code: MSLStageCode) -> [String: Any] {
    ["name": code.name, "stage": code.stage.rawValue, "wgsl": code.wgsl, "bindings": code.bindings.map { binding -> [String: Any] in
        ["index": binding.index, "binding": binding.binding, "kind": "\(binding.kind)"]
    }]
}

var out: [[String: Any]] = []
var headers: [String: String] = [:]
var paths = Array(CommandLine.arguments.dropFirst())
if paths.first == "--headers", paths.count > 1 {
    let root = URL(fileURLWithPath: paths[1])
    for case let url as URL in FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) ?? .init() where ["h", "metal", "hpp"].contains(url.pathExtension) {
        if let text = try? String(contentsOf: url, encoding: .utf8) { headers[url.lastPathComponent] = text }
    }
    paths.removeFirst(2)
}
for path in paths {
    guard let source = try? String(contentsOfFile: path, encoding: .utf8) else { continue }
    var file: [String: Any] = ["file": (path as NSString).lastPathComponent]
    var codes: [[String: Any]] = []
    var errors: [String] = []
    do {
        let compiler = try MSLCompiler(source: source, headers: headers)
        errors += compiler.skipped.map { "\($0.name): \($0.reason)" }
        // A fragment function goes with the vertex function of the same name but for its stage,
        // or the first whose outputs it takes.
        let vertices = compiler.entries.filter { $0.stage == .vertex }.map(\.name)
        var paired: Set<String> = []
        for entry in compiler.entries where entry.stage == .kernel {
            do { codes.append(describe(try compiler.kernel(entry.name))) } catch { errors.append("\(entry.name): \(error)") }
        }
        for entry in compiler.entries where entry.stage == .fragment {
            var last: Error?
            let stem = entry.name.replacingOccurrences(of: "ragment", with: "ertex").replacingOccurrences(of: "fertex", with: "vertex").replacingOccurrences(of: "Fertex", with: "Vertex")
            for vertex in vertices.sorted(by: { a, b in a == stem && b != stem }) {
                do {
                    let pair = try compiler.pipeline(vertex: vertex, fragment: entry.name)
                    if paired.insert(vertex).inserted { codes.append(describe(pair.vertex)) }
                    codes.append(describe(pair.fragment!))
                    last = nil
                    break
                } catch { last = last ?? error }
            }
            if let last { errors.append("\(entry.name): \(last)") }
        }
        for vertex in vertices where !paired.contains(vertex) {
            do { codes.append(describe(try compiler.pipeline(vertex: vertex, fragment: nil).vertex)) } catch { errors.append("\(vertex): \(error)") }
        }
    } catch { errors.append("\(error)") }
    file["functions"] = codes
    file["errors"] = errors
    out.append(file)
}
FileHandle.standardOutput.write(try JSONSerialization.data(withJSONObject: out, options: [.prettyPrinted, .sortedKeys]))
