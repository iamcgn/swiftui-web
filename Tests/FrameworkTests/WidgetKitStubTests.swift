// WidgetKit's widget and control centers are stubs only (Sources/WidgetKit/WidgetKit.swift): each
// call warns once in the console that it is one and answers as before, as no page or desktop app
// has a home screen, Lock Screen or Control Center.
import Testing
import WidgetKit
import WebFoundation

/// What a completion handler got.
private final class WidgetStubBox<Value>: @unchecked Sendable {
    var value: Value?
}

@Suite(.serialized) struct WidgetKitStubTests {
    @Test func theWidgetCenterWarnsThatItIsAStub() async throws {
        let center = WidgetCenter.shared
        center.reloadAllTimelines()
        #expect(_WebStub.hasWarned("WidgetCenter.reloadAllTimelines()"))
        center.reloadTimelines(ofKind: "Counter")
        #expect(_WebStub.hasWarned("WidgetCenter.reloadTimelines(ofKind:)"))

        let configured = WidgetStubBox<[WidgetInfo]>()
        center.getCurrentConfigurations { result in
            if case .success(let widgets) = result { configured.value = widgets }
        }
        #expect(configured.value == [])
        #expect(_WebStub.hasWarned("WidgetCenter.getCurrentConfigurations(_:)"))
        #expect(try await center.currentConfigurations().isEmpty)
        #expect(_WebStub.hasWarned("WidgetCenter.currentConfigurations()"))

        center.invalidateConfigurationRecommendations()
        #expect(_WebStub.hasWarned("WidgetCenter.invalidateConfigurationRecommendations()"))
        center.invalidateRelevance(ofKind: "Counter")
        #expect(_WebStub.hasWarned("WidgetCenter.invalidateRelevance(ofKind:)"))
        #expect(center.currentPushInfo == nil)
        #expect(_WebStub.hasWarned("WidgetCenter.currentPushInfo"))
        #expect(_WebStub.hasWarned("WidgetCenter.reloadAllTimelines()"))
    }

    @Test func theControlCenterWarnsThatItIsAStub() async throws {
        let center = ControlCenter.shared
        center.reloadAllControls()
        #expect(_WebStub.hasWarned("ControlCenter.reloadAllControls()"))
        center.reloadControls(ofKind: "Lights")
        #expect(_WebStub.hasWarned("ControlCenter.reloadControls(ofKind:)"))
        #expect(try await center.currentControls().isEmpty)
        #expect(_WebStub.hasWarned("ControlCenter.currentControls()"))
    }
}
