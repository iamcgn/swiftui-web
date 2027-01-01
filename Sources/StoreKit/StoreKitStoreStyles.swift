// How a subscription store shows its plans: the control styles (buttons, pickers, paged
// pickers), where the controls sit, their background and how option groups show, plus the
// `purchase` environment action. On the web no plan loads, so a subscription store has no
// options to style: the modifiers are accepted and change nothing, the built-in styles draw
// an option list that stays empty, and the purchase action throws as `Product.purchase` does.
// Buying is a stub only in a browser and the desktop app, since neither can reach the App Store:
// it warns once in the console (`_WebStub`).
#if os(WASI)
import WebFoundation
#else
import Foundation
import WebFoundation   // _WebStub
#endif
import SwiftUI

// MARK: - Purchase action

/// Buys a product from a view: `@Environment(\.purchase) var purchase`, then
/// `try await purchase(product)`. There is no store on the web, so it throws as the product's
/// own `purchase` does.
public struct PurchaseAction: Sendable {
    nonisolated init() {}

    @MainActor
    public func callAsFunction(_ product: Product, options: Set<Product.PurchaseOption> = []) async throws -> Product.PurchaseResult {
        try await product.purchase(options: options)
    }

    @MainActor
    public func callAsFunction(_ product: Product, compactJWS: String, options: Set<Product.PurchaseOption> = []) async throws -> Product.PurchaseResult {
        try await product.purchase(options: options)
    }
}

private struct PurchaseActionKey: EnvironmentKey {
    static let defaultValue = PurchaseAction()
}

extension EnvironmentValues {
    /// The action that buys a product.
    public var purchase: PurchaseAction { self[PurchaseActionKey.self] }
}

// MARK: - Control style configuration

/// What a subscription store control style draws: the plans to pick from, grouped into
/// sections. On the web no plan loads, so every list is empty.
public struct SubscriptionStoreControlStyleConfiguration {
    /// A plan's icon.
    public struct Icon: View {
        package let content: AnyView
        package init(_ content: AnyView) { self.content = content }
        public var body: some View { content }
    }

    /// A plan the customer can subscribe to.
    @dynamicMemberLookup
    public struct Option: Identifiable, Hashable {
        public typealias ID = Product.ID
        public let subscription: Product
        public let activeOffer: Product.SubscriptionOffer?
        public let icon: Icon
        public var id: Product.ID { subscription.id }

        /// Subscribes to the plan. There is no store on the web, so nothing happens.
        public func subscribe() {
            // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
            _WebStub.used("SubscriptionStoreControlStyleConfiguration.Option.subscribe()", "nothing happens: there is no plan to buy")
        }

        public subscript<Value>(dynamicMember keyPath: KeyPath<Product, Value>) -> Value { subscription[keyPath: keyPath] }

        public static func == (lhs: Option, rhs: Option) -> Bool { lhs.id == rhs.id }
        public func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    /// A plan in a picker, which knows whether it's the selected one.
    @dynamicMemberLookup
    public struct PickerOption: Identifiable, Hashable {
        public typealias ID = Product.ID
        public let subscription: Product
        public let activeOffer: Product.SubscriptionOffer?
        public let icon: Icon
        public let isSelected: Bool
        public var id: Product.ID { subscription.id }

        public subscript<Value>(dynamicMember keyPath: KeyPath<Product, Value>) -> Value { subscription[keyPath: keyPath] }

        public static func == (lhs: PickerOption, rhs: PickerOption) -> Bool { lhs.id == rhs.id && lhs.isSelected == rhs.isSelected }
        public func hash(into hasher: inout Hasher) { hasher.combine(id); hasher.combine(isSelected) }
    }

    /// A section of plans with its header and footer.
    public struct Section: Identifiable {
        public struct ID: Hashable, Sendable {
            package let value: Int
        }

        public struct Header: View {
            package let content: AnyView
            public var body: some View { content }
        }

        public struct Footer: View {
            package let content: AnyView
            public var body: some View { content }
        }

        public let id: ID
        public let header: Header
        public let footer: Footer
        public let options: [Option]
    }

    /// The plans to show.
    public let options: [Option]
    /// Every plan in the store, including ones a visible-relationship filter hides.
    public let allOptions: [Option]
    /// The plans in their sections.
    public let sections: [Section]
    /// The subscription group's name.
    public let groupDisplayName: String
    /// Whether plan descriptions show.
    public let descriptionVisibility: Visibility
    /// The plan the customer's subscription renews into, if they picked one.
    public let autoRenewPreference: Product.ID?

