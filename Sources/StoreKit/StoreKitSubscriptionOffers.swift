// StoreKit's newer subscription views: the subscription offer view and its styles (iOS 26),
// the option groups and sections that arrange a subscription store's plans (iOS 18), and the
// subscribe button, picker and picker option that a custom control style builds from (iOS 18).
// No subscription loads on the web, so an offer view shows its subscription as unavailable,
// groups and sections list no plan, and a picker has no option to show. The offer view is a
// stub only in a browser and the desktop app, since neither can reach the App Store: it warns
// once in the console (`_WebStub`) and shows as above.
#if os(WASI)
import WebFoundation
#else
import Foundation
import WebFoundation   // _WebStub
#endif
import SwiftUI

// MARK: - Subscription offer view

/// A button a subscription offer view can show.
public struct SubscriptionOfferViewButtonKind: Hashable, Sendable {
    package let name: String
    /// The link that shows the subscription's details.
    public static let detailLink = SubscriptionOfferViewButtonKind(name: "detailLink")
}

/// The properties of a subscription offer view, for a custom `SubscriptionOfferViewStyle`.
public struct SubscriptionOfferViewStyleConfiguration {
    /// The subscription's icon.
    public struct Icon: View {
        package let content: AnyView
        package init(_ content: AnyView) { self.content = content }
        public var body: some View { content }
    }

    /// The loading state of the subscription the view shows; on the web it never loads.
    public let state: Product.TaskState
    /// The subscription the view shows, once loaded.
    public let visibleSubscription: Product?
    /// Every subscription the view chose from.
    public let subscriptions: [Product]
    /// The offer the customer would get, if any.
    public let activeOffer: Product.SubscriptionOffer?
    /// The customer's status in the subscription's group, if they have one.
    public let subscriptionStatus: Product.SubscriptionInfo.Status?
    /// The name of the subscription's group.
    public let subscriptionGroupDisplayName: String?
    public let icon: Icon
    let detailAction: (@MainActor () -> Void)?

    package init(state: Product.TaskState = .unavailable, visibleSubscription: Product? = nil, subscriptions: [Product] = [],
                 activeOffer: Product.SubscriptionOffer? = nil, subscriptionStatus: Product.SubscriptionInfo.Status? = nil,
                 subscriptionGroupDisplayName: String? = nil, icon: Icon, detailAction: (@MainActor () -> Void)? = nil) {
        self.state = state
        self.visibleSubscription = visibleSubscription
        self.subscriptions = subscriptions
        self.activeOffer = activeOffer
        self.subscriptionStatus = subscriptionStatus
        self.subscriptionGroupDisplayName = subscriptionGroupDisplayName
        self.icon = icon
        self.detailAction = detailAction
    }

    /// Starts subscribing. There is no subscription to buy on the web, so nothing happens.
    @MainActor public func subscribe() {
        // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
        _WebStub.used("SubscriptionOfferViewStyleConfiguration.subscribe()", "nothing happens: there is no subscription to buy")
    }

    /// Shows the subscription's details: runs the view's `subscriptionOfferViewDetailAction`.
    @MainActor public func displayDetails() { detailAction?() }
}

/// A type that sets the look of the subscription offer views in a view hierarchy.
@MainActor @preconcurrency
public protocol SubscriptionOfferViewStyle {
    associatedtype Body: View
    @ViewBuilder func makeBody(configuration: Self.Configuration) -> Self.Body
    typealias Configuration = SubscriptionOfferViewStyleConfiguration
}

extension SubscriptionOfferViewStyle {
    @MainActor
    func makeBodyErased(_ configuration: Configuration) -> AnyView {
        AnyView(makeBody(configuration: configuration))
    }
}

/// The standard offer view: the icon beside the subscription's name and price, or a note that
/// it is unavailable.
struct _StandardSubscriptionOfferBody: View {
    let configuration: SubscriptionOfferViewStyleConfiguration
    let compact: Bool
    @Environment(\._subscriptionOfferHiddenButtons) private var hiddenButtons

