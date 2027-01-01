// Core Telephony's carrier information is a stub only in a browser and the desktop app
// (Sources/CoreTelephony/CoreTelephony.swift), which have no SIM: it answers nil, as before, and
// warns once in the console.
import Testing
import CoreTelephony
import WebFoundation

@Suite(.serialized) @MainActor struct CoreTelephonyStubTests {
    @Test func theCarrierInformationWarns() {
        let info = CTTelephonyNetworkInfo()
        #expect(info.serviceSubscriberCellularProviders == nil)
        #expect(_WebStub.hasWarned("CTTelephonyNetworkInfo.serviceSubscriberCellularProviders"))
        #expect(info.subscriberCellularProvider == nil)
        #expect(_WebStub.hasWarned("CTTelephonyNetworkInfo.subscriberCellularProvider"))
        #expect(_WebStub.hasWarned("serviceSubscriberCellularProviders"))
    }
}
