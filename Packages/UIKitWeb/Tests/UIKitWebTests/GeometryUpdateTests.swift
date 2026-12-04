// A window scene's geometry request (App/UIScene.swift), as EhPanda's reader asks for portrait
// with `requestGeometryUpdate(.iOS(interfaceOrientations:))`: a page cannot turn its own window,
// so the request is declined through the error handler, as an iPhone declines an orientation it
// doesn't support, and nothing else changes.
import Testing
import UIKit
@testable import UIKitWebCore

@Suite @MainActor struct GeometryUpdateTests {
    @Test func aGeometryRequestIsDeclinedAsUnsupported() {
        let scene = UIWindowScene(session: UISceneSession())
        let before = scene.interfaceOrientation
        var errors: [any Error] = []
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait)) { errors.append($0) }
        #expect(errors.count == 1)
        #expect((errors.first as? UISceneError)?.code == .geometryRequestUnsupported)
        #expect(scene.interfaceOrientation == before)
        // Without an error handler the request is just declined.
        scene.requestGeometryUpdate(.iOS(interfaceOrientations: [.portrait, .portraitUpsideDown]))
        #expect(scene.interfaceOrientation == before)
    }

    @Test func iOSPreferencesKeepTheirOrientations() {
        let preferences = UIWindowScene.GeometryPreferences.iOS(interfaceOrientations: .landscape)
        #expect(preferences.interfaceOrientations == .landscape)
        #expect(UIWindowScene.GeometryPreferences.iOS().interfaceOrientations == .all)
    }
}
