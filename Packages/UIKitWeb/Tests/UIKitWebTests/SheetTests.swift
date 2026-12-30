// Sheet detents, popovers and anchored action sheets (uk-sheets): the presentation controllers
// a presented controller gets, the medium detent's card and grabber, custom detents and corner
// radii, popovers kept as popovers (the arrow's side) or adapted to a sheet, action sheets
// anchored to a source, and the delegates' dismissal callbacks.
import Testing
import UIKit
@testable import UIKitWebCore

@Suite @MainActor struct SheetTests {
    private func window() -> (UIKitScene, UIWindow, UIViewController) {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 320, height: 500), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 500))
        let root = UIViewController()
        root.view.backgroundColor = .white
        window.rootViewController = root
        window.makeKeyAndVisible()
        scene.textEngine = try! Goldens.textEngine()
        scene.layout(in: CGSize(width: 320, height: 500))
        return (scene, window, root)
    }

    private func layout(_ scene: UIKitScene) { scene.layout(in: CGSize(width: 320, height: 500)) }

    /// The page sheet card: 20 down, to the bottom.
    private func isPageSheet(_ frame: CGRect) -> Bool { frame == CGRect(x: 0, y: 20, width: 320, height: 480) }

    @Test func presentationControllersFollowTheStyle() {
        let sheet = UIViewController()
        #expect(sheet.sheetPresentationController != nil && sheet.popoverPresentationController == nil)
        let popover = UIViewController()
        popover.modalPresentationStyle = .popover
        #expect(popover.popoverPresentationController != nil && popover.sheetPresentationController == nil)
        let full = UIViewController()
        full.modalPresentationStyle = .fullScreen
        #expect(full.presentationController == nil)
        let actions = UIAlertController(title: "T", message: nil, preferredStyle: .actionSheet)
        #expect(actions.popoverPresentationController != nil)
        #expect(UISheetPresentationController.Detent.medium() == .medium() && UISheetPresentationController.Detent.medium() != .large())
    }

    @Test func mediumDetentFloatsTheCard() {
        let (scene, window, root) = window()
        let presented = UIViewController()
        presented.view.backgroundColor = .systemGroupedBackground
        presented.sheetPresentationController?.detents = [.medium(), .large()]
        presented.sheetPresentationController?.prefersGrabberVisible = true
        root.present(presented, animated: false)
        layout(scene)
        // The card: 302.5 tall (0.63 of 480) scaled by 304/320, 8 in from three sides (uikit/sheet/medium's frames).
        let frame = presented.view.convert(presented.view.bounds, to: window)
        #expect(abs(frame.minX - 8) < 0.01 && abs(frame.minY - 204.625) < 0.01 && abs(frame.width - 304) < 0.01 && abs(frame.height - 287.375) < 0.01)
        #expect(presented.view.layer.cornerRadii?.topLeading == 38.5 && presented.view.layer.cornerRadii?.bottomTrailing == 20)
        let container = presented.presentationController?.containerView
        #expect(container?.subviews.contains { $0 is GrabberView } == true)
        // Selecting the large detent puts the page sheet back; the grabber can go.
        presented.sheetPresentationController?.animateChanges {
            presented.sheetPresentationController?.selectedDetentIdentifier = .large
            presented.sheetPresentationController?.prefersGrabberVisible = false
        }
        layout(scene)
        #expect(isPageSheet(presented.view.frame) && presented.view.transform == .identity)
        #expect(container?.subviews.contains { $0 is GrabberView } == false)
        // A custom detent takes its resolver's height; a preferred corner radius applies.
        presented.sheetPresentationController?.detents = [.custom { _ in 200 }]
        presented.sheetPresentationController?.selectedDetentIdentifier = nil
        presented.sheetPresentationController?.preferredCornerRadius = 12
        layout(scene)
        #expect(abs(presented.view.convert(presented.view.bounds, to: window).height - 200 * 0.95) < 0.01)
        #expect(presented.view.layer.cornerRadius == 12 && presented.view.layer.cornerRadii == nil)
        presented.dismiss(animated: false)
    }

    /// The medium detent's height, as measured on iOS 27.2 at these window heights (the width does
    /// not matter): a share of the room under the sheet's top.
    @Test(arguments: [(480.0, 460.0, 290.0), (500, 480, 302.5), (560, 540, 340), (568, 548, 345), (570, 550, 308), (667, 647, 362.5)])
    func mediumDetentFollowsTheWindow(window: Double, room: Double, height: Double) {
        UIKitScene.shared.configureScreen(size: CGSize(width: 320, height: window), scale: 2)
        let got = PresentationContainerView.mediumDetentHeight(room: room, window: window)
        #expect(got == CGFloat(height), "\(got)")
    }

    /// A window as short as an iPhone on its side: the sheet covers it.
    @Test func aShortWindowIsCovered() {
        let (scene, _, root) = window()
        let presented = UIViewController()
        presented.sheetPresentationController?.detents = [.medium()]
        root.present(presented, animated: false)
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect(presented.view.frame == CGRect(x: 0, y: 0, width: 320, height: 400) && presented.view.transform == .identity, "\(presented.view.frame)")
        presented.dismiss(animated: false)
    }

    /// Behind an alert, a sheet or a popover the tint goes grey, and comes back; a view set to
    /// the normal mode keeps its colour, and what is presented is not dimmed.
    @Test func thePresentersTintDims() {
        let (scene, _, root) = window()
        let button = UIButton(type: .system), kept = UIView()
        root.view.addSubview(button)
        root.view.addSubview(kept)
        kept.tintAdjustmentMode = .normal
        #expect(button.tintAdjustmentMode == .normal && button.tintColor == .systemBlue)
        let sheet = UIViewController()
        root.present(sheet, animated: false)
        layout(scene)
        let blue = UIColor.systemBlue.rgba(for: .light), dimmed = button.tintColor.rgba(for: .light)
        #expect(button.tintAdjustmentMode == .dimmed && dimmed.red == dimmed.green && dimmed.green == dimmed.blue && dimmed.alpha == blue.alpha * 0.8)
        #expect(kept.tintColor == .systemBlue && sheet.view.tintColor == .systemBlue)
        sheet.dismiss(animated: false)
        #expect(button.tintColor == .systemBlue)
        let full = UIViewController()
        full.modalPresentationStyle = .fullScreen
        root.present(full, animated: false)
        layout(scene)
        #expect(button.tintColor == .systemBlue)
        full.dismiss(animated: false)
    }

    /// A sheet at a detent slides in to its scaled frame, not past it.
    @Test func anAnimatedDetentSettlesScaled() {
        let (scene, window, root) = window()
        let presented = UIViewController()
        presented.sheetPresentationController?.detents = [.medium()]
        root.present(presented, animated: true)
        layout(scene)
        _ = scene.advanceFrame(elapsed: 0.6)
        let frame = presented.view.convert(presented.view.bounds, to: window)
        #expect(abs(frame.minX - 8) < 0.01 && abs(frame.width - 304) < 0.01, "\(frame)")
        presented.dismiss(animated: false)
    }

    /// On a floating sheet and in the dark the system backgrounds are steps on what is under
    /// them; an app's own colours stay.
    @Test func systemBackgroundsFollowTheirGround() throws {
        func fills(_ style: UIUserInterfaceStyle, _ detent: UISheetPresentationController.Detent, _ colour: UIColor?, inside: UIColor) -> [RGBA] {
            let (scene, window, root) = window()
            window.overrideUserInterfaceStyle = style
            let presented = UIViewController()
            presented.view.backgroundColor = colour
            let child = UIView(frame: CGRect(x: 10, y: 10, width: 50, height: 50))
            child.backgroundColor = inside
            presented.view.addSubview(child)
            presented.sheetPresentationController?.detents = [detent]
            root.present(presented, animated: false)
            layout(scene)
            var own: [RGBA] = []
            for command in scene.render(scale: 2, background: false).commands {
                switch command {
                case .fillPath(let path, let color, _) where path.boundingRect.width == 320 && path.boundingRect.height < 500: own.append(color)
                case .fillRect(let rect, let color) where rect.width == 50: own.append(color)
                default: break
                }
            }
            presented.dismiss(animated: false)
            return own
        }
        func grey(_ c: RGBA?) -> Int { Int(((c?.red ?? -1) * 255).rounded()) }
        let white = fills(.light, .medium(), .systemGroupedBackground, inside: .secondarySystemBackground)
        #expect(grey(white.first) == 255 && white.last?.alpha == 0.059, "\(white)")
        let dark = fills(.dark, .medium(), .systemBackground, inside: .systemGray6)
        #expect(grey(dark.first) == 63 && dark.last == UIColor.systemGray6.rgba(for: .dark), "\(dark)")
        #expect(grey(fills(.dark, .medium(), nil, inside: .red).first) == 32)
        let full = fills(.dark, .large(), .systemBackground, inside: .secondarySystemGroupedBackground)
        #expect(full.first == RGBA(r: 28, g: 28, b: 30) && full.last == RGBA(r: 44, g: 44, b: 46), "\(full)")
        let own = fills(.light, .medium(), .red, inside: .red)
        #expect(own.first == UIColor.red.rgba(for: .light))
    }

    final class Keeper: NSObject, UIPopoverPresentationControllerDelegate {
        var dismissed = 0
        var vetoes = false
        func adaptivePresentationStyle(for controller: UIPresentationController, traitCollection: UITraitCollection) -> UIModalPresentationStyle { .none }
        func presentationControllerShouldDismiss(_ presentationController: UIPresentationController) -> Bool { !vetoes }
        func presentationControllerDidDismiss(_ presentationController: UIPresentationController) { dismissed += 1 }
    }

    @Test func popoversStayOrAdapt() {
        let (scene, _, root) = window()
        let source = UIButton(type: .system)
        source.frame = CGRect(x: 110, y: 300, width: 100, height: 44)
        root.view.addSubview(source)
        let popover = UIViewController()
        popover.view.backgroundColor = .white
        popover.preferredContentSize = CGSize(width: 240, height: 120)
        popover.modalPresentationStyle = .popover
        let keeper = Keeper()
        popover.popoverPresentationController?.sourceView = source
        popover.popoverPresentationController?.delegate = keeper
        root.present(popover, animated: false)
        layout(scene)
        // The card centred on the source, 13 above it, the arrow outside its frame (uikit/popover/basic).
        #expect(popover.view.frame == CGRect(x: 40, y: 167, width: 240, height: 120))
        #expect(popover.popoverPresentationController?.arrowDirection == .down)
        #expect(popover.view.superview?.subviews.first { $0 is PopoverArrowView }?.frame == CGRect(x: 148, y: 287, width: 24, height: 13))
        // A tap outside dismisses unless the delegate vetoes; it hears of the dismissal.
        keeper.vetoes = true
        scene.pointerDown(at: CGPoint(x: 20, y: 20), type: .touch, time: 0); scene.pointerUp(at: CGPoint(x: 20, y: 20), time: 0.1)
        #expect(root.presentedViewController === popover && keeper.dismissed == 0)
        keeper.vetoes = false
        scene.pointerDown(at: CGPoint(x: 20, y: 20), type: .touch, time: 1); scene.pointerUp(at: CGPoint(x: 20, y: 20), time: 1.1)
        _ = scene.advanceFrame(elapsed: 0.6)
        #expect(root.presentedViewController == nil && keeper.dismissed == 1)
        // No room above a source near the top: the arrow points up from under it.
        source.frame.origin.y = 20
        let below = UIViewController()
        below.preferredContentSize = CGSize(width: 240, height: 120)
        below.modalPresentationStyle = .popover
        below.popoverPresentationController?.sourceView = source
        below.popoverPresentationController?.delegate = keeper
        root.present(below, animated: false)
        layout(scene)
        #expect(below.view.frame == CGRect(x: 40, y: 77, width: 240, height: 120) && below.popoverPresentationController?.arrowDirection == .up)
        below.dismiss(animated: false)
        // Without a delegate the popover adapts to the page sheet (uikit/popover/adapted).
        let adapted = UIViewController()
        adapted.modalPresentationStyle = .popover
        adapted.popoverPresentationController?.sourceView = source
        root.present(adapted, animated: false)
        layout(scene)
        #expect(isPageSheet(adapted.view.frame))
        adapted.dismiss(animated: false)
    }

    @Test func actionSheetsAnchorToTheirSource() {
        let (scene, _, root) = window()
        let source = UIButton(type: .system)
        source.frame = CGRect(x: 110, y: 300, width: 100, height: 44)
        root.view.addSubview(source)
        let sheet = UIAlertController(title: "Share", message: nil, preferredStyle: .actionSheet)
        var tapped: [String] = []
        sheet.addAction(UIAlertAction(title: "Copy Link", style: .default) { tapped.append($0.title ?? "") })
        sheet.addAction(UIAlertAction(title: "Save Image", style: .default))
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        sheet.popoverPresentationController?.sourceView = source
        root.present(sheet, animated: false)
        layout(scene)
        // A 240 pt card above the source with the arrow below its frame; no cancel action.
        #expect(sheet.isAnchored)
        #expect(sheet.view.frame == CGRect(x: 40, y: 102.5, width: 240, height: 184.5))
        #expect(sheet.orderedActions.map(\.title) == ["Copy Link", "Save Image"])
        let buttons = sheet.view.subviews.compactMap { $0 as? AlertActionButton }
        #expect(buttons.map(\.frame) == [CGRect(x: 16, y: 64.5, width: 208, height: 48), CGRect(x: 16, y: 120.5, width: 208, height: 48)])
        // Tapping an action runs it; tapping outside dismisses.
        scene.pointerDown(at: CGPoint(x: 160, y: 190), type: .touch, time: 0); scene.pointerUp(at: CGPoint(x: 160, y: 190), time: 0.1)
        _ = scene.advanceFrame(elapsed: 0.6)
        #expect(tapped == ["Copy Link"] && root.presentedViewController == nil)
    }

    @Test func actionSheetsAnchorToABarButtonItem() throws {
        let (scene, _, root) = window()
        let share = UIBarButtonItem(barButtonSystemItem: .action)
        let tool = UIView(frame: CGRect(x: 0, y: 0, width: 30, height: 20))
        let custom = UIBarButtonItem(customView: tool)
        let toolbar = UIToolbar(frame: CGRect(x: 0, y: 452, width: 320, height: 48))
        toolbar.items = [custom, .flexibleSpace(), share]
        root.view.addSubview(toolbar)
        layout(scene)
        let platter = try #require(toolbar.firstDescendant { ($0 as? BarPlatterButton)?.item === share })
        let item = platter.convert(platter.bounds, to: nil)

        // The card sits above the item with the arrow pointing down at it, kept 10 in from the edge.
        let sheet = UIAlertController(title: "Share", message: nil, preferredStyle: .actionSheet)
        sheet.addAction(UIAlertAction(title: "Copy Link", style: .default))
        sheet.addAction(UIAlertAction(title: "Cancel", style: .cancel))
        sheet.popoverPresentationController?.barButtonItem = share
        root.present(sheet, animated: false)
        layout(scene)
        #expect(sheet.isAnchored)
        #expect(sheet.popoverPresentationController?.arrowDirection == .down)
        #expect(sheet.view.frame.width == 240)
        #expect(sheet.view.frame.maxY + PresentationContainerView.popoverArrowSize.height == item.minY)
        #expect(sheet.view.frame.maxX == min((item.midX + 120).rounded(), 310))
        sheet.dismiss(animated: false)
        layout(scene)

        // An item with a custom view points at that view.
        let other = UIAlertController(title: nil, message: "Pick", preferredStyle: .actionSheet)
        other.addAction(UIAlertAction(title: "One", style: .default))
        other.popoverPresentationController?.barButtonItem = custom
        root.present(other, animated: false)
        layout(scene)
        let view = tool.convert(tool.bounds, to: nil)
        #expect(other.popoverPresentationController?.arrowDirection == .down)
        #expect(other.view.frame.maxY + PresentationContainerView.popoverArrowSize.height == view.minY)
        #expect(other.view.frame.minX == 10)
    }
}
