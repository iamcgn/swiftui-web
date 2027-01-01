// GameKit's Game Center calls are stubs only (Sources/GameKit/GameKit.swift): each warns once in
// the console that it is one and still answers as before, with no one signed in, as no page or
// desktop app can reach Game Center.
import Testing
import GameKit
import UIKitWebCore
import WebFoundation
#if !os(WASI)
import Foundation
#endif

@Suite(.serialized) @MainActor struct GameKitStubTests {
    @Test func signingInAndFriendsWarnThatTheyAreStubs() async {
        let local = GKLocalPlayer.local
        let answer: (Bool, GKError.Code?) = await withCheckedContinuation { done in
            local.authenticateHandler = { controller, error in
                done.resume(returning: (controller == nil, (error as? GKError)?.code))
            }
            #expect(_WebStub.hasWarned("GKLocalPlayer.authenticateHandler"))
        }
        #expect(answer.0 && answer.1 == .notSupported && !local.isAuthenticated)
        local.authenticateHandler = nil

        await #expect(throws: GKError(.notAuthenticated)) { _ = try await local.loadFriends() }
        #expect(_WebStub.hasWarned("GKLocalPlayer.loadFriends(_:)"))

        local.loadChallengableFriends(completionHandler: nil)
        #expect(_WebStub.hasWarned("GKLocalPlayer.loadChallengableFriends(completionHandler:)"))
        local.loadRecentPlayers(completionHandler: nil)
        #expect(_WebStub.hasWarned("GKLocalPlayer.loadRecentPlayers(completionHandler:)"))

        let status: GKLocalPlayer.FriendsAuthorizationStatus = await withCheckedContinuation { done in
            local.loadFriendsAuthorizationStatus { answer, _ in done.resume(returning: answer) }
            #expect(_WebStub.hasWarned("GKLocalPlayer.loadFriendsAuthorizationStatus(_:)"))
        }
        #expect(status == .restricted)

        await #expect(throws: GKError(.notAuthenticated)) { _ = try await GKPlayer().loadPhoto(for: .small) }
        #expect(_WebStub.hasWarned("GKPlayer.loadPhoto(for:withCompletionHandler:)"))

    }

    @Test func achievementsAndLeaderboardsWarnThatTheyAreStubs() async {
        let achievement = GKAchievement(identifier: "first_launch")
        achievement.percentComplete = 100
        // Making an achievement and setting its progress asks Game Center nothing.

        await #expect(throws: GKError(.notAuthenticated)) { try await GKAchievement.report([achievement]) }
        #expect(_WebStub.hasWarned("GKAchievement.report(_:withCompletionHandler:)"))
        await #expect(throws: GKError(.notAuthenticated)) { _ = try await GKAchievement.loadAchievements() }
        #expect(_WebStub.hasWarned("GKAchievement.loadAchievements(completionHandler:)"))
        GKAchievement.resetAchievements(completionHandler: nil)
        #expect(_WebStub.hasWarned("GKAchievement.resetAchievements(completionHandler:)"))
        GKAchievementDescription.loadAchievementDescriptions(completionHandler: nil)
        #expect(_WebStub.hasWarned("GKAchievementDescription.loadAchievementDescriptions(completionHandler:)"))

        let leaderboards: ([GKLeaderboard]?, GKError.Code?) = await withCheckedContinuation { done in
            GKLeaderboard.loadLeaderboards(IDs: ["scores"]) { boards, error in
                done.resume(returning: (boards, (error as? GKError)?.code))
            }
            #expect(_WebStub.hasWarned("GKLeaderboard.loadLeaderboards(IDs:completionHandler:)"))
        }
        #expect(leaderboards.0 == nil && leaderboards.1 == .notAuthenticated)

        await #expect(throws: GKError(.notAuthenticated)) {
            try await GKLeaderboard.submitScore(10, context: 0, player: GKLocalPlayer.local, leaderboardIDs: ["scores"])
        }
        #expect(_WebStub.hasWarned("GKLeaderboard.submitScore(_:context:player:leaderboardIDs:completionHandler:)"))

        let dashboard = GKGameCenterViewController(state: .achievements)
        #expect(dashboard.viewState == .achievements && dashboard.viewControllers.count == 1)
        #expect(_WebStub.hasWarned("GKGameCenterViewController"))

    }
}
