// Dime's UIKit (objc --ios sweep): its What's New notes come from a data set read through
// NSDataAsset in a static initializer, and its emoji field ends the floating cursor as it is made.
import Testing
import Foundation
import WebGraphics
import WebGraphicsHeadless
@testable import UIKitWebCore
import UIKit

@Suite(.serialized) @MainActor struct DataAssetTests {
    /// The manifest `scripts/assets.py` writes for a catalog with a JSON data set and a per-idiom one.
    static let manifest = """
    {"version": 1, "images": {}, "colors": {}, "fonts": {},
     "data": {"WhatsNew": {"variants": [{"idiom": "universal", "base64": "W3siaWQiOiJhIn1d", "typeIdentifier": "public.json"}]},
              "Model": {"variants": [{"idiom": "universal", "base64": "QU5Z"}, {"idiom": "iphone", "base64": "UEhPTkU="}, {"idiom": "ipad", "base64": "UEFE"}]},
              "Shared": {"variants": [{"idiom": "universal", "base64": "QU5Z"}]}}}
    """

    /// Dime's reader: a static, nonisolated initializer.
    enum Notes {
        struct Note: Decodable { let id: String }
        static func load() -> [Note] {
            guard let data = NSDataAsset(name: "WhatsNew")?.data,
                  let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
            return rows.compactMap { row in
                guard let bytes = try? JSONSerialization.data(withJSONObject: row) else { return nil }
                return try? JSONDecoder().decode(Note.self, from: bytes)
            }
        }
    }

    @Test func aDataSetReadsByName() throws {
        let catalog = try AssetCatalog(manifestData: Data(Self.manifest.utf8))
        UIKitScene.shared.assetCatalog = catalog
        defer { UIKitScene.shared.assetCatalog = .empty }
        let asset = try #require(NSDataAsset(name: "WhatsNew"))
        #expect(asset.name == "WhatsNew" && asset.typeIdentifier == "public.json")
        #expect(String(decoding: asset.data, as: UTF8.self) == #"[{"id":"a"}]"#)
        #expect(Notes.load().map(\.id) == ["a"])
        // A set without a type reads as plain data. The idioms are Xcode's (`iphone`, `ipad`), as
        // scripts/assets.py copies them from Contents.json: a phone-sized page takes the iPhone
        // file and a wider one the iPad file, each before the universal one (#540).
        UIKitScene.applySizeClasses(for: CGSize(width: 390, height: 844))
        let phone = try #require(NSDataAsset(name: "Model", bundle: .main))
        #expect(phone.typeIdentifier == "public.data" && String(decoding: phone.data, as: UTF8.self) == "PHONE")
        UIKitScene.applySizeClasses(for: CGSize(width: 1024, height: 768))
        #expect(NSDataAsset(name: "Model").map { String(decoding: $0.data, as: UTF8.self) } == "PAD")
        #expect(NSDataAsset(name: "Shared").map { String(decoding: $0.data, as: UTF8.self) } == "ANY")
        UIKitScene.applySizeClasses(for: CGSize(width: 320, height: 480))
        #expect(catalog.data(named: "Model")?.base64 == "UEhPTkU=" && catalog.data(named: "Model", idiom: "ipad")?.base64 == "UEFE")
        #expect(catalog.data(named: "Model", idiom: "mac")?.base64 == "QU5Z")
        #expect(NSDataAsset(name: "Missing") == nil)
    }

    @Test func withoutACatalogThereIsNoAsset() {
        UIKitScene.shared.assetCatalog = .empty
        #expect(NSDataAsset(name: "WhatsNew") == nil)
    }

    final class EmojiField: UITextField {
        override func caretRect(for _: UITextPosition) -> CGRect { .zero }
    }

    @Test func theFloatingCursorMovesTheCaretAndEnds() {
        let field = EmojiField(frame: CGRect(x: 0, y: 0, width: 200, height: 34))
        field.text = "Hello"
        field.selectedTextRange = field.textRange(from: field.beginningOfDocument, to: field.beginningOfDocument)
        // Dime ends a floating cursor it never began: nothing changes.
        field.endFloatingCursor()
        #expect(field.selectedTextRange?.start.offset == 0)
        field.beginFloatingCursor(at: CGPoint(x: 150, y: 17))
        field.updateFloatingCursor(at: CGPoint(x: 190, y: 17))
        field.endFloatingCursor()
        let caret = field.selectedTextRange
        #expect(caret?.isEmpty == true && caret?.start.offset == field.closestPosition(to: CGPoint(x: 190, y: 17))?.offset)
    }
}
