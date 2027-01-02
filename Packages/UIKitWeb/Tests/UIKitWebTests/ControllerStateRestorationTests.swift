// Per-controller state restoration (App/ControllerStateRestoration.swift): an app with no scene
// delegate whose delegate agrees saves its identified controllers' and views' state as the page
// goes to the background, and a later launch puts it back between the launch callbacks, finding
// each controller by its restoration class or where the launch already made it.
import Testing
import UIKit
@testable import UIKitWebCore

/// A list that keeps its selection, and a scroll view that keeps its offset.
@MainActor final class RestoringListController: UIViewController {
    var selected = 0
    var heard: [String] = []
    let scroller = UIScrollView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))

    override func viewDidLoad() {
        super.viewDidLoad()
        scroller.restorationIdentifier = "scroller"
        scroller.contentSize = CGSize(width: 100, height: 1000)
        view.addSubview(scroller)
    }
    override func encodeRestorableState(with coder: NSCoder) {
        super.encodeRestorableState(with: coder)
        coder.encode(selected, forKey: "selected")
        coder.encode(CGPoint(x: 1, y: 2) as Any, forKey: "label")   // not a property list value
    }
    override func decodeRestorableState(with coder: NSCoder) {
        super.decodeRestorableState(with: coder)
        selected = coder.decodeInteger(forKey: "selected")
        heard.append("decode \(selected) \(coder.decodeObject(forKey: "label") as? String ?? "-")")
    }
    override func applicationFinishedRestoringState() { heard.append("finished") }
}

/// A detail made again by its restoration class.
@MainActor final class RestoringDetailController: UIViewController {
    var note = ""
    override func encodeRestorableState(with coder: NSCoder) { coder.encode(note, forKey: "note") }
    override func decodeRestorableState(with coder: NSCoder) { note = coder.decodeObject(forKey: "note") as? String ?? "" }
}

enum RestoringDetailMaker: UIViewControllerRestoration {
    nonisolated(unsafe) static var made: [RestoringDetailController] = []
    static func viewController(withRestorationIdentifierPath identifierComponents: [String], coder: NSCoder) -> UIViewController? {
        let detail = RestoringDetailController()
        detail.restorationIdentifier = identifierComponents.last
        detail.restorationClass = RestoringDetailMaker.self
        made.append(detail)
        return detail
    }
}

@MainActor final class RestoringAppDelegate: UIApplicationDelegate {
    init() {}
    var window: UIWindow?
    var agrees = true
    var log: [String] = []
    let list = RestoringListController()
    let detail = RestoringDetailController()

    func application(_ application: UIApplication, willFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let root = UIViewController()
        root.restorationIdentifier = "root"
        list.restorationIdentifier = "list"
        root.addChild(list)
        list.didMove(toParent: root)
        detail.restorationIdentifier = "detail"
        detail.restorationClass = RestoringDetailMaker.self
        root.addChild(detail)
        detail.didMove(toParent: root)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.rootViewController = root
        self.window = window
        return true
    }
    func application(_ application: UIApplication, shouldSaveSecureApplicationState coder: NSCoder) -> Bool { agrees }
    func application(_ application: UIApplication, shouldRestoreSecureApplicationState coder: NSCoder) -> Bool { agrees }
    func application(_ application: UIApplication, willEncodeRestorableStateWith coder: NSCoder) {
        coder.encode(3, forKey: "schema")
        log.append("willEncode")
    }
    func application(_ application: UIApplication, didDecodeRestorableStateWith coder: NSCoder) {
        log.append("didDecode \(coder.decodeInteger(forKey: "schema"))")
    }
}

@Suite @MainActor struct ControllerStateRestorationTests {
    @Test func controllersSaveTheirStateAndGetItBackAfterAReload() {
        let scene = UIKitScene.shared
        let key = UIKitScene.controllerRestorationKey
        scene.removeAllWindows()
        scene.sceneDelegateType = nil
        scene.hostIsVisible = true; scene.hostIsFocused = true
        UserDefaults.standard.removeObject(forKey: key)
        RestoringDetailMaker.made = []
        defer {
            UserDefaults.standard.removeObject(forKey: key)
            UIApplication.shared.delegate = nil
            scene.removeAllWindows()
        }
        // A first launch has nothing to restore.
        let first = RestoringAppDelegate()
        scene.launchApplication(delegate: first)
        #expect(first.list.heard.isEmpty)
        first.list.loadViewIfNeeded()
        first.list.selected = 7
        first.list.scroller.contentOffset = CGPoint(x: 0, y: 40)
        first.detail.note = "hello"
        // Hiding the page saves, as the app goes to the background.
        scene.hostIsVisible = false
        #expect(first.log == ["willEncode"])
        #expect(UserDefaults.standard.dictionary(forKey: key) != nil)
        scene.hostIsVisible = true
        // A reload: the launch finds the list where it made it, and the detail by its class.
        scene.removeAllWindows()
        let second = RestoringAppDelegate()
        scene.launchApplication(delegate: second)
        #expect(second.list.selected == 7)
        #expect(second.list.heard == ["decode 7 -", "finished"], "an archived object is left out")
        #expect(second.list.scroller.contentOffset.y == 40)
        #expect(RestoringDetailMaker.made.count == 1 && RestoringDetailMaker.made.first?.note == "hello")
        #expect(second.detail.note == "", "a restoration class makes its own controller")
        #expect(second.log == ["didDecode 3"])
    }

    @Test func nothingIsKeptOrRestoredWithoutTheDelegatesYes() {
        let scene = UIKitScene.shared
        let key = UIKitScene.controllerRestorationKey
        scene.removeAllWindows()
        scene.sceneDelegateType = nil
        scene.hostIsVisible = true; scene.hostIsFocused = true
        UserDefaults.standard.removeObject(forKey: key)
        defer {
            UserDefaults.standard.removeObject(forKey: key)
            UIApplication.shared.delegate = nil
            scene.removeAllWindows()
        }
        let app = RestoringAppDelegate()
        app.agrees = false
        scene.launchApplication(delegate: app)
        app.list.selected = 4
        scene.hostIsVisible = false
        scene.hostIsVisible = true
        #expect(UserDefaults.standard.dictionary(forKey: key) == nil)
        #expect(app.log.isEmpty)
    }
}
