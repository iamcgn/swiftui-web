// TipKit: tips show once TipKit is configured and their rules hold, the close button and actions
// work, display counts and the display frequency hold tips back, and parameters and donations
// persist in the user defaults.
#if !os(WASI)
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import TipKit

private struct FavoriteTip: Tip {
    var title: Text { Text("Save as favorite") }
    var message: Text? { Text("Tap the heart to keep this recipe.") }
    var image: Image? { Image(systemName: "heart") }
}

private struct LoggedInTip: Tip {
    @Parameter
    static var isLoggedIn: Bool = false

    var title: Text { Text("Sync your recipes") }
    var rules: [Rule] {
        #Rule(Self.$isLoggedIn) { $0 == true }
    }
}

private struct ShareTip: Tip {
    static let didViewRecipe = Tips.Event(id: "didViewRecipe")

    var title: Text { Text("Share a recipe") }
    var rules: [Rule] {
        #Rule(Self.didViewRecipe) { $0.donations.count >= 2 }
    }
    var actions: [Action] {
        Action(id: "share", title: "Share now")
        Action(id: "later", title: "Later")
    }
}

private struct OnceTip: Tip {
    var title: Text { Text("Only once") }
    var options: [Option] { MaxDisplayCount(1) }
}

private struct UrgentTip: Tip {
    var title: Text { Text("Urgent") }
    var options: [Option] { IgnoresDisplayFrequency(true) }
}

private struct ViewedRecipe: Codable, Sendable {
    let cuisine: String
}

/// A style that draws the configuration's own parts, as Harbour's draws its tips without a
/// close button.
private struct PartsTipViewStyle: TipViewStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading) {
            HStack {
                configuration.image?.font(.callout)
                configuration.title?.font(.callout)
            }
            configuration.message?.font(.footnote)
            ForEach(configuration.actions) { action in
                Text("action \(action.id)")
            }
        }
    }
}

@Suite(.serialized) @MainActor
struct TipKitTests {
    let defaults: UserDefaults

    init() {
        defaults = UserDefaults(suiteName: "TipKitTests")!
        _TipStoreTestHook.reset(defaults)
    }