    var body: some View {
        HStack(spacing: compact ? 8 : 12) {
            configuration.icon
            VStack(alignment: .leading, spacing: 2) {
                if let product = configuration.visibleSubscription {
                    Text(product.displayName).font(.headline)
                    Text(product.displayPrice).font(.subheadline)
                } else if case .loading = configuration.state {
                    ProgressView()
                } else {
                    Text("Subscription unavailable").font(.subheadline).foregroundStyle(.secondary)
                }
                if !compact, !hiddenButtons.contains(.detailLink), configuration.detailAction != nil {
                    Button("Details") { configuration.displayDetails() }.font(.footnote)
                }
            }
            Spacer(minLength: 0)
        }
    }
}

/// The default offer view style, based on where the view is.
public struct AutomaticSubscriptionOfferViewStyle: SubscriptionOfferViewStyle {
    @preconcurrency nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        _StandardSubscriptionOfferBody(configuration: configuration, compact: false)
    }
}

/// An offer view in a single compact row.
public struct CompactSubscriptionOfferViewStyle: SubscriptionOfferViewStyle {
    @preconcurrency nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View {
        _StandardSubscriptionOfferBody(configuration: configuration, compact: true)
    }
}

extension SubscriptionOfferViewStyle where Self == AutomaticSubscriptionOfferViewStyle {
    public static var automatic: AutomaticSubscriptionOfferViewStyle { .init() }
}

extension SubscriptionOfferViewStyle where Self == CompactSubscriptionOfferViewStyle {
    public static var compact: CompactSubscriptionOfferViewStyle { .init() }
}

private struct SubscriptionOfferViewStyleKey: EnvironmentKey {
    nonisolated(unsafe) static let defaultValue: (any SubscriptionOfferViewStyle)? = nil
}

private struct SubscriptionOfferDetailActionKey: EnvironmentKey {
    static let defaultValue: (@MainActor () -> Void)? = nil
}

private struct SubscriptionOfferHiddenButtonsKey: EnvironmentKey {
    static let defaultValue: Set<SubscriptionOfferViewButtonKind> = []
}

extension EnvironmentValues {
    var _subscriptionOfferViewStyle: (any SubscriptionOfferViewStyle)? {
        get { self[SubscriptionOfferViewStyleKey.self] }
        set { self[SubscriptionOfferViewStyleKey.self] = newValue }
    }

    var _subscriptionOfferDetailAction: (@MainActor () -> Void)? {
        get { self[SubscriptionOfferDetailActionKey.self] }
        set { self[SubscriptionOfferDetailActionKey.self] = newValue }
    }

    var _subscriptionOfferHiddenButtons: Set<SubscriptionOfferViewButtonKind> {
        get { self[SubscriptionOfferHiddenButtonsKey.self] }
        set { self[SubscriptionOfferHiddenButtonsKey.self] = newValue }
    }
}

/// Draws an offer view in the environment's style, with the environment's detail action.
struct _SubscriptionOfferViewBody: View {
    @Environment(\._subscriptionOfferViewStyle) private var style
    @Environment(\._subscriptionOfferDetailAction) private var detailAction
    let configuration: SubscriptionOfferViewStyleConfiguration
    let styled: Bool

    var body: some View {
        let resolved = SubscriptionOfferViewStyleConfiguration(
            state: configuration.state, visibleSubscription: configuration.visibleSubscription,
            subscriptions: configuration.subscriptions, activeOffer: configuration.activeOffer,
            subscriptionStatus: configuration.subscriptionStatus,
            subscriptionGroupDisplayName: configuration.subscriptionGroupDisplayName,
            icon: configuration.icon, detailAction: configuration.detailAction ?? detailAction)
        if styled, let style {
            style.makeBodyErased(resolved)
        } else {
            _StandardSubscriptionOfferBody(configuration: resolved, compact: false)
        }
    }
}

