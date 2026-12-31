// TTProgressHUD's web version (decision 0029): the SwiftUI heads-up display EhPanda pins (its fork,
// EhPanda-Team/TTProgressHUD, is gone from GitHub, so the app can't fetch it anywhere). A card
// over the content: a spinner while loading, or a success, warning or error symbol, with a title
// and a caption, hidden on a timer or a tap when its configuration says so.
import SwiftUI

/// What the display shows.
public enum TTProgressHUDType: Hashable, Sendable {
    case loading, success, warning, error
}

/// How the display looks and behaves.
public struct TTProgressHUDConfig: Hashable, Sendable {
    public var type: TTProgressHUDType
    public var title: String?
    public var caption: String?
    public var minSize: CGSize
    public var cornerRadius: CGFloat
    public var backgroundColor: Color
    public var titleForegroundColor: Color
    public var captionForegroundColor: Color
    public var shadowColor: Color
    public var shadowRadius: CGFloat
    public var borderColor: Color
    public var borderWidth: CGFloat
    public var lineWidth: CGFloat
    public var imageViewSize: CGSize
    public var imageViewForegroundColor: Color
    public var successImage: String
    public var warningImage: String
    public var errorImage: String
    public var shouldAutoHide: Bool
    public var allowsTapToHide: Bool
    public var autoHideInterval: TimeInterval
    public var hapticsEnabled: Bool

    public init(type: TTProgressHUDType = .loading, title: String? = nil, caption: String? = nil,
                minSize: CGSize = CGSize(width: 100, height: 100), cornerRadius: CGFloat = 12,
                backgroundColor: Color = .clear, titleForegroundColor: Color = .primary,
                captionForegroundColor: Color = .secondary, shadowColor: Color = .clear, shadowRadius: CGFloat = 0,
                borderColor: Color = .clear, borderWidth: CGFloat = 0, lineWidth: CGFloat = 10,
                imageViewSize: CGSize = CGSize(width: 100, height: 100), imageViewForegroundColor: Color = .primary,
                successImage: String = "checkmark.circle", warningImage: String = "exclamationmark.circle",
                errorImage: String = "xmark.circle", shouldAutoHide: Bool = false, allowsTapToHide: Bool = false,
                autoHideInterval: TimeInterval = 10, hapticsEnabled: Bool = true) {
        self.type = type
        self.title = title
        self.caption = caption
        self.minSize = minSize
        self.cornerRadius = cornerRadius
        self.backgroundColor = backgroundColor
        self.titleForegroundColor = titleForegroundColor
        self.captionForegroundColor = captionForegroundColor
        self.shadowColor = shadowColor
        self.shadowRadius = shadowRadius
        self.borderColor = borderColor
        self.borderWidth = borderWidth
        self.lineWidth = lineWidth
        self.imageViewSize = imageViewSize
        self.imageViewForegroundColor = imageViewForegroundColor
        self.successImage = successImage
        self.warningImage = warningImage
        self.errorImage = errorImage
        self.shouldAutoHide = shouldAutoHide
        self.allowsTapToHide = allowsTapToHide
        self.autoHideInterval = autoHideInterval
        self.hapticsEnabled = hapticsEnabled
    }

    /// The symbol shown for a finished state; nil while loading.
    var symbolName: String? {
        switch type {
        case .loading: nil
        case .success: successImage
        case .warning: warningImage
        case .error: errorImage
        }
    }
}

/// The heads-up display: shown while `isVisible` is true.
public struct TTProgressHUD: View {
    @Binding var isVisible: Bool
    var config: TTProgressHUDConfig

    public init(_ isVisible: Binding<Bool>, config: TTProgressHUDConfig) {
        _isVisible = isVisible
        self.config = config
    }

    public var body: some View {
        if isVisible {
            card
                .onTapGesture { if config.allowsTapToHide { isVisible = false } }
                .task(id: config) {
                    guard config.shouldAutoHide, config.autoHideInterval > 0 else { return }
                    try? await Task.sleep(nanoseconds: UInt64(config.autoHideInterval * 1_000_000_000))
                    if !Task.isCancelled { isVisible = false }
                }
                .transition(.opacity)
                .accessibilityElement(children: .combine)
        }
    }

    private var card: some View {
        VStack(spacing: 8) {
            if let symbol = config.symbolName {
                Image(systemName: symbol)
                    .resizable()
                    .scaledToFit()
                    .foregroundColor(config.imageViewForegroundColor)
                    .frame(width: config.imageViewSize.width / 2, height: config.imageViewSize.height / 2)
            } else {
                ProgressView()
                    .scaleEffect(1.5)
                    .frame(width: config.imageViewSize.width / 2, height: config.imageViewSize.height / 2)
            }
            if let title = config.title {
                Text(title).font(.headline).foregroundColor(config.titleForegroundColor)
                    .multilineTextAlignment(.center)
            }
            if let caption = config.caption {
                Text(caption).font(.subheadline).foregroundColor(config.captionForegroundColor)
                    .multilineTextAlignment(.center)
            }
        }
        .padding()
        .frame(minWidth: config.minSize.width, minHeight: config.minSize.height)
        .background(config.backgroundColor == .clear
                    ? AnyView(Rectangle().fill(.regularMaterial)) : AnyView(config.backgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: config.cornerRadius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: config.cornerRadius, style: .continuous)
            .stroke(config.borderColor, lineWidth: config.borderWidth))
        .shadow(color: config.shadowColor, radius: config.shadowRadius)
    }
}