    package init(options: [Option] = [], allOptions: [Option] = [], sections: [Section] = [], groupDisplayName: String = "",
                 descriptionVisibility: Visibility = .automatic, autoRenewPreference: Product.ID? = nil) {
        self.options = options
        self.allOptions = allOptions
        self.sections = sections
        self.groupDisplayName = groupDisplayName
        self.descriptionVisibility = descriptionVisibility
        self.autoRenewPreference = autoRenewPreference
    }
}

// MARK: - Placements

/// Where a subscription store puts its controls.
public struct SubscriptionStoreControlPlacementKey: Hashable, Sendable {
    package let name: String
    package static let automatic = SubscriptionStoreControlPlacementKey(name: "automatic")
    /// In the scroll view, after the marketing content.
    public static let scrollView = SubscriptionStoreControlPlacementKey(name: "scrollView")
    /// In a bar pinned to the bottom.
    public static let bottomBar = SubscriptionStoreControlPlacementKey(name: "bottomBar")
    /// The picker in the scroll view and its buttons in the bottom bar.
    public static let buttonsInBottomBar = SubscriptionStoreControlPlacementKey(name: "buttonsInBottomBar")
}

/// A place a control style can put a subscription store's controls.
public protocol SubscriptionStoreControlPlacement: RawRepresentable, Hashable, Sendable
    where RawValue == SubscriptionStoreControlPlacementKey {
    static var automatic: Self { get }
}

/// The placements of the automatic control style.
public struct AutomaticSubscriptionStoreControlPlacement: SubscriptionStoreControlPlacement {
    public typealias RawValue = SubscriptionStoreControlPlacementKey
    public let rawValue: SubscriptionStoreControlPlacementKey
    public init(rawValue: SubscriptionStoreControlPlacementKey) { self.rawValue = rawValue }

    public static var automatic: Self { Self(rawValue: .automatic) }
    public static var scrollView: Self { Self(rawValue: .scrollView) }
    public static var bottomBar: Self { Self(rawValue: .bottomBar) }
    public static var buttonsInBottomBar: Self { Self(rawValue: .buttonsInBottomBar) }
}

// MARK: - Control styles

/// A type that sets how a subscription store shows its plans and subscribe button.
@MainActor @preconcurrency
public protocol SubscriptionStoreControlStyle {
    associatedtype Body: View
    associatedtype Placement: SubscriptionStoreControlPlacement = AutomaticSubscriptionStoreControlPlacement
    @ViewBuilder func makeBody(configuration: Self.Configuration) -> Self.Body
    typealias Configuration = SubscriptionStoreControlStyleConfiguration
}

/// The plans as a list of rows, each with its name and price, the way every built-in style
/// draws them here. On the web the list is empty.
struct _SubscriptionOptionList: View {
    let configuration: SubscriptionStoreControlStyleConfiguration
    let prominent: Bool