/// A view that offers a subscription with its best offer for the customer. On the web the
/// subscription doesn't load, so the view shows it as unavailable with its placeholder icon.
public struct SubscriptionOfferView<Icon: View, PlaceholderIcon: View>: View {
    private let configuration: SubscriptionOfferViewStyleConfiguration
    /// Whether the environment's style draws the view (not for a view made from a style's own
    /// configuration, which draws in the standard style).
    private var styled = true

    private init(product: Product?, icon: AnyView) {
        if product == nil {
            // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
            _WebStub.used("SubscriptionOfferView", "the subscription never loads: the view shows it as unavailable")
        }
        configuration = SubscriptionOfferViewStyleConfiguration(
            state: product.map { .success($0) } ?? .unavailable, visibleSubscription: product,
            subscriptions: product.map { [$0] } ?? [], icon: .init(icon))
    }

    public init(id productID: Product.ID, prefersPromotionalIcon: Bool,
                @ViewBuilder icon: () -> Icon, @ViewBuilder placeholderIcon: () -> PlaceholderIcon) {
        self.init(product: nil, icon: AnyView(placeholderIcon()))
    }

    public init(id productID: Product.ID, @ViewBuilder icon: () -> Icon, @ViewBuilder placeholderIcon: () -> PlaceholderIcon) {
        self.init(product: nil, icon: AnyView(placeholderIcon()))
    }

    public init(groupID: String, visibleRelationship: Product.SubscriptionRelationship = .all,
                @ViewBuilder icon: () -> Icon, @ViewBuilder placeholderIcon: () -> PlaceholderIcon) {
        self.init(product: nil, icon: AnyView(placeholderIcon()))
    }

    public var body: some View {
        _SubscriptionOfferViewBody(configuration: configuration, styled: styled)
    }
}

extension SubscriptionOfferView where Icon == SubscriptionOfferViewStyleConfiguration.Icon, PlaceholderIcon == EmptyView {
    /// The standard offer view for a custom style's configuration.
    public init(_ configuration: SubscriptionOfferViewStyleConfiguration) {
        self.configuration = configuration
        styled = false
    }
}

extension SubscriptionOfferView where PlaceholderIcon == EmptyView {
    public init(_ product: Product, @ViewBuilder icon: () -> Icon) {
        self.init(product: product, icon: AnyView(icon()))
    }

    public init(_ product: Product, prefersPromotionalIcon: Bool, @ViewBuilder icon: () -> Icon) {
        self.init(product: product, icon: AnyView(icon()))
    }

    public init(id productID: Product.ID, prefersPromotionalIcon: Bool = false, @ViewBuilder icon: () -> Icon) {
        self.init(product: nil, icon: AnyView(EmptyView()))
    }

    public init(groupID: String, visibleRelationship: Product.SubscriptionRelationship = .all, @ViewBuilder icon: () -> Icon) {
        self.init(product: nil, icon: AnyView(EmptyView()))
    }
}

extension SubscriptionOfferView where Icon == EmptyView, PlaceholderIcon == EmptyView {
    public init(_ product: Product, prefersPromotionalIcon: Bool = false) {
        self.init(product: product, icon: AnyView(EmptyView()))
    }

    public init(id productID: Product.ID, prefersPromotionalIcon: Bool = false) {
        self.init(product: nil, icon: AnyView(EmptyView()))
    }

    public init(groupID: String, visibleRelationship: Product.SubscriptionRelationship = .all) {
        self.init(product: nil, icon: AnyView(EmptyView()))
    }

    public init(groupID: String, visibleRelationship: Product.SubscriptionRelationship = .all, useAppIcon: Bool) {
        self.init(product: nil, icon: AnyView(EmptyView()))
    }
}

