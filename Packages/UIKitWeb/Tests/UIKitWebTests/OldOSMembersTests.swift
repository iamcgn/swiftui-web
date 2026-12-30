// UIKit members OldOS calls: a bundled font's family and PostScript names, a colour's grey
// level, the spell checker, a text input's selection rectangles, resizable images and the
// layer properties a 3D flip sets, the text editing notifications its keyboard observes, and a
// horizontally flipped image.
import Testing
import UIKit
@testable import UIKitWebCore
#if !canImport(CoreGraphics) || os(WASI)
import WebGraphics
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
#endif

@Suite @MainActor struct OldOSMembersTests {
    @Test func bundledFontNames() {
        UIKitScene.shared.assetCatalog = AssetCatalog(fonts: ["Abel-Regular": FontResource(postScriptName: "Abel-Regular", family: "Abel", file: "Fonts/Abel-Regular.ttf",
                                                                                           unitsPerEm: 1000, ascender: 979.5, descender: -294.9, lineGap: 0, capHeight: 700.2)])
        let abel = UIFont(name: "Abel", size: 13)
        #expect(abel?.familyName == "Abel" && abel?.fontName == "Abel-Regular")
        UIKitScene.shared.assetCatalog = .empty
        #expect(UIFont(name: "Courier", size: 12)?.familyName == "Courier" && UIFont(name: "Courier", size: 12)?.fontName == "Courier")
        #expect(UIFont.systemFont(ofSize: 12).familyName == ".AppleSystemUIFont")
    }

    @Test func greyLevel() {
        var white: CGFloat = -1, alpha: CGFloat = -1
        #expect(UIColor(red: 1, green: 1, blue: 1, alpha: 0.5).getWhite(&white, alpha: &alpha))
        #expect(abs(white - 1) < 0.0001 && alpha == 0.5)
        #expect(UIColor.black.getWhite(&white, alpha: nil) && white == 0)
    }

    @Test func spellCheckerFindsNothing() {
        let checker = UITextChecker()
        let range = checker.rangeOfMisspelledWord(in: "helo wrld", range: NSRange(location: 0, length: 9), startingAt: 0, wrap: false, language: "en_US")
        #expect(range.location == NSNotFound)
        #expect(checker.guesses(forWordRange: NSRange(location: 0, length: 4), in: "helo", language: "en_US") == [])
        UITextChecker.learnWord("OldOS")
        #expect(UITextChecker.hasLearnedWord("OldOS"))
        UITextChecker.unlearnWord("OldOS")
        #expect(!UITextChecker.hasLearnedWord("OldOS"))
    }

    @Test func resizableImagesAndFlipLayers() {
        let image = UIImage(drawing: UIImageDrawing(commands: [], size: CGSize(width: 10, height: 4), scale: 2))
        // A resizable copy of the same picture, keeping its caps (ImageTests draws it in parts).
        let resizable = image.resizableImage(withCapInsets: UIEdgeInsets(top: 0, left: 4, bottom: 0, right: 4), resizingMode: .stretch)
        #expect(resizable.size == image.size && resizable.drawing === image.drawing)
        #expect(resizable.capInsets == UIEdgeInsets(top: 0, left: 4, bottom: 0, right: 4) && resizable.resizingMode == .stretch)
        let layer = CALayer()
        #expect(layer.isDoubleSided)
        layer.isDoubleSided = false
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / 500
        layer.sublayerTransform = perspective
        #expect(!layer.isDoubleSided && layer.sublayerTransform.m34 == -1 / 500)
        // A new screen reads as the main screen does now, whatever scale the host gave it.
        let screen = UIScreen()
        #expect(screen.scale == UIScreen.main.scale && screen.bounds == UIScreen.main.bounds && screen !== UIScreen.main)
    }

