// Foundation's `Bundle` on wasm (decision 0021): FoundationEssentials has none. The app is one
// bundle whose resources are the files `scripts/assets.py` copied beside the module (asset
// catalogs by name; a package target's processed resources under the target's name), so a
// bundle made from any path answers for the app, and `Bundle.module` (SwiftPM's generated
// accessor extends `Foundation.Bundle` with it) resolves. Resource URLs are relative to the page.
#if os(WASI)
open class Bundle: _WebObjectBase, @unchecked Sendable {
    /// The app's bundle.
    public static let main = Bundle(_path: "/")
    /// Every bundle the app has loaded that is not a framework: the app's alone.
    public class var allBundles: [Bundle] { [main] }
    /// Every framework the app has loaded: none, as an app's frameworks are in its one wasm module.
    public class var allFrameworks: [Bundle] { [] }

    public let bundlePath: String
    public var bundleURL: URL { URL(fileURLWithPath: bundlePath) }
    public var resourcePath: String? { bundlePath }
    public var resourceURL: URL? { bundleURL }
    /// The App Store receipt: none on the web, where nothing was bought from the App Store.
    public var appStoreReceiptURL: URL? { nil }
    public var bundleIdentifier: String? { Bundle._identifier ?? infoDictionary?["CFBundleIdentifier"] as? String }
    /// The app's Info.plist, as Xcode writes it into an app: what the build recorded from the
    /// app's project (scripts/build-wasm.sh, the manifest's `info`, installed by the browser
    /// host), over the keys every app's bundle has, so code that force-unwraps the version or
    /// the identifier (GoCycling, Harbour) gets one.
    public var infoDictionary: [String: Any]? { Bundle._standardInfo.merging(Bundle._info ?? [:]) { _, recorded in recorded } }
    /// The app's languages, from its string catalogs and `.lproj` folders as the bundle's build
    /// recorded them (`scripts/assets.py`, the manifest; the browser host installs them).
    nonisolated(unsafe) public static var _hostLocalizations: (languages: [String], source: String?)?

    /// The localizations the bundle holds, as on iOS: every language of its string catalogs
    /// and `.lproj` folders (EnvironmentOverrides builds its locale picker from them, decision
    /// 0021); the development language alone when the build recorded none.
    public var localizations: [String] {
        let recorded = Self._hostLocalizations?.languages ?? []
        return recorded.isEmpty ? [developmentLocalization ?? "en"] : recorded
    }

    /// The catalogs' source language (`en` without catalogs).
    public var developmentLocalization: String? { Self._hostLocalizations?.source ?? "en" }

    /// The bundle's languages the user prefers, best first: the current locale's language
    /// where the bundle has it (a region-specific tag or its language), else the development one.
    public var preferredLocalizations: [String] {
        let current = Locale.current
        let identifier = current.identifier.replacingOccurrences(of: "_", with: "-")
        let language = current.languageCode ?? "en"
        let held = localizations
        if held.contains(identifier) { return [identifier] }
        if let match = held.first(where: { $0 == language || $0.hasPrefix(language + "-") }) { return [match] }
        return [developmentLocalization ?? held.first ?? "en"]
    }

    /// The identifier and Info dictionary the host installs (`CFBundleName` and friends).
    nonisolated(unsafe) public static var _identifier: String?
    nonisolated(unsafe) public static var _info: [String: Any]?
    /// The keys Xcode writes into every app's Info.plist, with its defaults for a new project,
    /// for an app whose build recorded none of its own.
    static var _standardInfo: [String: Any] {
        ["CFBundleIdentifier": _identifier ?? "app.swiftuiweb", "CFBundleName": "App", "CFBundleDisplayName": "App",
         "CFBundleExecutable": "App", "CFBundleShortVersionString": "1.0", "CFBundleVersion": "1",
         "CFBundleDevelopmentRegion": "en", "CFBundleInfoDictionaryVersion": "6.0", "CFBundlePackageType": "APPL"]
    }
    /// Where a resource of the app lives relative to the page (the host's assets directory).
    nonisolated(unsafe) public static var _resourceBase = "assets/"

    public required init(_path path: String) { bundlePath = path }
    public convenience init?(path: String) { self.init(_path: path) }
    public convenience init?(url: URL) { self.init(_path: url.path) }
    public convenience init(for aClass: AnyClass) { self.init(_path: "/") }
    public convenience init?(identifier: String) { self.init(_path: "/") }

    /// Whether the bundle's executable code is loaded. The app's code is all in its one wasm
    /// module, which is running, so the main bundle's is; no other bundle has code on the web.
    public var isLoaded: Bool { bundlePath == Bundle.main.bundlePath }

