// StoreKit's SwiftUI views and modifiers: product and store views, the subscription store, the
// review prompt action, entitlement tasks and the App Store sheets. With no products on the web,
// a product view shows its product as unavailable (a custom `ProductViewStyle` gets that state),
// a store lists its products that way, the subscription store shows its marketing content over
// a note that subscriptions are unavailable, and the sheets close as soon as they open. They are
// stubs only in a browser and the desktop app, since neither can reach the App Store: a view or
// task that asks it warns once in the console (`_WebStub`) and shows or answers as above.
#if os(WASI)
import WebFoundation
#else
import Foundation
import WebFoundation   // _WebStub
#endif
import SwiftUI

// MARK: - Review prompt

/// Asks for an App Store rating. The web has no rating prompt, so calling it shows nothing.
public struct RequestReviewAction: Sendable {
    nonisolated init() {}
    @MainActor public func callAsFunction() {
        // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
        _WebStub.used("RequestReviewAction.callAsFunction()", "no rating prompt shows")
    }
}

private struct RequestReviewKey: EnvironmentKey {
    static let defaultValue = RequestReviewAction()
}

extension EnvironmentValues {
    /// The action that asks for an App Store rating.
    public var requestReview: RequestReviewAction { self[RequestReviewKey.self] }
}

// MARK: - Entitlement tasks

/// The state of a task that loads the customer's entitlements.
public enum EntitlementTaskState<State> {
    case loading
    case failure(any Error)
    case success(State)

    /// The loaded value, or nil while loading or after a failure.
    public var value: State? {
        if case .success(let value) = self { return value }
        return nil
    }

    /// The state with its loaded value transformed; a thrown error becomes a failure.
    public func map<T>(_ transform: (State) async throws -> T) async -> EntitlementTaskState<T> {
        switch self {
        case .loading: return .loading
        case .failure(let error): return .failure(error)
        case .success(let value):
            do { return .success(try await transform(value)) } catch { return .failure(error) }
        }
    }
}

extension EntitlementTaskState: Sendable where State: Sendable {}

// MARK: - Product views

/// The properties of a product view, for a custom `ProductViewStyle`.
public struct ProductViewStyleConfiguration {
    /// The product's icon.
    public struct Icon: View {
        package let content: AnyView
        package init(_ content: AnyView) { self.content = content }
        public var body: some View { content }
    }

    public let productID: Product.ID
    /// The product, once loaded; on the web it never loads.
    public let product: Product?
    public let state: Product.TaskState
    public let hasCurrentEntitlement: Bool
    public let icon: Icon
    /// Whether the view shows the product's description, as `productDescription(_:)` set it.
    public internal(set) var descriptionVisibility: Visibility = .automatic

    /// Starts buying the product. There is no product to buy on the web, so nothing happens.
    public func purchase() {
        // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
        _WebStub.used("ProductViewStyleConfiguration.purchase()", "nothing happens: there is no product to buy")
    }
    public func purchase(options: Set<Product.PurchaseOption>) {
        // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
        _WebStub.used("ProductViewStyleConfiguration.purchase()", "nothing happens: there is no product to buy")
    }
}

/// A type that sets the look of the product views in a view hierarchy.
@MainActor @preconcurrency
public protocol ProductViewStyle {
    associatedtype Body: View
    @ViewBuilder func makeBody(configuration: Self.Configuration) -> Self.Body
    typealias Configuration = ProductViewStyleConfiguration
}

extension ProductViewStyle {
    @MainActor
    func makeBodyErased(_ configuration: Configuration) -> AnyView {
        AnyView(makeBody(configuration: configuration))
    }
}

private struct ProductViewStyleKey: EnvironmentKey {
    nonisolated(unsafe) static let defaultValue: (any ProductViewStyle)? = nil
}

extension EnvironmentValues {
    var _productViewStyle: (any ProductViewStyle)? {
        get { self[ProductViewStyleKey.self] }
        set { self[ProductViewStyleKey.self] = newValue }
    }
}

