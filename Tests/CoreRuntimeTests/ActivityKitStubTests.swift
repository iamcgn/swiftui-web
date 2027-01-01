// ActivityKit's requests, lists, push tokens and settings are stubs only
// (Sources/ActivityKit/ActivityKit.swift): each warns once in the console that it is one and
// answers as before, as no page or desktop app has a Lock Screen or Dynamic Island.
import Testing
import Foundation
import ActivityKit
import WebFoundation

#if !os(WASI)
private struct Parcel: ActivityAttributes {
    struct ContentState: Codable, Hashable { var stopsLeft: Int }
    var trackingNumber: Int
}

@Suite(.serialized) struct ActivityKitStubTests {
    @Test func liveActivitiesWarnThatTheyAreStubs() {
        let info = ActivityAuthorizationInfo()
        #expect(!info.areActivitiesEnabled)
        #expect(_WebStub.hasWarned("ActivityAuthorizationInfo.areActivitiesEnabled"))
        #expect(!info.frequentPushesEnabled)
        #expect(_WebStub.hasWarned("ActivityAuthorizationInfo.frequentPushesEnabled"))
        _ = info.activityEnablementUpdates
        #expect(_WebStub.hasWarned("ActivityAuthorizationInfo.activityEnablementUpdates"))
        _ = info.frequentPushEnablementUpdates
        #expect(_WebStub.hasWarned("ActivityAuthorizationInfo.frequentPushEnablementUpdates"))

        let content = ActivityContent(state: Parcel.ContentState(stopsLeft: 3), staleDate: nil)
        #expect(throws: ActivityAuthorizationError.unsupported) {
            try Activity<Parcel>.request(attributes: Parcel(trackingNumber: 7), content: content, pushType: .token)
        }
        #expect(_WebStub.hasWarned("Activity.request(attributes:content:pushType:)"))
        #expect(throws: ActivityAuthorizationError.unsupported) {
            try Activity<Parcel>.request(attributes: Parcel(trackingNumber: 7), content: content, pushType: nil, style: .transient)
        }
        #expect(_WebStub.hasWarned("Activity.request(attributes:content:pushType:style:)"))

        #expect(Activity<Parcel>.activities.isEmpty)
        #expect(_WebStub.hasWarned("Activity.activities"))
        _ = Activity<Parcel>.activityUpdates
        #expect(_WebStub.hasWarned("Activity.activityUpdates"))
        #expect(Activity<Parcel>.pushToStartToken == nil)
        #expect(_WebStub.hasWarned("Activity.pushToStartToken"))
        _ = Activity<Parcel>.pushToStartTokenUpdates
        #expect(_WebStub.hasWarned("Activity.pushToStartTokenUpdates"))
        #expect(_WebStub.hasWarned("Activity.request(attributes:content:pushType:)"))
    }
}
#endif