    var body: some View {
        VStack(spacing: prominent ? 12 : 8) {
            ForEach(configuration.options) { option in
                Button { option.subscribe() } label: {
                    HStack(spacing: 8) {
                        option.icon
                        Text(option.subscription.displayName).font(prominent ? .headline : .body)
                        Spacer(minLength: 0)
                        Text(option.subscription.displayPrice)
                    }
                }
            }
        }
    }
}

/// The default control style, chosen by the platform.
public struct AutomaticSubscriptionStoreControlStyle: SubscriptionStoreControlStyle {
    public struct Placement: SubscriptionStoreControlPlacement {
        public typealias RawValue = SubscriptionStoreControlPlacementKey
        public let rawValue: SubscriptionStoreControlPlacementKey
        public init(rawValue: SubscriptionStoreControlPlacementKey) { self.rawValue = rawValue }
        public static var automatic: Self { Self(rawValue: .automatic) }
    }
    @preconcurrency nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { _SubscriptionOptionList(configuration: configuration, prominent: false) }
}

/// A button for each plan.
public struct ButtonsSubscriptionStoreControlStyle: SubscriptionStoreControlStyle {
    public struct Placement: SubscriptionStoreControlPlacement {
        public typealias RawValue = SubscriptionStoreControlPlacementKey
        public let rawValue: SubscriptionStoreControlPlacementKey
        public init(rawValue: SubscriptionStoreControlPlacementKey) { self.rawValue = rawValue }
        public static var automatic: Self { Self(rawValue: .automatic) }
        public static var scrollView: Self { Self(rawValue: .scrollView) }
        public static var bottomBar: Self { Self(rawValue: .bottomBar) }
    }
    @preconcurrency nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { _SubscriptionOptionList(configuration: configuration, prominent: false) }
}

/// A picker of plans with one subscribe button.
public struct PickerSubscriptionStoreControlStyle: SubscriptionStoreControlStyle {
    public struct Placement: SubscriptionStoreControlPlacement {
        public typealias RawValue = SubscriptionStoreControlPlacementKey
        public let rawValue: SubscriptionStoreControlPlacementKey
        public init(rawValue: SubscriptionStoreControlPlacementKey) { self.rawValue = rawValue }
        public static var automatic: Self { Self(rawValue: .automatic) }
        public static var scrollView: Self { Self(rawValue: .scrollView) }
        public static var buttonsInBottomBar: Self { Self(rawValue: .buttonsInBottomBar) }
    }
    @preconcurrency nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { _SubscriptionOptionList(configuration: configuration, prominent: false) }
}

/// A picker with larger plan rows.
public struct ProminentPickerSubscriptionStoreControlStyle: SubscriptionStoreControlStyle {
    public typealias Placement = PickerSubscriptionStoreControlStyle.Placement
    @preconcurrency nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { _SubscriptionOptionList(configuration: configuration, prominent: true) }
}

/// A compact picker of plans.
public struct CompactPickerSubscriptionStoreControlStyle: SubscriptionStoreControlStyle {
    public struct Placement: SubscriptionStoreControlPlacement {
        public typealias RawValue = SubscriptionStoreControlPlacementKey
        public let rawValue: SubscriptionStoreControlPlacementKey
        public init(rawValue: SubscriptionStoreControlPlacementKey) { self.rawValue = rawValue }
        public static var automatic: Self { Self(rawValue: .automatic) }
        public static var scrollView: Self { Self(rawValue: .scrollView) }
        public static var bottomBar: Self { Self(rawValue: .bottomBar) }
        public static var buttonsInBottomBar: Self { Self(rawValue: .buttonsInBottomBar) }
    }
    @preconcurrency nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { _SubscriptionOptionList(configuration: configuration, prominent: false) }
}

/// A picker that pages through plans.
public struct PagedPickerSubscriptionStoreControlStyle: SubscriptionStoreControlStyle {
    public struct Placement: SubscriptionStoreControlPlacement {
        public typealias RawValue = SubscriptionStoreControlPlacementKey
        public let rawValue: SubscriptionStoreControlPlacementKey
        public init(rawValue: SubscriptionStoreControlPlacementKey) { self.rawValue = rawValue }
        public static var automatic: Self { Self(rawValue: .automatic) }
        public static var scrollView: Self { Self(rawValue: .scrollView) }
        public static var bottomBar: Self { Self(rawValue: .bottomBar) }
        public static var buttonsInBottomBar: Self { Self(rawValue: .buttonsInBottomBar) }
    }
    @preconcurrency nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { _SubscriptionOptionList(configuration: configuration, prominent: false) }
}

/// A picker that pages through larger plan cards.
public struct PagedProminentPickerSubscriptionStoreControlStyle: SubscriptionStoreControlStyle {
    public typealias Placement = CompactPickerSubscriptionStoreControlStyle.Placement
    @preconcurrency nonisolated public init() {}
    public func makeBody(configuration: Configuration) -> some View { _SubscriptionOptionList(configuration: configuration, prominent: true) }
}

extension SubscriptionStoreControlStyle where Self == AutomaticSubscriptionStoreControlStyle {
    public static var automatic: AutomaticSubscriptionStoreControlStyle { .init() }
}
extension SubscriptionStoreControlStyle where Self == ButtonsSubscriptionStoreControlStyle {
    public static var buttons: ButtonsSubscriptionStoreControlStyle { .init() }
}
extension SubscriptionStoreControlStyle where Self == PickerSubscriptionStoreControlStyle {
    public static var picker: PickerSubscriptionStoreControlStyle { .init() }
}
extension SubscriptionStoreControlStyle where Self == ProminentPickerSubscriptionStoreControlStyle {
    public static var prominentPicker: ProminentPickerSubscriptionStoreControlStyle { .init() }
}
extension SubscriptionStoreControlStyle where Self == CompactPickerSubscriptionStoreControlStyle {
    public static var compactPicker: CompactPickerSubscriptionStoreControlStyle { .init() }
}
extension SubscriptionStoreControlStyle where Self == PagedPickerSubscriptionStoreControlStyle {
    public static var pagedPicker: PagedPickerSubscriptionStoreControlStyle { .init() }
}
extension SubscriptionStoreControlStyle where Self == PagedProminentPickerSubscriptionStoreControlStyle {
    public static var pagedProminentPicker: PagedProminentPickerSubscriptionStoreControlStyle { .init() }
}

// MARK: - Control background

/// The background behind a subscription store's controls.
public struct SubscriptionStoreControlBackground: Hashable, Sendable {
    package let name: String
    /// The platform's choice.
    public static let automatic = SubscriptionStoreControlBackground(name: "automatic")
    /// A gradient of material behind the controls.
    public static let gradientMaterial = SubscriptionStoreControlBackground(name: "gradientMaterial")
    /// A gradient of material that appears once the store scrolls under the controls.
    public static let gradientMaterialOnScroll = SubscriptionStoreControlBackground(name: "gradientMaterialOnScroll")
}

// MARK: - Option group styles

/// A type that sets how a subscription store shows its option groups.
public protocol SubscriptionOptionGroupStyle {}

/// The platform's choice of option group style.
public struct AutomaticSubscriptionOptionGroupStyle: SubscriptionOptionGroupStyle {
    public init() {}
}

/// Each option group as a link to its own page of plans.
public struct LinksSubscriptionOptionGroupStyle: SubscriptionOptionGroupStyle {
    public init() {}
}

/// The option groups as tabs.
public struct TabsSubscriptionOptionGroupStyle: SubscriptionOptionGroupStyle {
    public init() {}
}

extension SubscriptionOptionGroupStyle where Self == AutomaticSubscriptionOptionGroupStyle {
    public static var automatic: AutomaticSubscriptionOptionGroupStyle { .init() }
}
extension SubscriptionOptionGroupStyle where Self == LinksSubscriptionOptionGroupStyle {
    public static var links: LinksSubscriptionOptionGroupStyle { .init() }
}
extension SubscriptionOptionGroupStyle where Self == TabsSubscriptionOptionGroupStyle {
    public static var tabs: TabsSubscriptionOptionGroupStyle { .init() }
}

// MARK: - Modifiers

extension View {
    /// Sets how subscription stores inside this view show their plans. No plan loads on the web.
    nonisolated public func subscriptionStoreControlStyle<S: SubscriptionStoreControlStyle>(_ style: S) -> some View { self }

