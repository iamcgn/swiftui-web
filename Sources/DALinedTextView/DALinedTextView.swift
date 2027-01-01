// DALinedTextView's web version (decision 0029): Daniel Amitay's text view ruled like a notepad,
// which OldOS vendors as Objective-C source for its Notes app and reaches through its bridging
// header; the app target imports this module implicitly. A text view that draws a horizontal
// line under each line of text, the length of its content, and a vertical margin line, both
// scrolling with the text.
@_exported import UIKit

/// A text view ruled with a line under each line of text and a margin line.
@MainActor
open class DALinedTextView: UITextView {
    /// The colour of the line under each line of text.
    open var horizontalLineColor: UIColor? = UIColor(white: 0.8, alpha: 1) { didSet { lines.setNeedsDisplay() } }
    /// The colour of the margin line.
    open var verticalLineColor: UIColor? = UIColor(red: 0.8, green: 0.5, blue: 0.5, alpha: 1) { didSet { lines.setNeedsDisplay() } }
    /// Where the ruled area starts: the margin line sits `left` points in, and the first line
    /// `top` points down.
    open var margins: UIEdgeInsets = UIEdgeInsets(top: 8, left: 32, bottom: 8, right: 0) {
        didSet { applyMargins() }
    }

    private let lines = _DARuledLines()

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }
    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        lines.owner = self
        lines.isUserInteractionEnabled = false
        lines.backgroundColor = .clear
        insertSubview(lines, at: 0)
        applyMargins()
    }

    private func applyMargins() {
        textContainerInset = UIEdgeInsets(top: margins.top, left: margins.left + 4, bottom: margins.bottom, right: margins.right)
        lines.setNeedsDisplay()
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        let height = max(bounds.height, contentSize.height) + bounds.height
        let frame = CGRect(x: 0, y: 0, width: max(bounds.width, contentSize.width), height: height)
        if lines.frame != frame {
            lines.frame = frame
            lines.setNeedsDisplay()
        }
        sendSubviewToBack(lines)
    }

    /// The distance from one line of text to the next.
    var lineSpacing: CGFloat { (font ?? .systemFont(ofSize: 17)).lineHeight }
}

/// The ruling behind the text.
@MainActor
final class _DARuledLines: UIView {
    weak var owner: DALinedTextView?

    override func draw(_ rect: CGRect) {
        guard let owner else { return }
        let spacing = max(1, owner.lineSpacing)
        if let color = owner.horizontalLineColor {
            let path = UIBezierPath()
            var y = owner.margins.top + spacing
            while y < bounds.height {
                path.move(to: CGPoint(x: 0, y: y.rounded() + 0.5))
                path.addLine(to: CGPoint(x: bounds.width, y: y.rounded() + 0.5))
                y += spacing
            }
            path.lineWidth = 1
            color.setStroke()
            path.stroke()
        }
        if let color = owner.verticalLineColor, owner.margins.left > 0 {
            let path = UIBezierPath()
            path.move(to: CGPoint(x: owner.margins.left.rounded() + 0.5, y: 0))
            path.addLine(to: CGPoint(x: owner.margins.left.rounded() + 0.5, y: bounds.height))
            path.lineWidth = 1
            color.setStroke()
            path.stroke()
        }
    }
}