    /// Loads the bundle's executable code. A page can't load code from another bundle, so this
    /// answers `true` for the app's own (already loaded) and `false` for any other, as a bundle
    /// whose code fails to load does on iOS (Inject's `InjectionIII` bundle in a debug build).
    @discardableResult
    open func load() -> Bool { isLoaded }

    /// Unloads the bundle's code: nothing a page loaded can be unloaded, so `false`.
    open func unload() -> Bool { false }

    /// Loads the bundle's code, throwing `NSExecutableLoadError` (3587) where `load()` answers `false`.
    open func loadAndReturnError() throws {
        guard load() else { throw NSError(domain: NSCocoaErrorDomain, code: 3587, userInfo: [NSFilePathErrorKey: bundlePath]) }
    }

    public func object(forInfoDictionaryKey key: String) -> Any? { infoDictionary?[key] }

    /// The URL of a resource beside the app's assets: `assets/<name>.<ext>`.
    public func url(forResource name: String?, withExtension ext: String?) -> URL? {
        url(forResource: name, withExtension: ext, subdirectory: nil)
    }
    public func url(forResource name: String?, withExtension ext: String?, subdirectory: String?) -> URL? {
        guard let path = _ownPath(Bundle._plainPath(name, ext, subdirectory)) else { return nil }
        // A name with a space (Mlem's "Gentle Info.ahap") is percent-encoded in the URL, as
        // Foundation's file URL is; `_resourcePath` decodes it to find the listed file.
        return URL(string: path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? path)
    }
    /// The resource's path under the assets, as written (spaces and all), as Foundation's
    /// `path(forResource:)` gives a file path, not a URL.
    static func _plainPath(_ name: String?, _ ext: String?, _ subdirectory: String?) -> String? {
        guard let name else { return nil }
        var path = _resourceBase
        if let subdirectory, !subdirectory.isEmpty { path += subdirectory + "/" }
        path += name
        if let ext, !ext.isEmpty { path += "." + ext }
        return path
    }

    /// The folder a package target's bundle keeps its own copies in, beside the assets: two
    /// targets' resources of the same name can't share the assets' one folder, so the build
    /// copies each such file into `<Package>_<Target>.resources/` as well (scripts/build-wasm.sh),
    /// and a bundle made from that path (SwiftPM's `Bundle.module`) reads its own. A bundle
    /// whose path names no such folder (the main bundle) has none.
    var _resourceFolder: String? { Bundle._folderName(bundlePath.split(separator: "/").last ?? "") }

    /// A bundle directory's name as the build names its folder: `<name>.resources`, from a
    /// SwiftPM `.resources` or a Swift Build `.bundle`.
    static func _folderName(_ component: Substring) -> String? {
        for suffix in [".resources", ".bundle"] where component.hasSuffix(suffix) && component.count > suffix.count {
            return String(component.dropLast(suffix.count)) + ".resources"
        }
        return nil
    }

    /// A resource path under the assets (`assets/config.json`), moved into this bundle's own
    /// folder when the build copied the file there (a name another target's resources share);
    /// as it was otherwise.
    func _ownPath(_ path: String?) -> String? {
        guard let path, path.hasPrefix(Bundle._resourceBase) else { return path }
        let relative = String(path.dropFirst(Bundle._resourceBase.count))
        return Bundle._resourceBase + _ownRelative(relative)
    }

    /// A path relative to the assets, in this bundle's own folder when the build copied it there.
    func _ownRelative(_ relative: String) -> String {
        guard let folder = _resourceFolder, let listed = Bundle._hostResources, listed.contains(folder + "/" + relative) else { return relative }
        return folder + "/" + relative
    }
    private static func _localizedFolder(_ subdirectory: String?, _ localizationName: String?) -> String? {
        guard let localizationName, !localizationName.isEmpty else { return subdirectory }
        let folder = localizationName + ".lproj"
        if let subdirectory, !subdirectory.isEmpty { return subdirectory + "/" + folder }
        return folder
    }
    /// A resource for one localization: in its `<localization>.lproj` folder, or beside the
    /// others when `localization` is nil (R.swift's string-table lookup).
    public func url(forResource name: String?, withExtension ext: String?, subdirectory: String?, localization localizationName: String?) -> URL? {
        url(forResource: name, withExtension: ext, subdirectory: Bundle._localizedFolder(subdirectory, localizationName))
    }
    public func path(forResource name: String?, ofType ext: String?, inDirectory subpath: String?, forLocalization localizationName: String?) -> String? {
        _ownPath(Bundle._plainPath(name, ext, Bundle._localizedFolder(subpath, localizationName)))
    }
    public func urls(forResourcesWithExtension ext: String?, subdirectory: String?, localization localizationName: String?) -> [URL]? { [] }
    public func path(forResource name: String?, ofType ext: String?) -> String? {
        _ownPath(Bundle._plainPath(name, ext, nil))
    }
    public func path(forResource name: String?, ofType ext: String?, inDirectory subpath: String?) -> String? {
        _ownPath(Bundle._plainPath(name, ext, subpath))
    }
    /// Resource listings: the package resources the build copied (`scripts/build-wasm.sh` lists
    /// them in the manifest) in that folder with that extension; none where the build listed none,
    /// as a bundle with no resources of that type answers (Alamofire's pinned-certificate scan).
    public func urls(forResourcesWithExtension ext: String?, subdirectory: String?) -> [URL]? {
        Bundle._listed(ext, in: subdirectory).compactMap { URL(string: Bundle._resourceBase + _ownRelative($0)) }
    }
    public func paths(forResourcesOfType ext: String?, inDirectory subpath: String?) -> [String] {
        Bundle._listed(ext, in: subpath).map { Bundle._resourceBase + _ownRelative($0) }
    }

