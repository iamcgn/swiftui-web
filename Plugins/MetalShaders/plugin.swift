// The MetalShaders build plugin (decision 0030): for a target whose directory holds `.metal`
// files, it runs MetalShadersGen to translate their SwiftUI shader functions (`[[ stitchable ]]`)
// to GLSL and write them as `ShaderLibrary` members, so `colorEffect`, `distortionEffect` and
// `layerEffect` run them in the browser. Exclude the `.metal` files from the target (SwiftPM
// doesn't build them off Apple's platforms); the plugin reads them from its directory.
import Foundation
import PackagePlugin

@main
struct MetalShaders: BuildToolPlugin {
    func createBuildCommands(context: PluginContext, target: Target) async throws -> [Command] {
        guard let target = target as? SourceModuleTarget else { return [] }
        let files = Self.metalFiles(in: target.directoryURL)
        guard !files.isEmpty else { return [] }
        let output = context.pluginWorkDirectoryURL.appending(path: "MetalShaders.swift")
        return [
            .buildCommand(
                displayName: "Translating Metal shaders for \(target.name)",
                executable: try context.tool(named: "MetalShadersGen").url,
                arguments: [output.path] + files.map(\.path),
                inputFiles: files,
                outputFiles: [output]
            ),
        ]
    }

    /// The `.metal` files under the directory, in a stable order.
    static func metalFiles(in directory: URL) -> [URL] {
        guard let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { return [] }
        var found: [URL] = []
        for case let url as URL in enumerator {
            switch url.pathExtension {
            case "metal": found.append(url)
            case "build", "xcodeproj", "xcassets", "bundle": enumerator.skipDescendants()
            default: continue
            }
        }
        return found.sorted { $0.path < $1.path }
    }
}