extension View {
    /// Sets the style of the subscription offer views in this view.
    nonisolated public func subscriptionOfferViewStyle<S: SubscriptionOfferViewStyle>(_ style: S) -> some View {
        environment(\._subscriptionOfferViewStyle, style)
    }

    /// Sets what showing a subscription offer view's details does.
    nonisolated public func subscriptionOfferViewDetailAction(_ action: @escaping @MainActor () -> Void) -> some View {
        environment(\._subscriptionOfferDetailAction, action)
    }

    /// Shows or hides buttons of the subscription offer views in this view.
    nonisolated public func subscriptionOfferViewButtonVisibility(_ visibility: Visibility,
                                                                  for buttonKinds: SubscriptionOfferViewButtonKind...) -> some View {
        transformEnvironment(\._subscriptionOfferHiddenButtons) { hidden in
            for kind in buttonKinds {
                if visibility == .hidden { hidden.insert(kind) } else { hidden.remove(kind) }
            }
        }
    }
}

// MARK: - Option groups and sections

/// The label of an option group given none: the group's name, which on the web, where no plan
/// loads, is empty.
public struct AutomaticSubscriptionOptionGroupLabel: Sendable {
    let title: Text?
    nonisolated init(title: Text?) { self.title = title }
}

extension AutomaticSubscriptionOptionGroupLabel: View {
    public var body: some View { title ?? Text("") }
}

/// The plans an option group style lays out: a group's own content.
public struct SubscriptionOptionGroupStyleOutput: StoreContent {
    public var body: _NoStoreContent { _NoStoreContent.primitive("SubscriptionOptionGroupStyleOutput") }
}

/// A group of a subscription store's plans, shown as a tab or a link to its own page with its
/// label and marketing content. On the web it lists no plan.
public struct SubscriptionOptionGroup<Label: View, MarketingContent: View, Content: StoreContent>: StoreContent {
    let label: Label
    let marketingContent: MarketingContent
    let content: Content?
    let isIncluded: ((Product) -> Bool)?

    public init(@StoreContentBuilder content: () -> Content, @ViewBuilder label: () -> Label,
                @ViewBuilder marketingContent: () -> MarketingContent) {
        self.content = content()
        self.label = label()
        self.marketingContent = marketingContent()
        isIncluded = nil
    }

    public var body: _NoStoreContent { _NoStoreContent.primitive("SubscriptionOptionGroup") }
}

extension SubscriptionOptionGroup where MarketingContent == EmptyView {
    public init(@StoreContentBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
        self.init(content: content, label: label, marketingContent: { EmptyView() })
    }
}

extension SubscriptionOptionGroup where Label == Text {
    public init(_ titleKey: LocalizedStringKey, @StoreContentBuilder content: () -> Content,
                @ViewBuilder marketingContent: () -> MarketingContent) {
        self.init(content: content, label: { Text(titleKey) }, marketingContent: marketingContent)
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, @StoreContentBuilder content: () -> Content,
                                   @ViewBuilder marketingContent: () -> MarketingContent) {
        self.init(content: content, label: { Text(title) }, marketingContent: marketingContent)
    }
}

extension SubscriptionOptionGroup where Label == Text, MarketingContent == EmptyView {
    public init(_ titleKey: LocalizedStringKey, @StoreContentBuilder content: () -> Content) {
        self.init(content: content, label: { Text(titleKey) }, marketingContent: { EmptyView() })
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, @StoreContentBuilder content: () -> Content) {
        self.init(content: content, label: { Text(title) }, marketingContent: { EmptyView() })
    }
}

extension SubscriptionOptionGroup where Label == AutomaticSubscriptionOptionGroupLabel {
    public init(@StoreContentBuilder content: () -> Content, @ViewBuilder marketingContent: () -> MarketingContent) {
        self.init(content: content, label: { AutomaticSubscriptionOptionGroupLabel(title: nil) }, marketingContent: marketingContent)
    }
}