    /// Sets how subscription stores inside this view show their plans, and where.
    nonisolated public func subscriptionStoreControlStyle<S: SubscriptionStoreControlStyle>(_ style: S, placement: S.Placement) -> some View { self }

    /// Sets the background behind the controls of subscription stores inside this view.
    nonisolated public func subscriptionStoreControlBackground(_ background: SubscriptionStoreControlBackground) -> some View { self }

    /// Sets how subscription stores inside this view show their option groups.
    nonisolated public func subscriptionStoreOptionGroupStyle<S: SubscriptionOptionGroupStyle>(_ style: S) -> some View { self }
}

extension StoreContent {
    /// Sets how this content's plans show.
    public func subscriptionStoreControlStyle<S: SubscriptionStoreControlStyle>(_ style: S) -> some StoreContent { self }

    /// Sets how this content's plans show, and where.
    public func subscriptionStoreControlStyle<S: SubscriptionStoreControlStyle>(_ style: S, placement: S.Placement) -> some StoreContent { self }

    /// Sets the background behind this content's controls.
    public func subscriptionStoreControlBackground(_ background: SubscriptionStoreControlBackground) -> some StoreContent { self }

    /// Sets how this content's option groups show.
    public func subscriptionStoreOptionGroupStyle<S: SubscriptionOptionGroupStyle>(_ style: S) -> some StoreContent { self }

    /// Sets what this content's subscribe button shows.
    public func subscriptionStoreButtonLabel(_ label: SubscriptionStoreButtonLabel) -> some StoreContent { self }

    /// Shows or hides a kind of button for this content.
    public func storeButton(_ visibility: Visibility, for buttonKinds: StoreButtonKind...) -> some StoreContent { self }

    /// Sets the background of this content's plans in a picker.
    public func subscriptionStorePickerItemBackground<S: ShapeStyle>(_ style: S) -> some StoreContent { self }

    /// Sets the background of this content's plans in a picker, in a shape.
    public func subscriptionStorePickerItemBackground<S: ShapeStyle, T: Shape>(_ style: S, in shape: T) -> some StoreContent { self }

    /// Shows or hides the descriptions of this content's plans.
    public func productDescription(_ visibility: Visibility) -> some StoreContent { self }
}