/// The standard product view: the icon beside the product's name, description and price, or
/// the product's state while it isn't there.
struct _StandardProductBody: View {
    enum Size { case compact, regular, large }
    let configuration: ProductViewStyleConfiguration
    let size: Size

    var body: some View {
        if size == .large {
            VStack(spacing: 8) {
                configuration.icon
                details
            }
        } else {
            HStack(spacing: size == .compact ? 8 : 12) {
                configuration.icon
                details
                Spacer(minLength: 0)
            }
        }
    }

    private var showsDescription: Bool {
        switch configuration.descriptionVisibility {
        case .hidden: false
        case .visible: true
        default: size != .compact
        }
    }

    @ViewBuilder private var details: some View {
        if let product = configuration.product {
            VStack(alignment: .leading, spacing: 2) {
                Text(product.displayName).font(.headline)
                if showsDescription, !product.description.isEmpty {
                    Text(product.description).font(.subheadline).foregroundStyle(.secondary)
                }
                Text(product.displayPrice).font(.subheadline)
            }
        } else if case .loading = configuration.state {
            ProgressView()
        } else {
            Text("Unavailable").font(.subheadline).foregroundStyle(.secondary)
        }
    }
}

/// The default product view style, based on where the view is.
public struct AutomaticProductViewStyle {
    @preconcurrency nonisolated public init() {}
}
extension AutomaticProductViewStyle: ProductViewStyle {
    public func makeBody(configuration: Configuration) -> some View { _StandardProductBody(configuration: configuration, size: .regular) }
}

/// A compact product view style.
public struct CompactProductViewStyle {
    @preconcurrency nonisolated public init() {}
}
extension CompactProductViewStyle: ProductViewStyle {
    public func makeBody(configuration: Configuration) -> some View { _StandardProductBody(configuration: configuration, size: .compact) }
}

/// The regular product view style.
public struct RegularProductViewStyle {
    @preconcurrency nonisolated public init() {}
}
extension RegularProductViewStyle: ProductViewStyle {
    public func makeBody(configuration: Configuration) -> some View { _StandardProductBody(configuration: configuration, size: .regular) }
}

/// A large product view style, the icon above the details.
public struct LargeProductViewStyle {
    @preconcurrency nonisolated public init() {}
}
extension LargeProductViewStyle: ProductViewStyle {
    public func makeBody(configuration: Configuration) -> some View { _StandardProductBody(configuration: configuration, size: .large) }
}

extension ProductViewStyle where Self == AutomaticProductViewStyle {
    public static var automatic: AutomaticProductViewStyle { AutomaticProductViewStyle() }
}
extension ProductViewStyle where Self == CompactProductViewStyle {
    public static var compact: CompactProductViewStyle { CompactProductViewStyle() }
}
extension ProductViewStyle where Self == RegularProductViewStyle {
    public static var regular: RegularProductViewStyle { RegularProductViewStyle() }
}
extension ProductViewStyle where Self == LargeProductViewStyle {
    public static var large: LargeProductViewStyle { LargeProductViewStyle() }
}

/// Shows a product's style from the environment, or the automatic style.
struct _ProductViewBody: View {
    @Environment(\._productViewStyle) private var style
    @Environment(\._productDescriptionVisibility) private var descriptionVisibility
    let base: ProductViewStyleConfiguration

    init(configuration: ProductViewStyleConfiguration) { base = configuration }

    private var configuration: ProductViewStyleConfiguration {
        var configuration = base
        configuration.descriptionVisibility = descriptionVisibility
        return configuration
    }

    var body: some View {
        if let style {
            style.makeBodyErased(configuration)
        } else {
            _StandardProductBody(configuration: configuration, size: .regular)
        }
    }
}

/// A view that shows a product and lets the customer buy it. On the web the product doesn't
/// load, so the view shows it as unavailable with its placeholder icon.
public struct ProductView<Icon: View, PlaceholderIcon: View>: View {
    private let configuration: ProductViewStyleConfiguration
    /// Whether the environment's product view style draws the view (not for a view made from a
    /// style's own configuration, which draws in the standard style).
    private var styled = true

