// The share sheet's activities, the document picker's folders, the image picker's library and
// the general pasteboard's read are stubs only in a page (Containers/SystemSheets.swift,
// App/UIPasteboard.swift): each warns once in the console and answers as before.
import Testing
import WebFoundation
import WebGraphics
@testable import UIKitWebCore
import UIKit

@Suite @MainActor struct UIKitWebCorePageStubTests {
    final class Picks: NSObject, UIDocumentPickerDelegate, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        var urls: [URL] = []
        var cancelled = 0
        var images = 0
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { self.urls = urls }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { cancelled += 1 }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) { images += 1 }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { cancelled += 1 }
    }

    final class Stamp: UIActivity {
        override var activityType: UIActivityType? { UIActivityType("com.example.stamp") }
        override var activityTitle: String? { "Stamp" }
    }

    private func host() -> (UIKitScene, UIViewController) {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 320, height: 480), scale: 2)
        scene.shareHandler = nil
        scene.fileOpenHandler = nil
        scene.fileSaveHandler = nil
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 320, height: 480))
        return (scene, root)
    }

    private func show(_ controller: UIViewController, on root: UIViewController, in scene: UIKitScene) {
        root.present(controller, animated: false)
        _ = scene.advanceFrame(elapsed: 0.5)
        scene.layout(in: CGSize(width: 320, height: 480))
    }

    /// A 2 × 2 PNG (the smallest the image decoder's header check accepts).
    static let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0, 0, 0, 0x0D, 0x49, 0x48, 0x44, 0x52, 0, 0, 0, 2, 0, 0, 0, 2, 8, 6, 0, 0, 0, 0x72, 0xB6, 0x0D, 0x24, 0, 0, 0, 0, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82])

    @Test func theShareSheetsActivitiesAndChoiceWarn() {
        let (scene, root) = host()
        var requests = 0
        scene.shareHandler = { _ in requests += 1 }
        var completions: [(UIActivityType?, Bool)] = []
        let sheet = UIActivityViewController(activityItems: ["Hello"], applicationActivities: [Stamp()])
        sheet.excludedActivityTypes = [.print]
        sheet.completionWithItemsHandler = { type, completed, _, _ in completions.append((type, completed)) }
        show(sheet, on: root, in: scene)
        #expect(requests == 1)
        #expect(completions.count == 1 && completions[0].0 == nil && completions[0].1)
        #expect(root.presentedViewController == nil)
        #expect(_WebStub.hasWarned("UIActivityViewController(activityItems:applicationActivities:)"))
        #expect(_WebStub.hasWarned("UIActivityViewController.excludedActivityTypes"))
        #expect(_WebStub.hasWarned("UIActivityViewController.completionWithItemsHandler"))
    }

    @Test func theDocumentPickersFoldersWarn() {
        let (scene, root) = host()
        var opened: [HostFileOpenRequest] = []
        scene.fileOpenHandler = { request, completion in
            opened.append(request)
            completion([])
        }
        let picks = Picks()
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
        picker.delegate = picks
        picker.directoryURL = URL(string: "file:///tmp/")
        show(picker, on: root, in: scene)
        #expect(opened.count == 1 && opened[0].extensions.isEmpty)
        #expect(picks.cancelled == 1 && picks.urls.isEmpty)
        #expect(_WebStub.hasWarned("UIDocumentPickerViewController.directoryURL"))
        #expect(_WebStub.hasWarned("UIDocumentPickerViewController(forOpeningContentTypes:asCopy:)"))
    }

    @Test func theImagePickersLibraryWarns() {
        let (scene, root) = host()
        scene.fileOpenHandler = { _, completion in completion([HostFile(data: Self.png, name: "photo.png", mimeType: "image/png")]) }
        let picks = Picks()
        let picker = UIImagePickerController()
        picker.delegate = picks
        show(picker, on: root, in: scene)
        #expect(picks.images == 1 && root.presentedViewController == nil)
        #expect(_WebStub.hasWarned("UIImagePickerController.sourceType"))
        scene.fileOpenHandler = nil
    }

    @Test func readingTheGeneralPasteboardWarns() {
        let board = UIPasteboard.general
        let previous = board.items
        defer { board.items = previous }
        board.string = "Copied here"
        #expect(board.string == "Copied here")
        #expect(_WebStub.hasWarned("UIPasteboard.string"))
    }
}