    @Test func textInputsPostTheirEditingNotifications() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        let field = UITextField(frame: CGRect(x: 10, y: 10, width: 200, height: 30))
        let editor = UITextView(frame: CGRect(x: 10, y: 60, width: 200, height: 100))
        root.view.addSubview(field)
        root.view.addSubview(editor)
        nonisolated(unsafe) var seen: [Notification.Name] = []
        let names = [UITextField.textDidBeginEditingNotification, UITextField.textDidChangeNotification, UITextField.textDidEndEditingNotification,
                     UITextView.textDidBeginEditingNotification, UITextView.textDidChangeNotification, UITextView.textDidEndEditingNotification]
        let tokens = names.flatMap { name in
            [field, editor].map { input in
                NotificationCenter.default.addObserver(forName: name, object: input, queue: nil) { seen.append($0.name) }
            }
        }
        defer { for token in tokens { NotificationCenter.default.removeObserver(token) } }
        #expect(field.becomeFirstResponder())
        field.insertText("a")
        #expect(field.resignFirstResponder())
        #expect(seen == [UITextField.textDidBeginEditingNotification, UITextField.textDidChangeNotification, UITextField.textDidEndEditingNotification])
        seen = []
        #expect(editor.becomeFirstResponder())
        editor.insertText("b")
        #expect(editor.resignFirstResponder())
        #expect(seen == [UITextView.textDidBeginEditingNotification, UITextView.textDidChangeNotification, UITextView.textDidEndEditingNotification])
        #expect(UITextField.textDidChangeNotification.rawValue == "UITextFieldTextDidChangeNotification")
    }

    @Test func aFlippedImageMirrorsItsOrientation() {
        let image = UIImage(drawing: UIImageDrawing(commands: [], size: CGSize(width: 10, height: 4), scale: 2))
        let flipped = image.withHorizontallyFlippedOrientation()
        #expect(flipped.imageOrientation == .upMirrored && flipped.size == image.size)
        #expect(flipped.withHorizontallyFlippedOrientation().imageOrientation == .up)
        #expect(!flipped.drawsTheSame(as: image))
    }

    /// Where `commands` paint their filled rectangles, through their saves and transforms.
    private func filledRects(_ commands: [DisplayCommand]) -> [CGRect] {
        var transform = CGAffineTransform.identity, saved: [CGAffineTransform] = [], rects: [CGRect] = []
        for command in commands {
            switch command {
            case .save: saved.append(transform)
            case .restore: transform = saved.popLast() ?? .identity
            case .concat(let t): transform = t.concatenating(transform)
            case .fillRect(let rect, _): rects.append(rect.applying(transform))
            default: break
            }
        }
        return rects
    }

    @Test func aFlippedImagePaintsMirrored() {
        // A red bar at the left edge of an upright 10 × 4 image, painted at (20, 30).
        let bar = UIImage(drawing: UIImageDrawing(commands: [.fillRect(CGRect(x: 0, y: 0, width: 2, height: 4), RGBA(red: 1, green: 0, blue: 0))],
                                                  size: CGSize(width: 10, height: 4), scale: 2))
        let rect = CGRect(x: 20, y: 30, width: 10, height: 4)
        func painted(_ image: UIImage) -> [CGRect] {
            var list = DisplayList()
            UIImageView.paint(image, in: rect, tint: nil, scale: 2, style: .light, into: &list)
            return filledRects(list.commands)
        }
        #expect(painted(bar) == [CGRect(x: 20, y: 30, width: 2, height: 4)])
        #expect(painted(bar.withHorizontallyFlippedOrientation()) == [CGRect(x: 28, y: 30, width: 2, height: 4)])   // the bar moves right
        #expect(painted(bar.withHorizontallyFlippedOrientation().withHorizontallyFlippedOrientation()) == [CGRect(x: 20, y: 30, width: 2, height: 4)])
        // A copy keeps the mirror, and SwiftUI's drawing of the image is mirrored too.
        #expect(painted(bar.withHorizontallyFlippedOrientation().withRenderingMode(.alwaysOriginal)) == [CGRect(x: 28, y: 30, width: 2, height: 4)])
        let drawing = bar.withHorizontallyFlippedOrientation()._mirroredDrawing
        #expect(drawing.map { filledRects($0.commands) } == [CGRect(x: 8, y: 0, width: 2, height: 4)])
        #expect(bar._mirroredDrawing == nil)
    }

    #if !canImport(CoreGraphics) || os(WASI)
    @Test func aQuarterTurnedImageFlipsToItsMirroredOrientation() throws {
        // As Apple documents, `.left` becomes `.leftMirrored`: the same pixels mirrored and
        // turned, which shows the picture upside down.
        let pixels = try #require(CGDataProvider(data: Data([255, 0, 0, 255, 0, 0, 255, 255])))
        let wide = try #require(CGImage(width: 2, height: 1, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 8,
                                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(alphaInfo: .premultipliedLast),
                                        provider: pixels, decode: nil, shouldInterpolate: true, intent: .defaultIntent))
        let turned = UIImage(cgImage: wide, scale: 1, orientation: .left)
        let flipped = turned.withHorizontallyFlippedOrientation()
        #expect(flipped.imageOrientation == .leftMirrored && flipped.size == CGSize(width: 1, height: 2) && flipped.cgImage === wide)
        #expect(flipped._shownMirror == .topToBottom && flipped.withHorizontallyFlippedOrientation()._shownMirror == nil)
        #expect(UIImage(cgImage: wide).withHorizontallyFlippedOrientation()._shownMirror == .leftToRight)
    }
    #endif
}
