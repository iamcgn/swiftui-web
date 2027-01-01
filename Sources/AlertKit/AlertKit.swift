// AlertKit's web version (decision 0029): the SwiftUI alert library EhPanda pins (rebeloper's
// AlertKit, through its fork EhPanda-Team/AlertKit, which is gone from GitHub). A manager the app
// keeps as a state object shows a system alert, an action sheet or a custom alert card.
import SwiftUI

/// A button of a custom alert: its label and what pressing it does.
public struct AlertButton {
    public enum Role { case regular, cancel, destructive }
    public let role: Role
    let label: AnyView
    let action: () -> Void

    public static func regular<Content: View>(@ViewBuilder content: () -> Content, action: @escaping () -> Void = {}) -> AlertButton {
        AlertButton(role: .regular, label: AnyView(content()), action: action)
    }
    public static func cancel<Content: View>(@ViewBuilder content: () -> Content, action: @escaping () -> Void = {}) -> AlertButton {
        AlertButton(role: .cancel, label: AnyView(content()), action: action)
    }
    public static func destructive<Content: View>(@ViewBuilder content: () -> Content, action: @escaping () -> Void = {}) -> AlertButton {
        AlertButton(role: .destructive, label: AnyView(content()), action: action)
    }
}

/// AlertKit's other spelling of a custom alert's button.
public typealias CustomAlertButton = AlertButton

/// Shows and dismisses one custom alert.
@MainActor
public final class CustomAlertManager: ObservableObject {
    @Published public var isPresented = false
    public init() {}
    public func show() { isPresented = true }
    public func dismiss() { isPresented = false }
}

/// What a system alert or action sheet shows.
public enum AlertType {
    case info(title: String = "", message: String = "")
    case success(title: String = "", message: String = "")
    case error(title: String = "", message: String = "")
}

/// Shows system alerts and action sheets for the views that use it.
@MainActor
public final class AlertManager: ObservableObject {
    @Published public var isPresented = false
    @Published public var isActionSheetPresented = false
    var alert: Alert?
    var actionSheet: ActionSheet?

    public init() {}

    /// Shows an alert with one dismiss button.
    public func show(dismiss type: AlertType) {
        let (title, message) = Self.text(of: type)
        alert = Alert(title: Text(title), message: Text(message), dismissButton: .default(Text("OK")))
        isPresented = true
    }
    /// Shows an alert with a primary and a secondary button.
    public func show(primarySecondary type: AlertType, primaryButton: Alert.Button, secondaryButton: Alert.Button) {
        let (title, message) = Self.text(of: type)
        alert = Alert(title: Text(title), message: Text(message), primaryButton: primaryButton, secondaryButton: secondaryButton)
        isPresented = true
    }
    /// Shows an action sheet.
    public func showActionSheet(title: String, message: String? = nil, buttons: [ActionSheet.Button]) {
        actionSheet = ActionSheet(title: Text(title), message: message.map(Text.init), buttons: buttons)
        isActionSheetPresented = true
    }
    public func dismiss() {
        isPresented = false
        isActionSheetPresented = false
    }

    private static func text(of type: AlertType) -> (String, String) {
        switch type {
        case .info(let title, let message), .success(let title, let message), .error(let title, let message): (title, message)
        }
    }
}

extension View {
    /// Lets `manager` show system alerts and action sheets over this view.
    public func uses(_ manager: AlertManager) -> some View {
        modifier(AlertManagerModifier(manager: manager))
    }

    /// A custom alert card over this view, shown while `manager` says so: the content, then the
    /// buttons in a row, each of which dismisses the alert after its action. The card is
    /// `widthFactor` of the view's width wide, over a black dimming of `backgroundOpacity`
    /// (EhPanda's page-jump alert passes both).
    public func customAlert<AlertContent: View>(manager: CustomAlertManager, widthFactor: CGFloat = 0.75,
                                                backgroundOpacity: Double = 0.2,
                                                @ViewBuilder content: @escaping () -> AlertContent,
                                                buttons: [AlertButton]) -> some View {
        modifier(CustomAlertModifier(manager: manager, widthFactor: widthFactor, backgroundOpacity: backgroundOpacity,
                                     alertContent: { AnyView(content()) }, buttons: buttons))
    }
}

struct AlertManagerModifier: ViewModifier {
    @ObservedObject var manager: AlertManager
    func body(content: Content) -> some View {
        content
            .alert(isPresented: $manager.isPresented) { manager.alert ?? Alert(title: Text("")) }
            .actionSheet(isPresented: $manager.isActionSheetPresented) { manager.actionSheet ?? ActionSheet(title: Text("")) }
    }
}

struct CustomAlertModifier: ViewModifier {
    @ObservedObject var manager: CustomAlertManager
    let widthFactor: CGFloat
    let backgroundOpacity: Double
    let alertContent: () -> AnyView
    let buttons: [AlertButton]

    func body(content: Content) -> some View {
        ZStack {
            content
            if manager.isPresented {
                Color.black.opacity(backgroundOpacity).ignoresSafeArea()
                GeometryReader { proxy in
                    card.frame(width: max(0, proxy.size.width * widthFactor))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .transition(.scale(scale: 1.1).combined(with: .opacity))
            }
        }
    }

    private var card: some View {
        VStack(spacing: 0) {
            alertContent().padding()
            Divider()
            HStack(spacing: 0) {
                ForEach(buttons.indices, id: \.self) { index in
                    if index > 0 { Divider() }
                    button(buttons[index])
                }
            }
            .frame(height: 44)
        }
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func button(_ button: AlertButton) -> some View {
        Button {
            button.action()
            manager.dismiss()
        } label: {
            button.label.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundColor(button.role == .destructive ? .red : .accentColor)
        .font(button.role == .cancel ? .body.bold() : .body)
    }
}
