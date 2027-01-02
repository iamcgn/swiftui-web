// Work after the page is closed, waiting for external power and background URL sessions are
// stubs only in a page (Sources/BackgroundTasks/BackgroundTasks.swift, and SwiftUIWebCore's
// BackgroundTask.swift): each warns once in the console, and submitting still succeeds as
// before. The scheduler and the host are global, so these run in BackgroundTasksTests' own
// serialized suite, each after its reset.
#if !os(WASI)
import BackgroundTasks
import BackgroundTasksHost
import Foundation
import SwiftUI
import Testing
import WebFoundation

@MainActor
extension BackgroundTasksTests {
    @Test func submittingWarnsThatTasksRunOnlyWhileThePageIsOpen() async throws {
        let scheduler = BGTaskScheduler.shared
        try scheduler.submit(BGAppRefreshTaskRequest(identifier: "page-stub-refresh"))
        #expect(_WebStub.hasWarned("BGTaskScheduler.submit(_:)"))
        let charging = BGProcessingTaskRequest(identifier: "page-stub-charging")
        charging.requiresExternalPower = true
        try scheduler.submit(charging)
        #expect(_WebStub.hasWarned("BGProcessingTaskRequest.requiresExternalPower"))
        #expect(await scheduler.pendingTaskRequests().map(\.identifier) == ["page-stub-refresh", "page-stub-charging"])
        // In the background the request that needs power still waits.
        _BackgroundTasksHost.setInBackground(true)
        #expect(await scheduler.pendingTaskRequests().map(\.identifier) == ["page-stub-charging"])
        _BackgroundTasksHost.setInBackground(false)
        scheduler.cancelAllTaskRequests()
    }

    @Test func aURLSessionBackgroundTaskWarnsThatItIsAStub() {
        _ = WindowGroup { Text("Downloads") }
            .backgroundTask(.urlSession("downloads")) {}
        #expect(_WebStub.hasWarned("BackgroundTask.urlSession"))
        _ = WindowGroup { Text("Downloads") }
            .backgroundTask(.urlSession) { _ in }
        #expect(_BackgroundTasksHost.appRefreshActions.isEmpty && _BackgroundTasksHost.processingActions.isEmpty)
    }
}
#endif