    /// The package resources the build copied beside the assets, as paths under them
    /// (`config.json`, `en.lproj/Localizable.strings`); the host installs the manifest's list.
    /// Setting the list again (a host reinstalling it, a test) drops what was read under the old one.
    nonisolated(unsafe) public static var _hostResources: Set<String>? {
        didSet {
            resourceCache = [:]
            tables = [:]
            _clearLocalizedTables()
        }
    }
    /// Reads a listed resource's bytes, given its address relative to the page (the browser host
    /// asks for it at once, as a file read is synchronous). Nil when it can't be read.
    nonisolated(unsafe) public static var _hostReadResource: ((String) -> [UInt8]?)?
    nonisolated(unsafe) private static var resourceCache: [String: Data] = [:]
    nonisolated(unsafe) private static var tables: [String: [String: String]] = [:]

    static func _listed(_ ext: String?, in subdirectory: String?) -> [String] {
        let folder = subdirectory.map { $0.hasSuffix("/") ? $0 : $0 + "/" } ?? ""
        return (_hostResources ?? []).filter { path in
            guard path.hasPrefix(folder) else { return false }
            let rest = path.dropFirst(folder.count)
            guard !rest.contains("/") else { return false }
            guard let ext, !ext.isEmpty else { return true }
            return rest.hasSuffix("." + (ext.hasPrefix(".") ? String(ext.dropFirst()) : ext))
        }.sorted()
    }

    /// Where a URL lands among the listed resources: a relative one under the assets
    /// (`assets/config.json`, as `url(forResource:)` makes them), or a file URL under a bundle's
    /// path (`Bundle.module.resourceURL` appending `config.json`, `/<Package>_<Target>.resources/
    /// config.json`): that bundle's own copy when the build made one, else the file beside the
    /// assets. Nil for anything else.
    static func _resourcePath(_ url: URL) -> String? {
        guard let listed = _hostResources, !listed.isEmpty else { return nil }
        var path: Substring
        if url.scheme == nil { path = Substring(url.relativeString) }
        else if url.isFileURL { path = Substring(url.path) } else { return nil }
        if path.contains("%"), let plain = String(path).removingPercentEncoding { path = Substring(plain) }
        while path.hasPrefix("./") { path = path.dropFirst(2) }
        while path.hasPrefix("/") { path = path.dropFirst() }
        if path.hasPrefix(_resourceBase) { path = path.dropFirst(_resourceBase.count) }
        if let slash = path.firstIndex(of: "/"), let folder = _folderName(path[..<slash]) {
            let rest = path[path.index(after: slash)...]
            let own = folder + "/" + rest
            if listed.contains(own) { return own }
            path = rest
        }
        return listed.contains(String(path)) ? String(path) : nil
    }

    /// A listed resource's bytes, read once (`Data(contentsOf:)` on a resource URL).
    public static func _resource(at url: URL) -> Data? {
        guard let path = _resourcePath(url) else { return nil }
        if let data = resourceCache[path] { return data }
        guard let bytes = _hostReadResource?(_resourceBase + path) else { return nil }
        let data = Data(bytes)
        resourceCache[path] = data
        return data
    }

