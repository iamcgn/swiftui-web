// Dime's tab-bar probe (#532): the iOS 27.1 vertical bar edge trait reads `.unspecified` in a
// browser, a merged collection keeps a set edge, and a probe view registered for the traits
// that affect the edge hears the window's size classes change.
import Testing
import UIKit
@testable import UIKitWebCore

@MainActor private final class EdgeProbe: UIView {
    var edges: [Bool] = []
    override init(frame: CGRect) {
        super.init(frame: frame)
        if #available(iOS 27.1, *) {
            registerForTraitChanges(UITraitCollection.systemTraitsAffectingVerticalBarEdge) { (view: EdgeProbe, _: UITraitCollection) in
                view.edges.append(Self.isVertical(view.traitCollection))
            }
        }
    }
    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    static func isVertical(_ traits: UITraitCollection) -> Bool {
        guard #available(iOS 27.1, *) else { return false }
        switch traits.verticalBarEdge {
        case .leading, .trailing: return true
        case .unspecified: return false
        @unknown default: return false
        }
    }
}

@Suite(.serialized) @MainActor struct VerticalBarEdgeTests {
    @Test func theEdgeIsUnspecifiedInABrowserAndMergesWhenSet() {
        #expect(UITraitCollection().verticalBarEdge == .unspecified)
        var side = UITraitCollection()
        side.verticalBarEdge = .trailing
        #expect(UITraitCollection(traitsFrom: [side, UITraitCollection(userInterfaceStyle: .dark)]).verticalBarEdge == .trailing)
        #expect(UITraitCollection(traitsFrom: [side, UITraitCollection()]).verticalBarEdge == .trailing)
        #expect(UITraitCollection.systemTraitsAffectingVerticalBarEdge.count == 3)
    }

    @Test func aProbeHearsTheTraitsThatMoveTheEdge() {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 320, height: 480), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let root = UIViewController()
        window.rootViewController = root
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 320, height: 480))
        let probe = EdgeProbe(frame: .zero)
        root.view.addSubview(probe)
        // A shorter host turns the vertical size class compact: the probe re-reads the edge.
        scene.layout(in: CGSize(width: 320, height: 380))
        #expect(probe.edges == [false])
        // A style change does not affect the edge, so the probe stays quiet.
        window.overrideUserInterfaceStyle = .dark
        #expect(probe.edges == [false])
        window.overrideUserInterfaceStyle = .unspecified
        scene.layout(in: CGSize(width: 320, height: 480))
        #expect(probe.edges == [false, false])
        #expect(!EdgeProbe.isVertical(probe.traitCollection))
    }
}
