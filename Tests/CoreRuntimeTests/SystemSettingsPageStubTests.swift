// The system settings a page can't read, and the menu bar item it has nowhere to show, are stubs
// only in a page (Sources/SwiftUIWebCore/API/SystemEnvironment.swift and App.swift): each warns
// once in the console and answers as before.
import Testing
import SwiftUI
import SwiftUIWebCore
import WebFoundation

@Suite @MainActor struct SystemSettingsPageStubTests {
    @Test func theSystemSettingsReadAsOffAndWarn() {
        let values = EnvironmentValues()
        #expect(values.accessibilityVoiceOverEnabled == false)
        #expect(_WebStub.hasWarned("EnvironmentValues.accessibilityVoiceOverEnabled"))
        #expect(values.accessibilitySwitchControlEnabled == false)
        #expect(_WebStub.hasWarned("EnvironmentValues.accessibilitySwitchControlEnabled"))
        #expect(values.accessibilityShowButtonShapes == false)
        #expect(_WebStub.hasWarned("EnvironmentValues.accessibilityShowButtonShapes"))
        #expect(values.isLuminanceReduced == false)
        #expect(_WebStub.hasWarned("EnvironmentValues.isLuminanceReduced"))
        #expect(values.isSceneCaptured == false)
        #expect(_WebStub.hasWarned("EnvironmentValues.isSceneCaptured"))
    }

    @Test func aMenuBarItemIsKeptButNotShownAndWarns() {
        let windows = MenuBarExtra._windows(of: MenuBarExtra("Tools") { Text("Refresh") })
        #expect(windows.count == 1)
        #expect(_WebStub.hasWarned("MenuBarExtra"))
    }
}