    /// Localized strings: the key's entry in the bundle's string table (`<table>.stringsdict` or
    /// `.strings`, else `Localizable`'s) for the first of its preferred languages that has one,
    /// then the development language's and the table beside the languages, then the table's
    /// string catalog (`.xcstrings`); else `value`, else the key. An entry with plural forms
    /// returns its format, which `String(format:)` and `localizedStringWithFormat` fill by them.
    public func localizedString(forKey key: String, value: String?, table: String?) -> String {
        if let entry = _localizedEntry(forKey: key, table: table) { return entry.lookedUp }
        if let value, !value.isEmpty { return value }
        return key
    }

    static func _table(_ path: String) -> [String: String]? {
        if let table = tables[path] { return table }
        guard _hostResources?.contains(path) == true, let url = URL(string: _resourceBase + path), let data = _resource(at: url) else { return nil }
        let table = _StringsFile.parse(Array(data)) ?? [:]
        tables[path] = table
        return table
    }
}

/// A `.strings` file's entries: an old-style table (`"key" = "value";`, comments, UTF-8 or
/// UTF-16), or a property list of strings (a build that compiled the table).
public enum _StringsFile {
    public static func parse(_ bytes: [UInt8]) -> [String: String]? {
        if bytes.starts(with: Array("bplist".utf8)) || bytes.drop(while: { $0 == 0x20 || $0 == 0x0A || $0 == 0x0D || $0 == 0x09 || $0 == 0xEF || $0 == 0xBB || $0 == 0xBF }).first == UInt8(ascii: "<") {
            guard let (value, _) = try? _PlistValue.read(bytes), case .dictionary(let entries) = value else { return nil }
            var table: [String: String] = [:]
            for (key, item) in entries { if case .string(let text) = item { table[key] = text } }
            return table
        }
        let text: String
        if bytes.starts(with: [0xFF, 0xFE]) || bytes.starts(with: [0xFE, 0xFF]) {
            let little = bytes[0] == 0xFF
            var units: [UInt16] = []
            var i = 2
            while i + 1 < bytes.count {
                units.append(little ? UInt16(bytes[i]) | UInt16(bytes[i + 1]) << 8 : UInt16(bytes[i]) << 8 | UInt16(bytes[i + 1]))
                i += 2
            }
            text = String(decoding: units, as: UTF16.self)
        } else {
            text = String(decoding: bytes.starts(with: [0xEF, 0xBB, 0xBF]) ? Array(bytes.dropFirst(3)) : bytes, as: UTF8.self)
        }
        return table(Array(text.unicodeScalars))
    }

    private static func table(_ s: [Unicode.Scalar]) -> [String: String]? {
        var i = 0
        var table: [String: String] = [:]
        func skip() {
            while i < s.count {
                if s[i].properties.isWhitespace { i += 1 }
                else if s[i] == "/", i + 1 < s.count, s[i + 1] == "/" { while i < s.count, s[i] != "\n" { i += 1 } }
                else if s[i] == "/", i + 1 < s.count, s[i + 1] == "*" {
                    i += 2
                    while i + 1 < s.count, !(s[i] == "*" && s[i + 1] == "/") { i += 1 }
                    i += 2
                } else { return }
            }
        }
        func token() -> String? {
            guard i < s.count else { return nil }
            if s[i] != "\"" {
                var out = ""
                while i < s.count, s[i].properties.isAlphabetic || ("0"..."9").contains(s[i]) || "_.$:/-".unicodeScalars.contains(s[i]) {
                    out.unicodeScalars.append(s[i]); i += 1
                }
                return out.isEmpty ? nil : out
            }
            i += 1
            var out = ""
            while i < s.count, s[i] != "\"" {
                if s[i] == "\\", i + 1 < s.count {
                    i += 1
                    switch s[i] {
                    case "n": out += "\n"
                    case "t": out += "\t"
                    case "r": out += "\r"
                    case "U", "u":
                        var hex = ""
                        while hex.count < 4, i + 1 < s.count, s[i + 1].properties.isASCIIHexDigit { i += 1; hex.unicodeScalars.append(s[i]) }
                        if let code = UInt32(hex, radix: 16), let scalar = Unicode.Scalar(code) { out.unicodeScalars.append(scalar) }
                    default: out.unicodeScalars.append(s[i])
                    }
                } else { out.unicodeScalars.append(s[i]) }
                i += 1
            }
            guard i < s.count else { return nil }
            i += 1
            return out
        }
        while true {
            skip()
            guard i < s.count else { return table }
            guard let key = token() else { return nil }
            skip()
            if i < s.count, s[i] == ";" { table[key] = key; i += 1; continue }
            guard i < s.count, s[i] == "=" else { return nil }
            i += 1
            skip()
            guard let value = token() else { return nil }
            skip()
            guard i < s.count, s[i] == ";" else { return nil }
            i += 1
            table[key] = value
        }
    }
}
#endif