    private init(id: Product.ID, product: Product?, icon: AnyView) {
        if product == nil {
            // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
            _WebStub.used("ProductView(id:)", "the product never loads: the view shows it as unavailable")
        }
        configuration = ProductViewStyleConfiguration(
            productID: id, product: product, state: product.map { .success($0) } ?? .unavailable,
            hasCurrentEntitlement: false, icon: ProductViewStyleConfiguration.Icon(icon))
    }

    public init(id productID: Product.ID, prefersPromotionalIcon: Bool = false,
                @ViewBuilder icon: () -> Icon, @ViewBuilder placeholderIcon: () -> PlaceholderIcon) {
        self.init(id: productID, product: nil, icon: AnyView(placeholderIcon()))
    }

    public init(_ product: Product, prefersPromotionalIcon: Bool = false, @ViewBuilder icon: () -> Icon) where PlaceholderIcon == EmptyView {
        self.init(id: product.id, product: product, icon: AnyView(icon()))
    }

    /// A product's view whose icon follows loading its promotional icon. No product has one on
    /// the web, so the icon is drawn for `.unavailable`.
    public init(_ product: Product, @ViewBuilder icon: (ProductIconPhase) -> Icon) where PlaceholderIcon == EmptyView {
        self.init(id: product.id, product: product, icon: AnyView(icon(.unavailable)))
    }

    /// A product's view by its identifier, whose icon follows loading its promotional icon. The
    /// product never loads on the web, so the placeholder icon is drawn.
    public init(id productID: Product.ID, @ViewBuilder icon: (ProductIconPhase) -> Icon,
                @ViewBuilder placeholderIcon: () -> PlaceholderIcon) {
        self.init(id: productID, product: nil, icon: AnyView(placeholderIcon()))
    }

    public var body: some View {
        if styled {
            _ProductViewBody(configuration: configuration)
        } else {
            _StandardProductBody(configuration: configuration, size: .regular)
        }
    }
}

extension ProductView where Icon == ProductViewStyleConfiguration.Icon, PlaceholderIcon == EmptyView {
    /// The standard product view for a custom style's configuration (a style that draws its
    /// own loading and purchase states and falls back to the system's otherwise, RevenueCat's
    /// debug screen).
    public init(_ configuration: ProductViewStyleConfiguration) {
        self.configuration = configuration
        styled = false
    }
}

extension ProductView where PlaceholderIcon == EmptyView {
    public init(id productID: Product.ID, prefersPromotionalIcon: Bool = false, @ViewBuilder icon: () -> Icon) {
        self.init(id: productID, product: nil, icon: AnyView(EmptyView()))
    }
}

extension ProductView where Icon == EmptyView, PlaceholderIcon == EmptyView {
    public init(id productID: Product.ID, prefersPromotionalIcon: Bool = false) {
        self.init(id: productID, product: nil, icon: AnyView(EmptyView()))
    }

    public init(_ product: Product, prefersPromotionalIcon: Bool = false) {
        self.init(id: product.id, product: product, icon: AnyView(EmptyView()))
    }
}

extension View {
    /// Sets the style of the product views in this view.
    nonisolated public func productViewStyle<S: ProductViewStyle>(_ style: S) -> some View {
        environment(\._productViewStyle, style)
    }
}

// MARK: - Store views

/// A store of products. On the web none load, so each shows as unavailable.
public struct StoreView<Icon: View, PlaceholderIcon: View>: View {
    private struct Item: Identifiable {
        let id: Product.ID
        let product: Product?
    }
    private let items: [Item]
    private let icon: (Product, ProductIconPhase) -> Icon
    private let placeholderIcon: PlaceholderIcon

    public init(ids: some Collection<Product.ID>, prefersPromotionalIcon: Bool = false,
                @ViewBuilder icon: @escaping (Product) -> Icon, @ViewBuilder placeholderIcon: () -> PlaceholderIcon) {
        // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
        _WebStub.used("StoreView(ids:)", "no product loads: each shows as unavailable")
        items = ids.map { Item(id: $0, product: nil) }
        self.icon = { product, _ in icon(product) }
        self.placeholderIcon = placeholderIcon()
    }