    private func render(_ view: some View) -> Runtime {
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 390, height: 700))
        _ = runtime.render(scale: 2)
        return runtime
    }

    /// Lays the mounted view out again: the pass applies pending updates first (a separate
    /// `flush` would leave it nothing to do at the same size, and the new rows unplaced).
    private func refresh(_ runtime: Runtime) -> [String] {
        runtime.layout(in: CGSize(width: 390, height: 700))
        _ = runtime.render(scale: 2)
        return runtime.semanticsTree().map(\.label)
    }

    @Test func aTipShowsOnceTipKitIsConfiguredAndClosesForGood() throws {
        let tip = FavoriteTip()
        #expect(tip.status == .pending)
        let view = VStack { TipView(tip); Text("Recipe") }
        let before = render(view)
        #expect(!before.semanticsTree().map(\.label).contains("Save as favorite"))
        try Tips.configure()
        #expect(tip.shouldDisplay)
        #if canImport(Darwin)
        // The mounted view follows the store. (On the Linux runner the store's change can reach it
        // through a main-queue hop the synchronous test does not wait for.)
        #expect(refresh(before).contains("Save as favorite"))
        #endif
        let runtime = render(view)
        let labels = runtime.semanticsTree().map(\.label)
        #expect(labels.contains("Save as favorite"))
        #expect(labels.contains("Tap the heart to keep this recipe."))
        let close = try #require(runtime.semanticsTree().first { $0.label == "Close" })
        runtime.activate(semanticsIdentifier: close.identifier)
        #expect(tip.status == .invalidated(.tipClosed))
        #expect(!render(view).semanticsTree().map(\.label).contains("Save as favorite"))
        #expect(throws: TipKitError.tipsDatastoreAlreadyConfigured) { try Tips.configure() }
    }

    /// A datastore location keeps its tips apart from the default store, and shouldReset empties it.
    @Test func aDatastoreLocationKeepsItsOwnTips() throws {
        let group = "TipKitTests.location"
        let location = try #require(UserDefaults(suiteName: "com.apple.TipKit.group." + group))
        location.removeObject(forKey: "com.apple.TipKit.datastore")
        defer { location.removeObject(forKey: "com.apple.TipKit.datastore") }
        try Tips.configure([.datastoreLocation(.groupContainer(identifier: group))])
        let tip = FavoriteTip()
        tip.invalidate(reason: .tipClosed)
        #expect(location.data(forKey: "com.apple.TipKit.datastore") != nil)
        #expect(defaults.data(forKey: "com.apple.TipKit.datastore") == nil)
        // The default store never heard of it; the location still has it after a new launch.
        _TipStoreTestHook.reload(defaults)
        try Tips.configure()
        #expect(tip.status != .invalidated(.tipClosed))
        _TipStoreTestHook.reload(defaults)
        try Tips.configure([.datastoreLocation(.groupContainer(identifier: group))])
        #expect(tip.status == .invalidated(.tipClosed))
        // A location made to reset starts empty.
        let url = try #require(URL(string: "file:///tips/store"))
        let urlStore = try #require(UserDefaults(suiteName: "com.apple.TipKit.url." + url.absoluteString))
        defer { urlStore.removeObject(forKey: "com.apple.TipKit.datastore") }
        _TipStoreTestHook.reload(defaults)
        try Tips.configure([.datastoreLocation(.url(url))])
        tip.invalidate(reason: .tipClosed)
        _TipStoreTestHook.reload(defaults)
        try Tips.configure([.datastoreLocation(.url(url))])
        #expect(tip.status == .invalidated(.tipClosed))
        _TipStoreTestHook.reload(defaults)
        try Tips.configure([.datastoreLocation(.url(url, shouldReset: true))])
        #expect(tip.status != .invalidated(.tipClosed))
    }

    @Test func aParameterRuleWaitsForItsValueAndTheValuePersists() throws {
        try Tips.configure()
        let tip = LoggedInTip()
        #expect(tip.status == .pending)
        LoggedInTip.isLoggedIn = true
        #expect(LoggedInTip.isLoggedIn)
        #expect(tip.status == .available)
        // The value is in the defaults: a new launch reads it back.
        _TipStoreTestHook.reload(defaults)
        try Tips.configure()
        #expect(LoggedInTip.isLoggedIn)
        #expect(tip.status == .available)
    }

    @Test func anEventRuleCountsDonationsAndActionsReachTheHandler() throws {
        try Tips.configure([.displayFrequency(.immediate)])
        let tip = ShareTip()
        ShareTip.didViewRecipe.donate()
        #expect(tip.status == .pending)
        ShareTip.didViewRecipe.donate()
        #expect(ShareTip.didViewRecipe.donations.count == 2)
        #expect(ShareTip.didViewRecipe.donations.donatedWithin(.day).count == 2)
        #expect(tip.status == .available)
        var performed: [String] = []
        let runtime = render(TipView(tip) { performed.append($0.id) })
        let share = try #require(runtime.semanticsTree().first { $0.label == "Share now" })
        runtime.activate(semanticsIdentifier: share.identifier)
        #expect(performed == ["share"])
    }

    @Test func aTipWithMaxDisplayCountStaysWhileShownThenInvalidates() throws {
        try Tips.configure()
        let tip = OnceTip()
        let runtime = render(VStack { TipView(tip) })
        #expect(runtime.semanticsTree().map(\.label).contains("Only once"))
        #expect(tip.status == .available)
        _TipStoreTestHook.endAllDisplays(of: tip.id)
        #expect(tip.status == .invalidated(.displayCountExceeded))
    }

    @Test func theDisplayFrequencyHoldsANewTipBack() throws {
        try Tips.configure([.displayFrequency(.daily)])
        let runtime = render(VStack { TipView(FavoriteTip()) })
        #expect(runtime.semanticsTree().map(\.label).contains("Save as favorite"))
        // Another tip that has not shown waits for tomorrow, unless it ignores the frequency.
        #expect(OnceTip().status == .pending)
        #expect(UrgentTip().status == .available)
        // The tip already on screen keeps showing.
        #expect(FavoriteTip().status == .available)
    }

    @Test func testingModesOverrideTheRules() throws {
        Tips.showAllTipsForTesting()
        #expect(LoggedInTip().status == .available)
        Tips.hideTipsForTesting([LoggedInTip.self])
        #expect(LoggedInTip().status == .pending)
        Tips.hideAllTipsForTesting()
        #expect(FavoriteTip().status == .pending)
    }

    @Test func statusUpdatesFollowTheTip() async throws {
        try Tips.configure()
        let tip = FavoriteTip()
        var iterator = tip.statusUpdates.makeAsyncIterator()
        #expect(await iterator.next() == .available)
        tip.invalidate(reason: .actionPerformed)
        #expect(await iterator.next() == .invalidated(.actionPerformed))
        await tip.resetEligibility()
        #expect(await iterator.next() == .available)
    }

    @Test func aStyleDrawsTheConfigurationsTitleMessageAndActions() throws {
        try Tips.configure([.displayFrequency(.immediate)])
        let labels = render(TipView(FavoriteTip()).tipViewStyle(PartsTipViewStyle())).semanticsTree().map(\.label)
        #expect(labels.contains("Save as favorite"))
        #expect(labels.contains("Tap the heart to keep this recipe."))
        ShareTip.didViewRecipe.donate()
        ShareTip.didViewRecipe.donate()
        let shared = render(TipView(ShareTip()).tipViewStyle(PartsTipViewStyle())).semanticsTree().map(\.label)
        #expect(shared.contains("action share"))
        #expect(shared.contains("action later"))
    }

    @Test func aPopoverTipPresentsFromItsView() throws {
        try Tips.configure()
        let runtime = render(Text("Settings").popoverTip(FavoriteTip(), arrowEdge: .bottom))
        let labels = refresh(runtime)
        #expect(labels.contains("Settings"))
        #expect(labels.contains("Save as favorite"))
    }

    @Test func aTipGroupShowsOneTipAtATime() throws {
        try Tips.configure()
        let first = TipGroup(.firstAvailable) {
            LoggedInTip()
            FavoriteTip()
        }
        #expect(first.currentTip?.id == FavoriteTip().id)
        let ordered = TipGroup(.ordered) {
            LoggedInTip()
            FavoriteTip()
        }
        // In order, the favorite tip waits for the sign-in tip, which waits for its rule.
        #expect(ordered.currentTip == nil)
        LoggedInTip.isLoggedIn = true
        #expect(ordered.currentTip?.id == LoggedInTip().id)
        #expect(render(TipView(ordered.currentTip)).semanticsTree().map(\.label).contains("Sync your recipes"))
        LoggedInTip().invalidate(reason: .actionPerformed)
        #expect(ordered.currentTip?.id == FavoriteTip().id)
        #expect(render(Text("Recipe").popoverTip(ordered.currentTip)).semanticsTree().map(\.label).contains("Recipe"))
    }

    @Test func anErasedTipAnswersAsTheTipItWraps() throws {
        try Tips.configure()
        let erased = AnyTip(FavoriteTip())
        #expect(erased.id == FavoriteTip().id)
        #expect(erased.status == .available)
        Tips.hideTipsForTesting([FavoriteTip.self])
        #expect(erased.status == .pending)
        #expect(AnyTip(erased).id == erased.id)
    }

    @Test func anEventKeepsDonationsWithinItsLimitAndGroupsThem() throws {
        let limited = Tips.Event<ViewedRecipe>(id: "limitedViews", donationLimit: Tips.DonationLimit(maximumCount: 3))
        for cuisine in ["thai", "pasta", "thai", "thai"] { limited.donate(ViewedRecipe(cuisine: cuisine)) }
        let donations = limited.donations
        #expect(donations.map(\.cuisine) == ["pasta", "thai", "thai"])
        #expect(donations.largestSubset(groupedBy: \.info.cuisine).map(\.cuisine) == ["thai", "thai"])
        #expect(donations.smallestSubset(groupedBy: \.info.cuisine).map(\.cuisine) == ["pasta"])
        #expect(donations.donatedWithin(.hour).count == 3)
        let encoded = try JSONEncoder().encode(donations)
        #expect(try JSONDecoder().decode([Tips.Event<ViewedRecipe>.Donation].self, from: encoded).map(\.cuisine) == ["pasta", "thai", "thai"])
        limited.deleteDonations()
        #expect(limited.donations.isEmpty)
        let range = try JSONDecoder().decode(Tips.DonationTimeRange.self, from: JSONEncoder().encode(Tips.DonationTimeRange.days(2)))
        #expect(range == .days(2))
    }

    @Test func anEventWithAnAgeLimitLeavesOutOldDonationsWhenRead() throws {
        let event = Tips.Event<ViewedRecipe>(id: "agedViews", donationLimit: Tips.DonationLimit(maximumAge: .hour))
        event.donate(ViewedRecipe(cuisine: "thai"))
        #expect(event.donations.count == 1)
        // Two hours pass with no new donation: the stored donation moves two hours back, and a new
        // launch reads it from the defaults.
        let key = "com.apple.TipKit.datastore"
        let saved = try #require(defaults.data(forKey: key))
        let object = try JSONSerialization.jsonObject(with: saved)
        var store = try #require(object as? [String: Any])
        var donations = try #require(store["donations"] as? [String: [[String: Any]]])
        donations["agedViews"] = donations["agedViews"]?.map { record in
            var record = record
            record["date"] = ((record["date"] as? Double) ?? 0) - 7200
            return record
        }
        store["donations"] = donations
        defaults.set(try JSONSerialization.data(withJSONObject: store), forKey: key)
        _TipStoreTestHook.reload(defaults)
        #expect(event.donations.isEmpty)
        #expect(event.donations.donatedWithin(.day).isEmpty)
    }

    @Test func aPresentedTipViewFollowsItsBindingAndClosingClearsIt() throws {
        try Tips.configure()
        var shown = false
        let binding = Binding(get: { shown }, set: { shown = $0 })
        #expect(!render(TipView(FavoriteTip(), isPresented: binding)).semanticsTree().map(\.label).contains("Save as favorite"))
        shown = true
        let runtime = render(TipView(FavoriteTip(), isPresented: binding))
        #expect(runtime.semanticsTree().map(\.label).contains("Save as favorite"))
        let close = try #require(runtime.semanticsTree().first { $0.label == "Close" })
        runtime.activate(semanticsIdentifier: close.identifier)
        #expect(!shown)
        #expect(FavoriteTip().status == .invalidated(.tipClosed))
    }

    @Test func actionsErrorsAndOptionsReadAsTipKitsDo() {
        let action = Tips.Action(id: "share", title: "Share now")
        let label: Tips.Action.ID = action.id
        #expect(label == "share")
        action.handler()
        #expect(TipKitError.invalidPredicateValueType != TipKitError.missingGroupContainerEntitlements)
        #expect(TipKitError.tipsDatastoreAlreadyConfigured.errorDescription == "TipKit's datastore is already configured.")
        #expect(Tips.ConfigurationOption.CloudKitContainer.named("iCloud.recipes") != .automatic)
        #expect(Tips.ConfigurationOption.DatastoreLocation.url(URL(fileURLWithPath: "/tmp/tips")) != .applicationDefault)
        #expect(Tips.Rule.CompoundOperation.conjunction != .disjunction)
        #expect(LoggedInTip.$isLoggedIn.id.hasSuffix("isLoggedIn"))
    }
}
#endif
