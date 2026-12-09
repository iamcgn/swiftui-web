// The filename extensions of Apple's system type table, which `UTType` (WebGraphics) and an item
// provider made for a file (`NSItemProvider(contentsOf:)`, here) both read.

/// Apple's system type table as far as filename extensions go: each declared type's preferred
/// extension and the other extensions that name a type.
public enum _UTTypeTable {
    /// Each declared type's preferred filename extension (the system type table's first tag).
    public static let preferredExtensions: [String: String] = [
        "public.plain-text": "txt", "public.utf8-plain-text": "txt", "public.utf16-plain-text": "txt", "public.text": "txt",
        "public.json": "json", "public.png": "png", "public.jpeg": "jpg", "com.adobe.pdf": "pdf", "public.rtf": "rtf",
        "public.html": "html", "public.xml": "xml", "public.comma-separated-values-text": "csv",
        "public.tab-separated-values-text": "tsv", "public.swift-source": "swift", "com.netscape.javascript-source": "js",
        "com.apple.property-list": "plist", "public.yaml": "yaml", "public.log": "log", "com.compuserve.gif": "gif",
        "public.heic": "heic", "public.tiff": "tiff", "com.microsoft.bmp": "bmp", "public.svg-image": "svg",
        "org.webmproject.webp": "webp", "public.mpeg-4": "mp4", "com.apple.quicktime-movie": "mov", "public.mp3": "mp3",
        "public.mpeg-4-audio": "m4a", "com.microsoft.waveform-audio": "wav", "public.zip-archive": "zip",
        "org.gnu.gnu-zip-archive": "gz", "public.vcard": "vcf", "public.email-message": "eml", "org.idpf.epub-container": "epub",
        "com.apple.haptics.ahap": "ahap", "public.aiff-audio": "aiff", "com.apple.archive": "aar", "com.apple.protected-mpeg-4-audio": "m4p", "com.apple.applescript.text": "applescript", "com.apple.application-bundle": "app", "com.apple.application-and-system-extension": "appex", "com.apple.arobject": "arobject", "public.assembly-source": "s", "public.avi": "avi", "public.bzip2-archive": "bz2", "public.c-header": "h", "public.c-plus-plus-header": "hpp", "public.c-plus-plus-source": "cpp", "public.c-source": "c", "public.calendar-event": "ics", "public.css": "css", "com.adobe.raw-image": "dng", "com.microsoft.windows-executable": "exe", "com.ilm.openexr-image": "exr", "com.apple.framework": "framework", "public.geojson": "geojson", "public.heics": "heics", "public.heif": "heif", "com.apple.icns": "icns", "com.microsoft.ico": "ico", "com.apple.internet-location": "webloc", "com.microsoft.internet-shortcut": "url", "public.jpeg-xl": "jxl", "public.m3u-playlist": "m3u", "public.midi-audio": "mid", "public.mpeg": "mpg", "public.mpeg-2-transport-stream": "ts", "public.mpeg-2-video": "m2v", "public.objective-c-plus-plus-source": "mm", "public.objective-c-source": "m", "com.apple.applescript.script": "scpt", "com.apple.applescript.script-bundle": "scptd", "public.perl-script": "pl", "public.php-script": "php", "com.rsa.pkcs-12": "p12", "com.apple.plugin": "plugin", "public.python-script": "py", "com.apple.quicklook-generator": "qlgenerator", "com.apple.reality": "reality", "public.ruby-script": "rb", "com.apple.scenekit.scene": "scn", "public.shell-script": "sh", "com.apple.metadata-importer": "mdimporter", "com.apple.systempreference.prefpane": "prefPane", "public.tar-archive": "tar", "com.pixar.universal-scene-description": "usd", "com.pixar.universal-scene-description-mobile": "usdz", "com.apple.webarchive": "webarchive", "public.x509-certificate": "cer", "com.apple.xpc-service": "xpc",
    ]

    /// The extensions besides each type's preferred one that name it, in the order the type's tag
    /// list gives them after the preferred one.
    public static let extensionAliases: [(extension: String, identifier: String)] = [
        ("txt", "public.plain-text"), ("text", "public.plain-text"), ("jpeg", "public.jpeg"), ("jpe", "public.jpeg"),
        ("htm", "public.html"), ("tif", "public.tiff"), ("yml", "public.yaml"), ("m4v", "public.mpeg-4"),
        ("qt", "com.apple.quicktime-movie"), ("wave", "com.microsoft.waveform-audio"),
    ]

    /// The identifier of the type a filename extension names, where one is known here.
    public static func identifier(forFilenameExtension filenameExtension: String) -> String? {
        let lower = filenameExtension.lowercased()
        return extensionAliases.first(where: { $0.extension == lower })?.identifier
            ?? preferredExtensions.first(where: { $0.value == lower })?.key
    }
}
