// Watch Connectivity's session calls are stubs only (Sources/WatchConnectivity/WatchConnectivity.swift):
// each warns once in the console and answers as before, as a device with no paired watch does.
import Testing
import Foundation
import WatchConnectivity
import WebFoundation

#if !os(WASI)
@Suite(.serialized) struct WatchConnectivityStubTests {
    @Test func aSessionWithNoWatchWarnsThatItIsAStub() {
        #expect(!WCSession.isSupported())
        #expect(_WebStub.hasWarned("WCSession.isSupported()"))

        // A session of its own, with no delegate, so activating it reaches no other test's delegate.
        let session = WCSession()
        session.activate()
        #expect(session.activationState == .notActivated)
        #expect(_WebStub.hasWarned("WCSession.activate()"))

        var failure: WCError.Code?
        session.sendMessage(["unit": "celsius"], replyHandler: nil) { failure = ($0 as? WCError)?.code }
        #expect(failure == .notReachable)
        #expect(_WebStub.hasWarned("WCSession.sendMessage(_:replyHandler:errorHandler:)"))
        failure = nil
        session.sendMessageData(Data(), replyHandler: nil) { failure = ($0 as? WCError)?.code }
        #expect(failure == .notReachable)
        #expect(_WebStub.hasWarned("WCSession.sendMessageData(_:replyHandler:errorHandler:)"))

        #expect(throws: WCError(.sessionNotActivated)) { try session.updateApplicationContext(["unit": "celsius"]) }
        #expect(_WebStub.hasWarned("WCSession.updateApplicationContext(_:)"))

        let info = session.transferUserInfo(["unit": "celsius"])
        #expect(!info.isTransferring && !info.isCurrentComplicationInfo)
        #expect(_WebStub.hasWarned("WCSession.transferUserInfo(_:)"))
        let complication = session.transferCurrentComplicationUserInfo()
        #expect(!complication.isTransferring && complication.isCurrentComplicationInfo)
        #expect(_WebStub.hasWarned("WCSession.transferCurrentComplicationUserInfo(_:)"))
        let file = session.transferFile(URL(fileURLWithPath: "/tmp/units.json"), metadata: nil)
        #expect(!file.isTransferring && session.outstandingFileTransfers.isEmpty)
        #expect(_WebStub.hasWarned("WCSession.transferFile(_:metadata:)"))
        #expect(_WebStub.hasWarned("WCSession.activate()"))
    }
}
#endif