    public init(products: some Collection<Product>, prefersPromotionalIcon: Bool = false,
                @ViewBuilder icon: @escaping (Product) -> Icon, @ViewBuilder placeholderIcon: () -> PlaceholderIcon) {
        items = products.map { Item(id: $0.id, product: $0) }
        self.icon = { product, _ in icon(product) }
        self.placeholderIcon = placeholderIcon()
    }

    /// A store whose icons follow loading each product's promotional icon (none loads on the web).
    public init(ids: some Collection<Product.ID>, @ViewBuilder icon: @escaping (Product, ProductIconPhase) -> Icon,
                @ViewBuilder placeholderIcon: () -> PlaceholderIcon) {
        // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
        _WebStub.used("StoreView(ids:)", "no product loads: each shows as unavailable")
        items = ids.map { Item(id: $0, product: nil) }
        self.icon = icon
        self.placeholderIcon = placeholderIcon()
    }

    public var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ForEach(items) { item in
                    if let product = item.product {
                        ProductView(product) { (phase: ProductIconPhase) in icon(product, phase) }
                    } else {
                        ProductView(id: item.id, icon: { EmptyView() }, placeholderIcon: { placeholderIcon })
                    }
                }
            }
            .padding()
        }
    }
}

extension StoreView where PlaceholderIcon == EmptyView {
    /// A store of products whose icons follow loading each one's promotional icon.
    public init(products: some Collection<Product>, @ViewBuilder icon: @escaping (Product, ProductIconPhase) -> Icon) {
        items = products.map { Item(id: $0.id, product: $0) }
        self.icon = icon
        placeholderIcon = EmptyView()
    }

    public init(ids: some Collection<Product.ID>, prefersPromotionalIcon: Bool = false, @ViewBuilder icon: @escaping (Product) -> Icon) {
        self.init(ids: ids, prefersPromotionalIcon: prefersPromotionalIcon, icon: icon, placeholderIcon: { EmptyView() })
    }

    public init(products: some Collection<Product>, prefersPromotionalIcon: Bool = false, @ViewBuilder icon: @escaping (Product) -> Icon) {
        self.init(products: products, prefersPromotionalIcon: prefersPromotionalIcon, icon: icon, placeholderIcon: { EmptyView() })
    }
}

extension StoreView where Icon == EmptyView, PlaceholderIcon == EmptyView {
    public init(ids: some Collection<Product.ID>, prefersPromotionalIcon: Bool = false) {
        self.init(ids: ids, prefersPromotionalIcon: prefersPromotionalIcon, icon: { _ in EmptyView() }, placeholderIcon: { EmptyView() })
    }

    public init(products: some Collection<Product>, prefersPromotionalIcon: Bool = false) {
        self.init(products: products, prefersPromotionalIcon: prefersPromotionalIcon, icon: { _ in EmptyView() }, placeholderIcon: { EmptyView() })
    }
}

/// A store of a subscription group's plans. On the web no plan loads, so the view shows its
/// marketing content over a note that subscriptions are unavailable.
public struct SubscriptionStoreView<Content: View>: View {
    private let content: Content

    public init(groupID: String, visibleRelationships: Product.SubscriptionRelationship = .all, @ViewBuilder marketingContent: () -> Content) {
        // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
        _WebStub.used("SubscriptionStoreView(groupID:)", "no plan loads: the view shows that subscriptions are unavailable")
        content = marketingContent()
    }

    public init(productIDs: some Collection<Product.ID>, @ViewBuilder marketingContent: () -> Content) {
        // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
        _WebStub.used("SubscriptionStoreView(productIDs:)", "no plan loads: the view shows that subscriptions are unavailable")
        content = marketingContent()
    }

    public init(subscriptions: some Collection<Product>, @ViewBuilder marketingContent: () -> Content) {
        // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
        _WebStub.used("SubscriptionStoreView(subscriptions:)", "no plan can be bought: the view shows that subscriptions are unavailable")
        content = marketingContent()
    }

