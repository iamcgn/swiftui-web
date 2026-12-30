// UIButton looks (uk-button): custom titles, image placements, subtitles, the button sizes,
// the pressed and disabled looks and configuration update handlers. Sizes against the
// simulator are in UIKitGoldenFrameTests (uikit/button/looks).
import Testing
import UIKit
@testable import UIKitWebCore

@Suite @MainActor struct ButtonLooksTests {
    private func scene() -> UIKitScene {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 320, height: 400), scale: 2)
        scene.textEngine = try! Goldens.textEngine()
        return scene
    }

    /// Too pale for the pixel tier's threshold: Apple's (209, 233, 255) and (0, 36, 64).
    @Test func aTintedButtonsFillIsStrongerInTheDark() {
        for (style, alpha) in [(UIUserInterfaceStyle.light, 46.0 / 255), (.dark, 64.0 / 255)] {
            let scene = scene()
            let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
            window.overrideUserInterfaceStyle = style
            let button = UIButton(configuration: .tinted())
            button.frame = CGRect(x: 20, y: 20, width: 80, height: 40)
            let root = UIViewController()
            window.rootViewController = root
            root.view.addSubview(button)
            window.makeKeyAndVisible()
            scene.layout(in: CGSize(width: 320, height: 400))
            let fills: [RGBA] = scene.render(scale: 2).commands.compactMap {
                switch $0 {
                case .fillPath(_, let color, _): color
                case .fillRRect(_, _, let color): color
                default: nil
                }
            }
            #expect(fills.contains(UIColor.systemBlue.rgba(for: style).multiplyingAlpha(by: alpha)), "\(fills)")
        }
    }

    @Test func customAndSystemButtonsSizeToTheirTitles() {
        _ = scene()
        let custom = UIButton(type: .custom)
        custom.setTitle("Custom", for: .normal)
        #expect(custom.titleLabel?.font.pointSize == 18)
        #expect(custom.intrinsicContentSize == CGSize(width: 63, height: 34))
        let heart = UIButton(type: .system)
        heart.setImage(UIImage(systemName: "heart"), for: .normal)
        heart.setTitle("Heart", for: .normal)
        heart.sizeToFit()
        #expect(heart.frame.size == CGSize(width: 65.5, height: 23.5))
        heart.layoutSubviews()
        #expect(heart.imageView?.frame.minX == 2 + 0.75 && heart.titleLabel?.frame.minX == 27)
    }

    /// A scene measuring with the synthetic engine (the strings below are not in the goldens).
    private func syntheticScene() -> UIKitScene {
        let scene = scene()
        scene.textEngine = SyntheticTextEngine()
        return scene
    }

    @Test func attributedTitlesWinAndKeepTheirRuns() {
        _ = syntheticScene()
        let button = UIButton(type: .system)
        button.setTitle("Plain", for: .normal)
        let plainWidth = button.intrinsicContentSize.width
        let title = NSMutableAttributedString(string: "Bold", attributes: [.font: UIFont.boldSystemFont(ofSize: 22), .foregroundColor: UIColor.systemRed])
        title.append(NSAttributedString(string: " text"))
        button.setAttributedTitle(title, for: .normal)
        // The attributed title wins over the plain one, and its string is the current title.
        #expect(button.currentAttributedTitle?.string == "Bold text")
        #expect(button.currentTitle == "Bold text")
        #expect(button.titleLabel?.attributedText?.string == "Bold text")
        // The first run's font does not replace the button's title font.
        #expect(button.titleLabel?.font.pointSize == 15)
        let runs = button.titleLabel?.runs ?? []
        #expect(runs.map(\.text) == ["Bold", " text"])
        #expect(runs.first?.font.pointSize == 22 && runs.last?.font.pointSize == 15)
        // The plain run has no colour of its own: it draws in the state's title colour.
        #expect(runs.last?.color == nil && button.titleLabel?.textColor == button.currentTitleColor)
        #expect(button.intrinsicContentSize.width > plainWidth)
        // A state with neither shows the normal state's attributed title...
        #expect(button.attributedTitle(for: .highlighted)?.string == "Bold text")
        // ...and a state with its own plain title shows that.
        button.setTitle("Chosen", for: .selected)
        #expect(button.attributedTitle(for: .selected) == nil)
        button.isSelected = true
        #expect(button.titleLabel?.text == "Chosen" && button.titleLabel?.attributedText == nil)
        button.isSelected = false
        #expect(button.titleLabel?.text == "Bold text")
        // Taking the attributed title away brings the plain title back.
        button.setAttributedTitle(nil, for: .normal)
        #expect(button.titleLabel?.text == "Plain" && button.titleLabel?.attributedText == nil)
    }

    @Test func anActivityIndicatorTakesTheImagesPlace() {
        _ = syntheticScene()
        var configuration = UIButton.Configuration.filled()
        configuration.title = "Upload"
        configuration.image = UIImage(systemName: "arrow.up")
        configuration.imagePadding = 6
        let button = UIButton(configuration: configuration)
        button.sizeToFit()
        let withImage = button.frame.size
        configuration.showsActivityIndicator = true
        button.configuration = configuration
        button.sizeToFit()
        button.layoutSubviews()
        let indicators = button.subviews.compactMap { $0 as? UIActivityIndicatorView }
        #expect(indicators.count == 1)
        guard let indicator = indicators.first else { return }
        #expect(indicator.isAnimating && !indicator.isHidden)
        #expect(button.imageView?.isHidden == true)
        #expect(indicator.color == button.currentTitleColor)
        // A 20-point spinner sits where the image was, before the title and its padding.
        #expect(indicator.frame.size == CGSize(width: 20, height: 20))
        if let title = button.titleLabel {
            #expect(abs(indicator.frame.maxX + 6 - title.frame.minX) < 0.01)
        }
        #expect(button.frame.size.width < withImage.width)   // the 28-wide symbol slot gives way to 20
        // Turning it off brings the image back.
        configuration.showsActivityIndicator = false
        button.configuration = configuration
        #expect(button.subviews.compactMap { $0 as? UIActivityIndicatorView }.isEmpty)
        #expect(button.imageView?.isHidden == false && !indicator.isAnimating)
    }

    @Test func preferredSymbolConfigurationsByState() {
        _ = scene()
        let delete = UIButton(type: .custom)
        delete.setImage(UIImage(systemName: "delete.left"), for: .normal)
        #expect(delete.currentPreferredSymbolConfiguration == nil)
        delete.sizeToFit()
        let plain = delete.frame.size
        // The keyboard's delete key: a 22-point regular glyph.
        delete.setPreferredSymbolConfiguration(.init(pointSize: 22, weight: .regular), forImageIn: .normal)
        #expect(delete.preferredSymbolConfigurationForImage(in: .normal)?.pointSize == 22)
        #expect(delete.preferredSymbolConfigurationForImage(in: .highlighted)?.pointSize == 22)
        #expect(delete.imageView?.image?.symbolConfiguration?.weight == .regular)
        delete.sizeToFit()
        delete.layoutSubviews()
        #expect(delete.frame.width > plain.width)
        #expect(delete.imageView!.frame.width == 26.5 && delete.imageView!.frame.height == 24.5)
        // A state's own configuration wins in that state.
        delete.setPreferredSymbolConfiguration(.init(weight: .bold), forImageIn: .highlighted)
        delete.isHighlighted = true
        #expect(delete.currentPreferredSymbolConfiguration?.weight == .bold)
        #expect(delete.imageView?.image?.symbolConfiguration?.weight == .bold)
        delete.isHighlighted = false
        #expect(delete.imageView?.image?.symbolConfiguration?.weight == .regular)
        // Clearing it draws the image's own again.
        delete.setPreferredSymbolConfiguration(nil, forImageIn: .normal)
        delete.setPreferredSymbolConfiguration(nil, forImageIn: .highlighted)
        #expect(delete.imageView?.image?.symbolConfiguration == nil)
    }

    @Test func imagePlacementsAndSubtitles() {
        _ = scene()
        var configuration = UIButton.Configuration.gray()
        configuration.title = "Star"
        configuration.image = UIImage(systemName: "star")
        configuration.imagePadding = 6
        let leading = UIButton(configuration: configuration)
        leading.sizeToFit()
        leading.layoutSubviews()
        #expect(leading.frame.size == CGSize(width: 89.5, height: 40.5))
        #expect(leading.imageView!.frame.minX < leading.titleLabel!.frame.minX)
        configuration.imagePlacement = .trailing
        let trailing = UIButton(configuration: configuration)
        trailing.sizeToFit()
        trailing.layoutSubviews()
        #expect(trailing.frame.size == CGSize(width: 89.5, height: 40.5) && trailing.imageView!.frame.minX > trailing.titleLabel!.frame.maxX)
        configuration.imagePlacement = .top
        let top = UIButton(configuration: configuration)
        top.sizeToFit()
        top.layoutSubviews()
        #expect(top.frame.size == CGSize(width: 55.5, height: 66.5) && top.imageView!.frame.maxY <= top.titleLabel!.frame.minY)
        configuration.imagePlacement = .bottom
        let bottom = UIButton(configuration: configuration)
        bottom.sizeToFit()
        bottom.layoutSubviews()
        #expect(bottom.imageView!.frame.minY >= bottom.titleLabel!.frame.maxY)
        // A subtitle in the footnote under a leading-aligned title.
        var filled = UIButton.Configuration.filled()
        filled.title = "Title"
        filled.subtitle = "Subtitle"
        let subtitled = UIButton(configuration: filled)
        subtitled.sizeToFit()
        subtitled.layoutSubviews()
        #expect(subtitled.frame.size == CGSize(width: 71, height: 62.5))
        #expect(subtitled.titleLabel?.frame.minX == 12 && subtitled.subtitleLabel.frame.minX == 12)
        #expect(subtitled.subtitleLabel.font.pointSize == 13 && subtitled.subtitleLabel.text == "Subtitle")
    }

    @Test func buttonSizesChangeFontsAndInsets() {
        _ = scene()
        func button(_ size: UIButton.Configuration.Size, _ title: String) -> UIButton {
            var configuration = UIButton.Configuration.gray()
            configuration.title = title
            configuration.buttonSize = size
            let button = UIButton(configuration: configuration)
            button.sizeToFit()
            return button
        }
        #expect(button(.mini, "Mini").frame.size == CGSize(width: 48.5, height: 33))
        #expect(button(.small, "Small").frame.size == CGSize(width: 57.5, height: 33))
        #expect(button(.medium, "Small").frame.size == CGSize(width: 65.5, height: 40.5))
        #expect(button(.large, "Large").frame.size == CGSize(width: 83.5, height: 56.5))
        #expect(button(.small, "Small").titleLabel?.font.pointSize == 15 && button(.large, "Large").titleLabel?.font.pointSize == 17)
    }

    @Test func pressedDisabledAndUpdateHandlers() {
        _ = scene()
        var configuration = UIButton.Configuration.filled()
        configuration.title = "Go"
        let button = UIButton(configuration: configuration)
        var updates: [String] = []
        button.configurationUpdateHandler = { button in updates.append(button.isHighlighted ? "pressed" : button.isEnabled ? "normal" : "disabled") }
        #expect(updates == ["normal"])
        button.isHighlighted = true
        #expect(updates.last == "pressed" && button.currentTitleColor == .white)
        button.isHighlighted = false
        button.isEnabled = false
        #expect(updates.last == "disabled" && button.currentTitleColor == .tertiaryLabel)
        button.automaticallyUpdatesConfiguration = false
        button.isEnabled = true
        #expect(updates.last == "disabled")
        button.setNeedsUpdateConfiguration()
        #expect(updates.last == "normal")
        // The gray style's title is the label colour; a base foreground colour wins.
        var gray = UIButton.Configuration.gray()
        gray.title = "Gray"
        #expect(UIButton(configuration: gray).currentTitleColor == .label)
        gray.baseForegroundColor = .systemRed
        #expect(UIButton(configuration: gray).currentTitleColor == .systemRed)
        #expect(gray.updated(for: button).title == "Gray")
    }
}
