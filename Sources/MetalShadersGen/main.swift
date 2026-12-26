// MetalShadersGen: the MetalShaders build plugin's tool (decision 0030). It reads a target's
// `.metal` files, translates their `[[ stitchable ]]` functions to GLSL (MetalShaderTranslator),
// and writes them as members of `ShaderLibrary`, so `ShaderLibrary.wave(.float(t))` and
// `ShaderLibrary.default.wave(...)` reach the translated function and the painter can run it.
// The members are internal to the target, as the functions are its library's. A function the
// translator leaves out keeps going through `ShaderLibrary`'s dynamic members, and the view
// draws without it; the tool says which and why.
//
//   MetalShadersGen <output.swift> <file.metal>...

#if os(WASI)
print("MetalShadersGen runs on the build host")
#else
import Foundation
import MetalShaderTranslator

let arguments = CommandLine.arguments.dropFirst()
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