    public var body: some View {
        VStack(spacing: 16) {
            content
            Text("Subscriptions unavailable").font(.subheadline).foregroundStyle(.secondary)
        }
        .padding()
    }
}

extension SubscriptionStoreView where Content == AutomaticSubscriptionStoreMarketingContent {
    public init(groupID: String, visibleRelationships: Product.SubscriptionRelationship = .all) {
        self.init(groupID: groupID, visibleRelationships: visibleRelationships) { AutomaticSubscriptionStoreMarketingContent() }
    }

    public init(productIDs: some Collection<Product.ID>) {
        self.init(productIDs: productIDs) { AutomaticSubscriptionStoreMarketingContent() }
    }

    public init(subscriptions: some Collection<Product>) {
        self.init(subscriptions: subscriptions) { AutomaticSubscriptionStoreMarketingContent() }
    }
}

/// The marketing content of a subscription store given none: the store's own, which on the web,
/// where no plan loads, is nothing.
public struct AutomaticSubscriptionStoreMarketingContent: View {
    public init() {}
    public var body: some View { EmptyView() }
}

/// What a subscription store lists: its plans, grouped into sections or tabs (iOS 18). Custom
/// content is a type whose `body` builds other store content, as a custom view's builds views.
public protocol StoreContent {
    associatedtype Body: StoreContent
    @StoreContentBuilder var body: Body { get }
}

/// The body of primitive store content, which has none (Apple's is `Never`, which is
/// main-actor isolated here as a view).
public enum _NoStoreContent: StoreContent {
    public var body: _NoStoreContent { _NoStoreContent.primitive("_NoStoreContent") }

    /// Stops: primitive content's body is never evaluated. (A function, as a body is built with
    /// the store content builder, which takes no `fatalError()`.)
    public static func primitive(_ type: String) -> _NoStoreContent {
        fatalError("\(type) is primitive store content")
    }
}

/// Builds a subscription store's content from its groups and sections.
@resultBuilder
public enum StoreContentBuilder {
    public static func buildExpression<C: StoreContent>(_ content: C) -> C { content }
    public static func buildBlock() -> EmptyStoreContent { EmptyStoreContent() }
    public static func buildBlock<C: StoreContent>(_ content: C) -> C { content }
    public static func buildBlock<each C: StoreContent>(_ content: repeat each C) -> TupleStoreContent<repeat each C> {
        TupleStoreContent(repeat each content)
    }
    public static func buildOptional<C: StoreContent>(_ content: C?) -> C? { content }
    public static func buildEither<T: StoreContent, F: StoreContent>(first: T) -> _ConditionalStoreContent<T, F> { .init(first: first) }
    public static func buildEither<T: StoreContent, F: StoreContent>(second: F) -> _ConditionalStoreContent<T, F> { .init(second: second) }
    public static func buildLimitedAvailability<C: StoreContent>(_ content: C) -> C { content }
}

extension Optional: StoreContent where Wrapped: StoreContent {
    public var body: _NoStoreContent { _NoStoreContent.primitive("Optional") }
}

/// No store content.
public struct EmptyStoreContent: StoreContent {
    public init() {}
    public var body: _NoStoreContent { _NoStoreContent.primitive("EmptyStoreContent") }
}

/// Several pieces of store content in order.
public struct TupleStoreContent<each C: StoreContent>: StoreContent {
    public let value: (repeat each C)
    public init(_ value: repeat each C) { self.value = (repeat each value) }
    public var body: _NoStoreContent { _NoStoreContent.primitive("TupleStoreContent") }
}

/// One of two pieces of store content, from an `if`/`else`.
public struct _ConditionalStoreContent<T: StoreContent, F: StoreContent>: StoreContent {
    let first: T?
    let second: F?
    init(first: T) { self.first = first; self.second = nil }
    init(second: F) { self.first = nil; self.second = second }
    public var body: _NoStoreContent { _NoStoreContent.primitive("_ConditionalStoreContent") }
}

