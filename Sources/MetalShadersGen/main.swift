// MetalShadersGen: the MetalShaders build plugin's tool (decision 0030). It reads a target's
// `.metal` files, translates their `[[ stitchable ]]` functions to GLSL (MetalShaderTranslator),
// and writes them as members of `ShaderLibrary`, so `ShaderLibrary.wave(.float(t))` and
// `ShaderLibrary.default.wave(...)` reach the translated function and the painter can run it.
// The members are internal to the target, as the functions are its library's. A function the
// translator leaves out keeps going through `ShaderLibrary`'s dynamic members, and the view
// draws without it; the tool says which and why.
//
//   MetalShadersGen <output.swift> <file.metal>...
//   MetalShadersGen --render <output.json> <file.metal|file.swift>...
//
// The second form writes what the WebGL2 device makes of a file's `vertex` and `fragment`
// functions (decision 0031), as JSON for Playwright/metal-corpus-probe.mjs: from a `.metal`
// file, or from the multi-line string literals of a `.swift` file that compiles Metal source at
// run time with `makeLibrary(source:)`.

#if os(WASI)
print("MetalShadersGen runs on the build host")
#else
import Foundation
import MetalShaderTranslator

let arguments = CommandLine.arguments.dropFirst()

/// The Metal sources in a file: the whole of a `.metal` file, or each `"""` literal of a Swift
/// file that holds a `vertex` or `fragment` function.
func metalSources(_ text: String, path: String) -> [String] {
    guard path.hasSuffix(".swift") else { return [text] }
    let parts = text.components(separatedBy: "\"\"\"")
    return stride(from: 1, to: parts.count, by: 2).map { parts[$0] }.filter { $0.contains("vertex ") || $0.contains("fragment ") }
}

if arguments.first == "--render" {
    let rest = Array(arguments.dropFirst())
    guard let jsonPath = rest.first else {
        FileHandle.standardError.write(Data("usage: MetalShadersGen --render <output.json> <file>...\n".utf8))
        exit(1)
    }
    var libraries: [[String: Any]] = []
    for path in rest.dropFirst().sorted() {
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { continue }
        for source in metalSources(text, path: path) {
            let result = MetalShaderTranslator.translateRender(source)
            libraries.append([
                "file": (path as NSString).lastPathComponent,
                "functions": result.functions.map { ["name": $0.name, "stage": $0.stage.rawValue, "glsl": $0.glsl] },
                "skipped": result.skipped.map { ["name": $0.name, "reason": $0.reason] },
            ])
        }
    }
    do {
        let data = try JSONSerialization.data(withJSONObject: libraries, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: URL(fileURLWithPath: jsonPath))
    } catch {
        FileHandle.standardError.write(Data("MetalShadersGen: \(error)\n".utf8))
        exit(1)
    }
    exit(0)
}
guard let outputPath = arguments.first else {
    FileHandle.standardError.write(Data("usage: MetalShadersGen <output.swift> <file.metal>...\n".utf8))
    exit(1)
}

/// A Swift string literal holding `text`.
func literal(_ text: String) -> String {
    var out = "\""
    for c in text.unicodeScalars {
        switch c {
        case "\\": out += "\\\\"
        case "\"": out += "\\\""
        case "\n": out += "\\n"
        case "\t": out += "\\t"
        case "\r": break
        default: out.unicodeScalars.append(c)
        }
    }
    return out + "\""
}

/// Names `ShaderLibrary` has itself, which a function can't take.
let taken: Set<String> = ["default", "bundle", "source", "init", "self", "Type"]

var members: [String] = []
var sources: [String] = []
var seen: Set<String> = []
for path in arguments.dropFirst().sorted() {
    guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { continue }
    let file = (path as NSString).lastPathComponent
    let result = MetalShaderTranslator.translate(text)
    for skipped in result.skipped {
        print("note: \(file): \(skipped.name) is left out, as \(skipped.reason); views draw without it")
    }
    for function in result.functions where !taken.contains(function.name) && seen.insert(function.name).inserted {
        let parameters = function.parameters.map { "." + $0.rawValue }.joined(separator: ", ")
        sources.append("""
            static let `\(function.name)` = _ShaderSource(entry: "\(function.entry)", parameters: [\(parameters)], returnsColor: \(function.returnsColor),
                                                    glsl: \(literal(function.glsl)))
        """)
        members.append("""
            static var `\(function.name)`: ShaderFunction { ShaderFunction(library: .default, name: "\(function.name)", _source: _MetalShaders.`\(function.name)`) }
            var `\(function.name)`: ShaderFunction { ShaderFunction(library: self, name: "\(function.name)", _source: _MetalShaders.`\(function.name)`) }
        """)
    }
}

var output = "// Written by MetalShadersGen from this target's .metal files: its SwiftUI shader functions as GLSL.\n"
if !members.isEmpty {
    output += """
    import SwiftUI

    extension ShaderLibrary {
    \(members.joined(separator: "\n"))
    }

    private enum _MetalShaders {
    \(sources.joined(separator: "\n"))
    }

    """
}
do {
    try output.write(toFile: outputPath, atomically: true, encoding: .utf8)
} catch {
    FileHandle.standardError.write(Data("MetalShadersGen: \(error)\n".utf8))
    exit(1)
}
#endif
