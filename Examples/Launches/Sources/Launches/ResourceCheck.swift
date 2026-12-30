// A package target's resources as an app reads them (`resources: [.process("Resources")]`):
// a JSON file decoded from `Bundle.module`'s URL, two entries of its `Localizable.strings`
// table, an image file's bytes, and the bundle's listing. The build copies the files beside the
// assets and lists them in the manifest; `Bundle` reads one when asked.
import Foundation

enum ResourceCheck {
    private struct Config: Decodable {
        let name: String
        let version: Int
    }

    static func run() -> String {
        var parts: [String] = []
        if let url = Bundle.module.url(forResource: "config", withExtension: "json"),
           let data = try? Data(contentsOf: url), let config = try? JSONDecoder().decode(Config.self, from: data) {
            parts.append("json \(config.name) v\(config.version)")
        } else {
            parts.append("json missing")
        }
        parts.append(NSLocalizedString("greeting", bundle: .module, comment: "The check's greeting"))
        parts.append(String(localized: "farewell", bundle: .module))
        if let url = Bundle.module.url(forResource: "dot", withExtension: "png"), let data = try? Data(contentsOf: url) {
            parts.append("png \(data.count)\(data.starts(with: [0x89, 0x50, 0x4E, 0x47]) ? " signed" : " unsigned")")
        } else {
            parts.append("png missing")
        }
        parts.append("listed \(Bundle.module.urls(forResourcesWithExtension: "json", subdirectory: nil)?.count ?? -1)")
        return "resources: " + parts.joined(separator: " | ")
    }
}