/// A subscription store's content as its marketing view: its groups list no plan on the web.
public struct SubscriptionStoreContentView<C: StoreContent>: View {
    let content: C
    public var body: some View { EmptyView() }
}

extension SubscriptionStoreView {
    public init<C: StoreContent>(groupID: String, visibleRelationships: Product.SubscriptionRelationship = .all,
                                 @StoreContentBuilder content: () -> C) where Content == SubscriptionStoreContentView<C> {
        self.init(groupID: groupID, visibleRelationships: visibleRelationships) { SubscriptionStoreContentView(content: content()) }
    }

    public init<C: StoreContent>(productIDs: some Collection<Product.ID>, @StoreContentBuilder content: () -> C) where Content == SubscriptionStoreContentView<C> {
        self.init(productIDs: productIDs) { SubscriptionStoreContentView(content: content()) }
    }

    public init<C: StoreContent>(subscriptions: some Collection<Product>, @StoreContentBuilder content: () -> C) where Content == SubscriptionStoreContentView<C> {
        self.init(subscriptions: subscriptions) { SubscriptionStoreContentView(content: content()) }
    }
}

extension ContainerBackgroundPlacement {
    /// The background of a subscription store view.
    public static let subscriptionStore = ContainerBackgroundPlacement("subscriptionStore")
    /// The background of a subscription store's header.
    public static let subscriptionStoreHeader = ContainerBackgroundPlacement("subscriptionStoreHeader")
    /// The background of a subscription store, its full height.
    public static let subscriptionStoreFullHeight = ContainerBackgroundPlacement("subscriptionStoreFullHeight")
}

/// A kind of button a store view shows.
public struct StoreButtonKind: Hashable, Sendable {
    package let name: String
    public static let cancellation = StoreButtonKind(name: "cancellation")
    public static let restorePurchases = StoreButtonKind(name: "restorePurchases")
    public static let redeemCode = StoreButtonKind(name: "redeemCode")
    public static let signIn = StoreButtonKind(name: "signIn")
    public static let policies = StoreButtonKind(name: "policies")
}

/// What the subscribe button of a subscription store shows.
public struct SubscriptionStoreButtonLabel: Hashable, Sendable {
    package let name: String
    public static let automatic = SubscriptionStoreButtonLabel(name: "automatic")
    public static let multiline = SubscriptionStoreButtonLabel(name: "multiline")
    public static let singleLine = SubscriptionStoreButtonLabel(name: "singleLine")
    public static let action = SubscriptionStoreButtonLabel(name: "action")
    public static let displayName = SubscriptionStoreButtonLabel(name: "displayName")
    public static let price = SubscriptionStoreButtonLabel(name: "price")
}

// MARK: - Modifiers

/// Closes a store sheet as soon as it opens: the App Store's sheets have nothing to show on the
/// web.
struct _UnavailableStoreSheet {
    let isPresented: Binding<Bool>
    let closed: () -> Void
}

// The conformance is in an extension so the modifier's initializer stays nonisolated (the
// View modifiers that make it are).
extension _UnavailableStoreSheet: ViewModifier {
    func body(content: Content) -> some View {
        content.onChange(of: isPresented.wrappedValue, initial: true) { _, presented in
            guard presented else { return }
            isPresented.wrappedValue = false
            closed()
        }
    }
}

extension View {
    /// Shows or hides a kind of button in the store views inside this view.
    nonisolated public func storeButton(_ visibility: Visibility, for buttonKinds: StoreButtonKind...) -> some View { self }

    /// Sets the icon of each plan in a subscription store.
    nonisolated public func subscriptionStoreControlIcon<V: View>(@ViewBuilder icon: @escaping (Product, Product.SubscriptionInfo) -> V) -> some View { self }

    /// Sets what a subscription store's subscribe button shows.
    nonisolated public func subscriptionStoreButtonLabel(_ label: SubscriptionStoreButtonLabel) -> some View { self }

    /// Sets the background of the plans in a subscription store's picker.
    nonisolated public func subscriptionStorePickerItemBackground<S: ShapeStyle>(_ style: S) -> some View { self }