extension SubscriptionOptionGroup where Label == AutomaticSubscriptionOptionGroupLabel, MarketingContent == EmptyView {
    public init(@StoreContentBuilder content: () -> Content) {
        self.init(content: content, label: { AutomaticSubscriptionOptionGroupLabel(title: nil) }, marketingContent: { EmptyView() })
    }
}

extension SubscriptionOptionGroup where Content == SubscriptionOptionGroupStyleOutput {
    /// A group of the store's plans that `isIncluded` picks.
    public init(isIncluded: @escaping (Product) -> Bool, @ViewBuilder label: () -> Label,
                @ViewBuilder marketingContent: () -> MarketingContent) {
        self.label = label()
        self.marketingContent = marketingContent()
        content = nil
        self.isIncluded = isIncluded
    }
}

extension SubscriptionOptionGroup where Content == SubscriptionOptionGroupStyleOutput, MarketingContent == EmptyView {
    public init(isIncluded: @escaping (Product) -> Bool, @ViewBuilder label: () -> Label) {
        self.init(isIncluded: isIncluded, label: label, marketingContent: { EmptyView() })
    }
}

extension SubscriptionOptionGroup where Content == SubscriptionOptionGroupStyleOutput, Label == Text {
    public init(_ titleKey: LocalizedStringKey, isIncluded: @escaping (Product) -> Bool,
                @ViewBuilder marketingContent: () -> MarketingContent) {
        self.init(isIncluded: isIncluded, label: { Text(titleKey) }, marketingContent: marketingContent)
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, isIncluded: @escaping (Product) -> Bool,
                                   @ViewBuilder marketingContent: () -> MarketingContent) {
        self.init(isIncluded: isIncluded, label: { Text(title) }, marketingContent: marketingContent)
    }
}

extension SubscriptionOptionGroup where Content == SubscriptionOptionGroupStyleOutput, Label == Text, MarketingContent == EmptyView {
    public init(_ titleKey: LocalizedStringKey, isIncluded: @escaping (Product) -> Bool) {
        self.init(isIncluded: isIncluded, label: { Text(titleKey) }, marketingContent: { EmptyView() })
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, isIncluded: @escaping (Product) -> Bool) {
        self.init(isIncluded: isIncluded, label: { Text(title) }, marketingContent: { EmptyView() })
    }
}

extension SubscriptionOptionGroup where Content == SubscriptionOptionGroupStyleOutput, Label == AutomaticSubscriptionOptionGroupLabel {
    public init(isIncluded: @escaping (Product) -> Bool, @ViewBuilder marketingContent: () -> MarketingContent) {
        self.init(isIncluded: isIncluded, label: { AutomaticSubscriptionOptionGroupLabel(title: nil) }, marketingContent: marketingContent)
    }
}

extension SubscriptionOptionGroup where Content == SubscriptionOptionGroupStyleOutput, Label == AutomaticSubscriptionOptionGroupLabel,
                                        MarketingContent == EmptyView {
    public init(isIncluded: @escaping (Product) -> Bool) {
        self.init(isIncluded: isIncluded, label: { AutomaticSubscriptionOptionGroupLabel(title: nil) }, marketingContent: { EmptyView() })
    }
}

/// One option group for each value `groupedBy` gives the store's plans, each with its label and
/// marketing content. On the web no plan loads, so there is no group.
public struct SubscriptionOptionGroupSet<Key: Hashable, Label: View, MarketingContent: View>: StoreContent {
    let groupedBy: (Product) -> Key
    let label: (Key) -> Label
    let marketingContent: (Key) -> MarketingContent

    public init(idType: Key.Type = Key.self, groupedBy: @escaping (Product) -> Key,
                @ViewBuilder label: @escaping (Key) -> Label, @ViewBuilder marketingContent: @escaping (Key) -> MarketingContent) {
        self.groupedBy = groupedBy
        self.label = label
        self.marketingContent = marketingContent
    }

