// Storyboards (App/UIStoryboard.swift): not read yet, so a scene asked for by identifier is an
// empty controller with one console warning per storyboard, and the app keeps running.
import Testing
import UIKit
import WebFoundation

@Suite @MainActor struct StoryboardWarningTests {
    /// A scene asked for by identifier comes back as an empty controller, and the storyboard
    /// warns once, where UIKit would stop the app; a creator still makes its own class.
    @Test func aStoryboardSceneIsEmptyAndWarnsOnce() {
        final class Detail: UIViewController {}
        var lines: [String] = []
        let saved = _WebStub.log
        _WebStub.log = { lines.append($0) }
        defer { _WebStub.log = saved }
        let storyboard = UIStoryboard(name: "Onboarding", bundle: nil)
        let scene = storyboard.instantiateViewController(withIdentifier: "Welcome")
        #expect(type(of: scene) == UIViewController.self)
        let detail = storyboard.instantiateViewController(identifier: "Detail") { coder in Detail(coder: coder) }
        #expect(type(of: detail) == Detail.self)
        #expect(lines.count == 1 && lines[0].contains("'Onboarding'"), "\(lines)")
    }
}