    /// Sets the background of the plans in a subscription store's picker, in a shape.
    nonisolated public func subscriptionStorePickerItemBackground<S: ShapeStyle, T: Shape>(_ style: S, in shape: T) -> some View { self }

    /// Sets the destination of a subscription store's terms or privacy policy button.
    nonisolated public func subscriptionStorePolicyDestination(url: URL, for policy: SubscriptionStorePolicyKind) -> some View { self }

    /// Runs an action when a purchase starts in a store view inside this view. No purchase starts
    /// on the web.
    nonisolated public func onInAppPurchaseStart(perform action: (@MainActor (Product) async -> Void)?) -> some View { self }

    /// Runs an action when a purchase ends in a store view inside this view. No purchase starts
    /// on the web.
    nonisolated public func onInAppPurchaseCompletion(
        perform action: (@MainActor (Product, Result<Product.PurchaseResult, any Error>) async -> Void)?
    ) -> some View { self }

    /// Loads the statuses of a subscription group when the view appears. On the web there are
    /// none: the action gets `.success([])`.
    nonisolated public func subscriptionStatusTask(
        for groupID: String, priority: TaskPriority = .medium,
        action: @escaping @MainActor @Sendable (EntitlementTaskState<[Product.SubscriptionInfo.Status]>) async -> Void
    ) -> some View {
        task(priority: priority) {
            // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
            _WebStub.used("View.subscriptionStatusTask(for:priority:action:)", "the action gets .success([])")
            await action(.success([]))
        }
    }

    /// Loads the customer's entitlement to a product when the view appears. On the web there is
    /// none: the action gets `.success(nil)`.
    nonisolated public func currentEntitlementTask(
        for productID: String, priority: TaskPriority = .medium,
        action: @escaping @MainActor @Sendable (EntitlementTaskState<VerificationResult<Transaction>?>) async -> Void
    ) -> some View {
        task(priority: priority) {
            // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
            _WebStub.used("View.currentEntitlementTask(for:priority:action:)", "the action gets .success(nil)")
            await action(.success(nil))
        }
    }

    /// Loads a product when the view appears. No product loads on the web: the action gets
    /// `.unavailable`.
    nonisolated public func storeProductTask(
        for productID: Product.ID, priority: TaskPriority = .medium,
        action: @escaping @MainActor @Sendable (Product.TaskState) async -> Void
    ) -> some View {
        task(priority: priority) {
            // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
            _WebStub.used("View.storeProductTask(for:priority:action:)", "the action gets .unavailable")
            await action(.unavailable)
        }
    }

    /// Loads products when the view appears. None loads on the web: the action gets
    /// `.success([], unavailable:)` with every identifier.
    nonisolated public func storeProductsTask<Identifiers: Collection>(
        for productIDs: Identifiers, priority: TaskPriority = .medium,
        action: @escaping @MainActor @Sendable (Product.CollectionTaskState) async -> Void
    ) -> some View where Identifiers.Element == Product.ID {
        let unavailable = Array(productIDs)
        return task(priority: priority) {
            // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
            _WebStub.used("View.storeProductsTask(for:priority:action:)", "the action gets .success([], unavailable:) with every identifier")
            await action(.success([], unavailable: unavailable))
        }
    }

    /// Chooses the purchase options of store views inside this view. No purchase starts on the
    /// web, so they are never asked for.
    nonisolated public func inAppPurchaseOptions(_ options: ((Product) async -> Set<Product.PurchaseOption>)?) -> some View { self }

    /// Draws a border around product icons in store views inside this view.
    nonisolated public func productIconBorder() -> some View { self }

    /// Sets the style of a subscription store's terms and privacy policy buttons.
    nonisolated public func subscriptionStorePolicyForegroundStyle<S: ShapeStyle>(_ style: S) -> some View { self }

    /// Sets the primary and secondary styles of a subscription store's policy buttons.
    nonisolated public func subscriptionStorePolicyForegroundStyle<S1: ShapeStyle, S2: ShapeStyle>(_ primary: S1, _ secondary: S2) -> some View { self }