    public var body: _NoStoreContent { _NoStoreContent.primitive("SubscriptionOptionGroupSet") }
}

extension SubscriptionOptionGroupSet where MarketingContent == EmptyView {
    public init(idType: Key.Type = Key.self, groupedBy: @escaping (Product) -> Key, @ViewBuilder label: @escaping (Key) -> Label) {
        self.init(idType: idType, groupedBy: groupedBy, label: label, marketingContent: { _ in EmptyView() })
    }
}

/// One option group for each subscription period among the store's plans (monthly, yearly).
/// On the web no plan loads, so there is no group.
public struct SubscriptionPeriodGroupSet<MarketingContent: View, Label: View>: StoreContent {
    let marketingContent: (Product.SubscriptionPeriod) -> MarketingContent
    let label: (Product.SubscriptionPeriod) -> Label

    public init(@ViewBuilder marketingContent: @escaping (Product.SubscriptionPeriod) -> MarketingContent,
                @ViewBuilder label: @escaping (Product.SubscriptionPeriod) -> Label) {
        self.marketingContent = marketingContent
        self.label = label
    }

    public var body: _NoStoreContent { _NoStoreContent.primitive("SubscriptionPeriodGroupSet") }
}

extension SubscriptionPeriodGroupSet where Label == AutomaticSubscriptionOptionGroupLabel {
    public init(@ViewBuilder marketingContent: @escaping (Product.SubscriptionPeriod) -> MarketingContent) {
        self.init(marketingContent: marketingContent, label: { _ in AutomaticSubscriptionOptionGroupLabel(title: nil) })
    }
}

extension SubscriptionPeriodGroupSet where MarketingContent == EmptyView, Label == AutomaticSubscriptionOptionGroupLabel {
    public init() {
        self.init(marketingContent: { _ in EmptyView() }, label: { _ in AutomaticSubscriptionOptionGroupLabel(title: nil) })
    }
}

/// A section of a subscription store's plans, the ones `isIncluded` picks, with a header and
/// footer. On the web it lists no plan.
public struct SubscriptionOptionSection<Header: View, Footer: View>: StoreContent {
    let header: Header
    let footer: Footer
    let isIncluded: (Product) -> Bool

    public init(isIncluded: @escaping (Product) -> Bool, @ViewBuilder header: () -> Header, @ViewBuilder footer: () -> Footer) {
        self.isIncluded = isIncluded
        self.header = header()
        self.footer = footer()
    }

    public var body: _NoStoreContent { _NoStoreContent.primitive("SubscriptionOptionSection") }
}

extension SubscriptionOptionSection where Header == Text {
    public init(_ titleKey: LocalizedStringKey, isIncluded: @escaping (Product) -> Bool, @ViewBuilder footer: () -> Footer) {
        self.init(isIncluded: isIncluded, header: { Text(titleKey) }, footer: footer)
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ title: S, isIncluded: @escaping (Product) -> Bool, @ViewBuilder footer: () -> Footer) {
        self.init(isIncluded: isIncluded, header: { Text(title) }, footer: footer)
    }
}

// MARK: - Control style building blocks

/// The button that subscribes to a plan, for a custom control style. On the web the plan
/// doesn't load, so pressing it does nothing.
public struct SubscriptionStoreButton: View {
    let option: SubscriptionStoreControlStyleConfiguration.Option

    public init(_ option: SubscriptionStoreControlStyleConfiguration.Option) {
        self.option = option
    }

    public var body: some View {
        Button { option.subscribe() } label: {
            Text(option.subscription.displayName)
        }
    }
}

/// The label of a picker option given none: the plan's icon, name and price.
public struct AutomaticSubscriptionStorePickerOptionLabel: View {
    let option: SubscriptionStoreControlStyleConfiguration.PickerOption

