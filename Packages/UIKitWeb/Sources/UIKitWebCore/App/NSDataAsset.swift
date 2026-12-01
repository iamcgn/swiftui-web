import WebFoundation   // Foundation itself off wasm, the stand-ins on it (decision 0017)
import WebGraphics
// NSDataAsset (Dime's What's New notes): a data set of the app's asset catalog. `scripts/assets.py`
// carries each set's bytes in the manifest, so they are there at once, as on iOS, from any
// context (Dime reads its notes in a static initializer).

/// The name of a data set in an asset catalog.
public typealias NSDataAssetName = String

/// An object from a data set type stored in an asset catalog.
open class NSDataAsset: UIObjectBase, @unchecked Sendable {
    public typealias Name = NSDataAssetName

    /// The data set's name in the catalog.
    public let name: NSDataAsset.Name
    /// The data set's bytes.
    public let data: Data
    /// The uniform type identifier of the data (`public.data` when the set names none).
    public let typeIdentifier: String

    /// The data set of the app's catalog by name; nil when the catalog has no such set.
    public convenience init?(name: NSDataAsset.Name) {
        self.init(name: name, bundle: .main)
    }

    /// The data set by name: the page has one bundle, the app's, so every bundle reads its catalog.
    /// The file for the page's idiom (`iphone` narrower than 500 points, else `ipad`) is taken
    /// before the universal one.
    public init?(name: NSDataAsset.Name, bundle: Bundle) {
        guard let variant = UIKitScene._catalog.data(named: name, idiom: UIKitScene._catalogIdiom), let bytes = Data(base64Encoded: variant.base64) else { return nil }
        self.name = name
        data = bytes
        typeIdentifier = variant.typeIdentifier ?? "public.data"
        super.init()
    }
}

#if canImport(ObjectiveC)
/// A data asset does not change, so a copy is the asset itself.
extension NSDataAsset: NSCopying {
    public func copy(with zone: NSZone? = nil) -> Any { self }
}
#endif
