// StoreKit's subscription offer view, option groups and control style building blocks: the
// offer view shows its subscription as unavailable (to a custom style too, which can show the
// details through the view's detail action), groups and sections list no plan inside a
// subscription store, and a custom control style built from the picker and subscribe button
// has no plan to show.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import StoreKit

#if !os(WASI)
@MainActor private final class DetailLog {
    var shown = 0
}

private struct GroupNameOfferStyle: SubscriptionOfferViewStyle {
    func makeBody(configuration: Configuration) -> some View {
        let _ = configuration.displayDetails()
        Text(configuration.visibleSubscription == nil ? "custom unavailable" : "custom loaded")
    }
}

private struct BuiltPickerStyle: SubscriptionStoreControlStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack {
            SubscriptionPicker(configuration) { option in
                SubscriptionPickerOption(option)
            } confirmation: { option in
                SubscribeButton(option)
            }
            Text("picker plans \(configuration.options.count)")
        }
    }
}

private struct ProContent: StoreContent {
    var body: some StoreContent {
        SubscriptionOptionGroup("Pro") {
            SubscriptionOptionSection("Monthly", isIncluded: { _ in true }) { Text("footer") }
        }
        SubscriptionPeriodGroupSet()
    }
}

@Suite @MainActor struct StoreKitSubscriptionOfferTests {
    private func texts(_ runtime: Runtime) -> [String] {
        runtime.root.descendants(where: { $0 is TextNode }).compactMap { ($0 as? TextNode)?.view.resolvedString }
    }

    private func render<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 480))
        _ = runtime.render(scale: 2)
        return runtime
    }

    @Test func offerViewsShowTheirSubscriptionAsUnavailable() {
        let runtime = render(VStack {
            SubscriptionOfferView(id: "pro.monthly")
            SubscriptionOfferView(groupID: "pro", visibleRelationship: .upgrade) { Text("icon") }
            SubscriptionOfferView(id: "pro.yearly", prefersPromotionalIcon: true) { Text("icon") } placeholderIcon: { Text("placeholder") }
                .subscriptionOfferViewStyle(.compact)
            SubscriptionOfferView(groupID: "pro", useAppIcon: true)
                .subscriptionOfferViewButtonVisibility(.hidden, for: .detailLink)
        })
        #expect(texts(runtime) == ["Subscription unavailable", "Subscription unavailable", "placeholder",
                                   "Subscription unavailable", "Subscription unavailable"])
    }

    @Test func theDetailLinkRunsTheDetailActionUnlessHidden() {
        let shown = render(SubscriptionOfferView(id: "pro.monthly").subscriptionOfferViewDetailAction {})
        #expect(texts(shown) == ["Subscription unavailable", "Details"])
        let hidden = render(SubscriptionOfferView(id: "pro.monthly")
            .subscriptionOfferViewButtonVisibility(.hidden, for: .detailLink)
            .subscriptionOfferViewDetailAction {})
        #expect(texts(hidden) == ["Subscription unavailable"])
    }

    @Test func aCustomOfferStyleGetsTheConfigurationAndDetailAction() {
        let log = DetailLog()
        let runtime = render(SubscriptionOfferView(id: "pro.monthly")
            .subscriptionOfferViewStyle(GroupNameOfferStyle())
            .subscriptionOfferViewDetailAction { log.shown += 1 })
        #expect(texts(runtime) == ["custom unavailable"])
        #expect(log.shown >= 1)
        let configuration = SubscriptionOfferViewStyleConfiguration(icon: .init(AnyView(EmptyView())))
        #expect(configuration.subscriptions.isEmpty)
        #expect(configuration.activeOffer == nil)
        #expect(configuration.subscriptionStatus == nil)
        #expect(configuration.subscriptionGroupDisplayName == nil)
        if case .unavailable = configuration.state {} else { Issue.record("state is not unavailable") }
        #expect(SubscriptionOfferViewButtonKind.detailLink == .detailLink)
    }

    @Test func storesBuiltFromGroupsAndSectionsShowTheNote() {
        let runtime = render(VStack {
            SubscriptionStoreView(groupID: "pro") {
                ProContent()
                SubscriptionOptionGroup(isIncluded: { _ in false }, marketingContent: { Text("marketing") })
                SubscriptionOptionGroupSet(groupedBy: { $0.displayName }) { name in Text(name) }
                SubscriptionPeriodGroupSet { period in Text("\(period.value)") }
                SubscriptionOptionSection(isIncluded: { _ in true }) { Text("header") } footer: { EmptyView() }
            }
        })
        #expect(texts(runtime) == ["Subscriptions unavailable"])
    }

    @Test func aControlStyleBuiltFromThePickerHasNoPlan() {
        let runtime = render(BuiltPickerStyle().makeBody(configuration: SubscriptionStoreControlStyleConfiguration()))
        #expect(texts(runtime) == ["picker plans 0"])
    }
}

#endif