    public var body: some View {
        HStack(spacing: 8) {
            option.icon
            Text(option.subscription.displayName)
            Spacer(minLength: 0)
            Text(option.subscription.displayPrice)
        }
    }
}

/// One plan in a subscription picker, for a custom control style.
public struct SubscriptionStorePickerOption<Label: View>: View {
    let option: SubscriptionStoreControlStyleConfiguration.PickerOption
    let label: Label

    public init(_ option: SubscriptionStoreControlStyleConfiguration.PickerOption, @ViewBuilder label: () -> Label) {
        self.option = option
        self.label = label()
    }

    public var body: some View { label }
}

extension SubscriptionStorePickerOption where Label == AutomaticSubscriptionStorePickerOptionLabel {
    public init(_ option: SubscriptionStoreControlStyleConfiguration.PickerOption) {
        self.init(option) { AutomaticSubscriptionStorePickerOptionLabel(option: option) }
    }
}

/// A picker of a subscription store's plans with a confirmation button, for a custom control
/// style. On the web no plan loads, so the picker has no option.
public struct SubscriptionStorePicker<Content: View, Confirmation: View>: View {
    private let options: [SubscriptionStoreControlStyleConfiguration.Option]
    private let pickerOptions: AnyView
    private let confirmation: (SubscriptionStoreControlStyleConfiguration.Option) -> Confirmation

    public init(_ configuration: SubscriptionStoreControlStyleConfiguration,
                @ViewBuilder pickerOptionContent: @escaping (SubscriptionStoreControlStyleConfiguration.PickerOption) -> Content,
                @ViewBuilder confirmation: @escaping (SubscriptionStoreControlStyleConfiguration.Option) -> Confirmation) {
        self.init(configuration, selection: nil, pickerOptionContent: pickerOptionContent, confirmation: confirmation)
    }

    public init(_ configuration: SubscriptionStoreControlStyleConfiguration, selection: Binding<Product.ID?>?,
                @ViewBuilder pickerOptionContent: @escaping (SubscriptionStoreControlStyleConfiguration.PickerOption) -> Content,
                @ViewBuilder confirmation: @escaping (SubscriptionStoreControlStyleConfiguration.Option) -> Confirmation) {
        let selected = selection?.wrappedValue ?? configuration.autoRenewPreference ?? configuration.options.first?.id
        options = configuration.options
        pickerOptions = AnyView(ForEach(configuration.options) { option in
            pickerOptionContent(SubscriptionStoreControlStyleConfiguration.PickerOption(
                subscription: option.subscription, activeOffer: option.activeOffer, icon: option.icon,
                isSelected: option.id == selected))
        })
        self.confirmation = confirmation
    }

    public init(@ViewBuilder pickerContent: () -> Content,
                @ViewBuilder confirmation: @escaping (SubscriptionStoreControlStyleConfiguration.Option) -> Confirmation) {
        options = []
        pickerOptions = AnyView(pickerContent())
        self.confirmation = confirmation
    }

    public init(selection: Binding<Product.ID?>, @ViewBuilder pickerContent: () -> Content,
                @ViewBuilder confirmation: @escaping (SubscriptionStoreControlStyleConfiguration.Option) -> Confirmation) {
        self.init(pickerContent: pickerContent, confirmation: confirmation)
    }

    public var body: some View {
        VStack(spacing: 8) {
            pickerOptions
            if let option = options.first {
                confirmation(option)
            }
        }
    }
}

extension SubscriptionStoreControlStyle {
    /// The subscribe button, for building a custom control style.
    public typealias SubscribeButton = SubscriptionStoreButton
    /// The plan picker, for building a custom control style.
    public typealias SubscriptionPicker<Content: View, Confirmation: View> = SubscriptionStorePicker<Content, Confirmation>
    /// One plan in the picker, for building a custom control style.
    public typealias SubscriptionPickerOption<Label: View> = SubscriptionStorePickerOption<Label>
}
