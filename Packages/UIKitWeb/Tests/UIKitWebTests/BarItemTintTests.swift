// A bar button item's own tint (Containers/BarItems.swift, UINavigationController.swift's
// BarPlatterButton): a done item's capsule fills with it and a plain item's title and symbol
// take it; without one a done item follows its toolbar's tint, even after it changes.
import Testing
import UIKit
import WebGraphics
@testable import UIKitWebCore

@Suite @MainActor struct BarItemTintTests {
    private func setUp(_ toolbar: UIToolbar) -> UIKitScene {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 320, height: 200), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        window.makeKeyAndVisible()
        toolbar.frame = CGRect(x: 0, y: 100, width: 320, height: 48)
        window.addSubview(toolbar)
        scene.layout(in: CGSize(width: 320, height: 200))
        return scene
    }

    /// The colours of the capsules filled (the done items').
    private func capsules(_ scene: UIKitScene) -> [RGBA] {
        scene.render(scale: 2, background: false).commands.compactMap {
            if case .fillRRect(_, _, let color) = $0, color.alpha == 1 { return color }
            return nil
        }
    }

    @Test func aDoneItemFillsWithItsOwnTintElseTheToolbars() {
        let toolbar = UIToolbar()
        let save = UIBarButtonItem(title: "Save", style: .done, target: nil, action: nil)
        toolbar.items = [save]
        let scene = setUp(toolbar)
        toolbar.tintColor = .systemGreen
        #expect(capsules(scene).contains(UIColor.systemGreen.rgba(for: .light)))
        // The item's own tint wins.
        save.tintColor = .systemRed
        scene.layout(in: CGSize(width: 320, height: 200))
        #expect(capsules(scene).contains(UIColor.systemRed.rgba(for: .light)))
        #expect(!capsules(scene).contains(UIColor.systemGreen.rgba(for: .light)))
    }

    @Test func aPlainItemsTitleTakesItsTint() {
        let toolbar = UIToolbar()
        let edit = UIBarButtonItem(title: "Edit", style: .plain, target: nil, action: nil)
        edit.tintColor = .systemOrange
        toolbar.items = [edit]
        _ = setUp(toolbar)
        let labels = toolbar.subviews.flatMap(\.subviews).compactMap { $0 as? UILabel }
        #expect(labels.contains { $0.text == "Edit" && $0.textColor?.rgba(for: .light) == UIColor.systemOrange.rgba(for: .light) })
    }
}
