// Unsatisfiable constraints (Layout/LayoutEngine.swift): a required constraint that conflicts
// with the required ones before it is broken to recover, as UIKit does, and the conflict is
// logged once in UIKit's form: the smallest set of constraints that cannot hold together, the
// one broken, and the autoresizing-mask note when a view's frame is part of it. Constraints
// describe themselves the way UIKit's log writes them.
import Testing
import UIKit
@testable import UIKitWebCore

@Suite(.serialized) @MainActor struct UnsatisfiableConstraintsTests {
    private func scene() -> UIWindow {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 320, height: 300), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 300))
        window.makeKeyAndVisible()
        return window
    }

    /// Runs `body` with the log captured.
    private func capturingLog(_ body: () -> Void) -> [String] {
        var logged: [String] = []
        let previous = NSLayoutConstraint.unsatisfiableConstraintsLog
        NSLayoutConstraint.unsatisfiableConstraintsLog = { logged.append($0) }
        body()
        NSLayoutConstraint.unsatisfiableConstraintsLog = previous
        return logged
    }

    @Test func aConflictIsBrokenAndLoggedOnce() {
        let window = scene()
        let root = UIView(frame: window.bounds)
        window.addSubview(root)
        let box = UIView()
        box.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(box)
        let other = UIView()
        other.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(other)
        let narrow = box.widthAnchor.constraint(equalToConstant: 100)
        let wide = box.widthAnchor.constraint(equalToConstant: 200)
        NSLayoutConstraint.activate([
            box.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 10),
            box.topAnchor.constraint(equalTo: root.topAnchor, constant: 10),
            box.heightAnchor.constraint(equalToConstant: 20),
            narrow, wide,
            other.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            other.topAnchor.constraint(equalTo: root.topAnchor, constant: 50),
            other.widthAnchor.constraint(equalToConstant: 30),
            other.heightAnchor.constraint(equalToConstant: 30),
        ])
        var logs = capturingLog { window.layoutIfNeeded() }
        // The later constraint is the one broken; the earlier one holds.
        #expect(box.frame == CGRect(x: 10, y: 10, width: 100, height: 20))
        #expect(other.frame == CGRect(x: 0, y: 50, width: 30, height: 30))
        #expect(logs.count == 1)
        let log = logs.first ?? ""
        #expect(log.hasPrefix("[LayoutConstraints] Unable to simultaneously satisfy constraints.\n\tProbably at least one of the constraints in the following list is one you don't want. \n\tTry this: \n\t\t(1) look at each constraint"))
        // Only the two constraints in conflict are listed, then the one broken.
        #expect(log.contains("(\n    \"\(narrow)\",\n    \"\(wide)\"\n)\n\nWill attempt to recover by breaking constraint \n\(wide)\n\n"))
        #expect(!log.contains("NSAutoresizingMaskLayoutConstraints"))
        #expect(log.hasSuffix("listed in <UIKitCore/UIView.h> may also be helpful."))

        // Another pass meets the same conflict without logging it again.
        root.setNeedsLayout()
        logs = capturingLog { window.layoutIfNeeded() }
        #expect(logs.isEmpty)

        // Resolving it and making it again logs it again.
        wide.constant = 100
        logs = capturingLog { window.layoutIfNeeded() }
        #expect(logs.isEmpty && box.frame.width == 100)
        wide.constant = 150
        logs = capturingLog { window.layoutIfNeeded() }
        #expect(logs.count == 1 && box.frame.width == 100)

        // Below required, the same wish is simply outweighed.
        wide.priority = .defaultHigh
        logs = capturingLog { window.layoutIfNeeded() }
        #expect(logs.isEmpty && box.frame.width == 100)
    }

    @Test func aChainThroughOtherViewsListsEveryLink() {
        let window = scene()
        let root = UIView(frame: window.bounds)
        window.addSubview(root)
        let left = UIView(), right = UIView()
        for view in [left, right] {
            view.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(view)
        }
        let links = [
            left.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            left.widthAnchor.constraint(equalToConstant: 200),
            right.leadingAnchor.constraint(equalTo: left.trailingAnchor),
            right.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            right.widthAnchor.constraint(equalToConstant: 200),
        ]
        let vertical = [
            left.topAnchor.constraint(equalTo: root.topAnchor), left.heightAnchor.constraint(equalToConstant: 10),
            right.topAnchor.constraint(equalTo: root.topAnchor), right.heightAnchor.constraint(equalToConstant: 10),
        ]
        NSLayoutConstraint.activate(vertical + links)
        let logs = capturingLog { window.layoutIfNeeded() }
        #expect(logs.count == 1)
        let log = logs.first ?? ""
        // The links across the row and the root's own width (its frame, as it translates its
        // autoresizing mask) conflict; the vertical constraints play no part.
        for constraint in links { #expect(log.contains("\"\(constraint)\"")) }
        for constraint in vertical { #expect(!log.contains("\(constraint)")) }
        #expect(log.contains("<NSAutoresizingMaskLayoutConstraint:\(layoutAddress(root)) h=--& v=--& \(layoutItemName(root)).width == 320   (active, names: '|':\(layoutItemName(window)))>"))
        #expect(log.contains("\t(Note: If you're seeing NSAutoresizingMaskLayoutConstraints that you don't understand, refer to the documentation for the UIView property translatesAutoresizingMaskIntoConstraints) \n(\n"))
        // Each view holds its own width, so the widths join the tableau before the root's
        // constraints, and the last of those, the row's trailing edge, is the one broken.
        #expect(log.contains("Will attempt to recover by breaking constraint \n\(links[3])\n"))
        #expect(left.frame == CGRect(x: 0, y: 0, width: 200, height: 10))
        #expect(right.frame == CGRect(x: 200, y: 0, width: 200, height: 10))
    }

    @Test func aViewsFrameCanBeTheConflict() {
        let window = scene()
        let root = UIView(frame: window.bounds)
        window.addSubview(root)
        let pinned = UIView(frame: CGRect(x: 5, y: 6, width: 50, height: 40))
        pinned.autoresizingMask = [.flexibleWidth]
        root.addSubview(pinned)
        let width = pinned.widthAnchor.constraint(equalToConstant: 80)
        width.identifier = "pinned-width"
        width.isActive = true
        let logs = capturingLog { window.layoutIfNeeded() }
        #expect(logs.count == 1)
        let log = logs.first ?? ""
        #expect(log.contains("    \"<NSAutoresizingMaskLayoutConstraint:\(layoutAddress(pinned)) h=-&- v=--& \(layoutItemName(pinned)).width == 50   (active, names: '|':\(layoutItemName(root)))>\",\n"))
        #expect(log.contains("    \"<NSLayoutConstraint:\(layoutAddress(width)) 'pinned-width' \(layoutItemName(pinned)).width == 80   (active)>\"\n)"))
        #expect(pinned.frame == CGRect(x: 5, y: 6, width: 50, height: 40))
    }

    @Test func constraintsDescribeThemselvesAsUIKitLogsThem() {
        let window = scene()
        let root = UIView(frame: window.bounds)
        window.addSubview(root)
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(label)
        let half = label.widthAnchor.constraint(equalTo: root.widthAnchor, multiplier: 0.5, constant: -10)
        half.priority = .defaultHigh
        half.identifier = "half"
        #expect(half.description == "<NSLayoutConstraint:\(layoutAddress(half)) 'half' UILabel:\(layoutAddress(label)).width == 0.5*UIView:\(layoutAddress(root)).width - 10 @750   (inactive)>")
        let top = label.topAnchor.constraint(greaterThanOrEqualTo: root.safeAreaLayoutGuide.topAnchor, constant: 8)
        top.isActive = true
        #expect("\(top)" == "<NSLayoutConstraint:\(layoutAddress(top)) UILabel:\(layoutAddress(label)).top >= UILayoutGuide:\(layoutAddress(root.safeAreaLayoutGuide))'UIViewSafeAreaLayoutGuide'.top + 8   (active)>")
        #expect(root.layoutMarginsGuide.identifier == "UIViewLayoutMarginsGuide")
        let height = label.heightAnchor.constraint(lessThanOrEqualToConstant: 44.5)
        #expect(height.debugDescription == "<NSLayoutConstraint:\(layoutAddress(height)) UILabel:\(layoutAddress(label)).height <= 44.5   (inactive)>")
    }
}