    /// Adds a sign-in button to subscription stores inside this view. The store is empty on the
    /// web, so no one signs in through it.
    nonisolated public func subscriptionStoreSignInAction(_ action: (() -> Void)?) -> some View { self }

    /// Sets the view a subscription store's terms or privacy policy button shows.
    nonisolated public func subscriptionStorePolicyDestination<Destination: View>(
        for policy: SubscriptionStorePolicyKind, @ViewBuilder destination: () -> Destination
    ) -> some View { self }

    /// Shows the App Store's subscription management. There is none on the web, so the sheet
    /// closes as soon as it opens.
    nonisolated public func manageSubscriptionsSheet(isPresented: Binding<Bool>) -> some View {
        modifier(_UnavailableStoreSheet(isPresented: isPresented, closed: {
            // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
            _WebStub.used("View.manageSubscriptionsSheet(isPresented:)", "the sheet closes as soon as it opens")
        }))
    }

    nonisolated public func manageSubscriptionsSheet(isPresented: Binding<Bool>, subscriptionGroupID: String) -> some View {
        modifier(_UnavailableStoreSheet(isPresented: isPresented, closed: {
            // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
            _WebStub.used("View.manageSubscriptionsSheet(isPresented:)", "the sheet closes as soon as it opens")
        }))
    }

    /// Shows the App Store's offer code redemption. There is none on the web: the sheet closes
    /// as soon as it opens and the completion gets `StoreKitError.unsupported`.
    nonisolated public func offerCodeRedemption(isPresented: Binding<Bool>,
                                                onCompletion: @escaping (Result<Void, any Error>) -> Void = { _ in }) -> some View {
        modifier(_UnavailableStoreSheet(isPresented: isPresented, closed: {
            // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
            _WebStub.used("View.offerCodeRedemption(isPresented:onCompletion:)", "the sheet closes as soon as it opens and the completion gets StoreKitError.unsupported")
            onCompletion(.failure(StoreKitError.unsupported))
        }))
    }

    /// Shows the App Store's refund request for a transaction. There is none on the web: the
    /// sheet closes as soon as it opens and `onDismiss` gets `.failed`.
    nonisolated public func refundRequestSheet(
        for transactionID: Transaction.ID, isPresented: Binding<Bool>,
        onDismiss: ((Result<Transaction.RefundRequestStatus, Transaction.RefundRequestError>) -> Void)? = nil
    ) -> some View {
        modifier(_UnavailableStoreSheet(isPresented: isPresented, closed: {
            // Stub only (SwiftUI Web): the App Store needs a device signed in to an Apple account, which a page and the desktop app lack.
            _WebStub.used("View.refundRequestSheet(for:isPresented:onDismiss:)", "the sheet closes as soon as it opens and onDismiss gets .failed")
            onDismiss?(.failure(.failed))
        }))
    }
}

/// A policy a subscription store links to.
public struct SubscriptionStorePolicyKind: Hashable, Sendable {
    package let name: String
    public static let termsOfService = SubscriptionStorePolicyKind(name: "termsOfService")
    public static let privacyPolicy = SubscriptionStorePolicyKind(name: "privacyPolicy")
}

// MARK: - Descriptions and placeholder icons

private struct ProductDescriptionVisibilityKey: EnvironmentKey {
    static let defaultValue = Visibility.automatic
}

extension EnvironmentValues {
    var _productDescriptionVisibility: Visibility {
        get { self[ProductDescriptionVisibilityKey.self] }
        set { self[ProductDescriptionVisibilityKey.self] = newValue }
    }
}

extension View {
    /// Shows or hides the product descriptions of the product views in this view.
    nonisolated public func productDescription(_ visibility: Visibility) -> some View {
        environment(\._productDescriptionVisibility, visibility)
    }
}

/// The icon a product view draws while its product loads: a rounded grey square.
public struct AutomaticProductPlaceholderIcon: View {
    public init() {}

    public var body: some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color.secondary.opacity(0.2))
            .frame(width: 44, height: 44)
            .accessibilityHidden(true)
    }
}
