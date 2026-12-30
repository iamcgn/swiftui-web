// Swipe actions and editing controls (Docs/elements/UIKit/TableView.md): the contextual
// actions a row reveals when swiped, and the delete / insert controls and reorder grip of a
// table in editing mode. Measured on the iPhone SE simulator (uikit/table/editing).
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// An action a swiped row shows as a button.
@preconcurrency @MainActor
open class UIContextualAction {
    public enum Style: Int, Sendable { case normal = 0, destructive }
    public typealias Handler = (UIContextualAction, UIView, @escaping (Bool) -> Void) -> Void
    public let style: Style
    open var title: String?
    open var image: UIImage?
    open var backgroundColor: UIColor?
    let handler: Handler
    public init(style: Style, title: String?, handler: @escaping Handler) {
        self.style = style
        self.title = title
        self.handler = handler
        backgroundColor = style == .destructive ? .systemRed : .systemGray3   // as drawn on iOS 27.2
    }
}

/// The actions a row shows on one side.
@preconcurrency @MainActor
open class UISwipeActionsConfiguration {
    public let actions: [UIContextualAction]
    open var performsFirstActionWithFullSwipe = true
    public init(actions: [UIContextualAction]) { self.actions = actions }
}

/// How the buttons of one swiped row look on iOS 27.2 (Docs/elements/UIKit/TableView.md): the
/// buttons decide it together, as a SwiftUI `List`'s do.
@MainActor
struct SwipeStripLook {
    static let gap: CGFloat = 10
    static let inset: CGFloat = 4
    static let spacing: CGFloat = 4
    static let titleHeight: CGFloat = 19
    static let padding: CGFloat = 12
    static let font = UIFont.systemFont(ofSize: 13)
    /// The strip is half a point short of the row at each end.
    let height: CGFloat
    /// A button with a title alone is among them: 16 pt corners instead of capsules, and taller.
    let hasPlainTitle: Bool
    /// Every button has an image and a title and the row is tall: the titles go under the pills.
    let isStacked: Bool
    /// The pills, first action first.
    let widths: [CGFloat]

    init(actions: [UIContextualAction], rowHeight: CGFloat) {
        height = max(0, rowHeight - 1)
        let titles = actions.map { action in Self.title(of: action).map { UILabel.measuredWidth(of: $0, font: Self.font) } }
        hasPlainTitle = actions.contains { $0.image == nil }
        let both = zip(actions, titles).allSatisfy { $0.image != nil && $1 != nil }
        let stackedHeight = min(height - 2 * Self.inset - Self.spacing - Self.titleHeight, 50)
        isStacked = both && stackedHeight >= 30
        pillHeight = isStacked ? stackedHeight : max(0, min(height - 2 * Self.inset, hasPlainTitle ? 80 : 50))
        let iconWidth: CGFloat = pillHeight < 50 ? 60 : 50
        func natural(_ index: Int, fullSymbol: Bool) -> CGFloat {
            let image = actions[index].image.map { (fullSymbol ? $0.size : Self.sizeBesideTitle($0)).width }
            guard let title = titles[index] else { return iconWidth }
            return 2 * Self.padding + title + (image.map { $0 + Self.spacing } ?? 0)
        }
        // The widest pill sets the others' width, up to 100, when all are of one kind. A symbol
        // counts at its full size there, though it is drawn smaller beside a title.
        var shared: CGFloat?
        if isStacked {
            shared = max(iconWidth, titles.compactMap { $0 }.max() ?? 0)
        } else if both || actions.allSatisfy({ $0.image == nil }) {
            let widest = actions.indices.map { natural($0, fullSymbol: true) }.max() ?? 0
            if widest <= 100 { shared = widest }
        }
        widths = actions.indices.map { shared ?? natural($0, fullSymbol: false) }
    }

    let pillHeight: CGFloat
    var cornerRadius: CGFloat { hasPlainTitle ? 16 : pillHeight / 2 }
    var width: CGFloat { widths.isEmpty ? 0 : widths.reduce(0, +) + CGFloat(widths.count + 1) * Self.gap }

    static func title(of action: UIContextualAction) -> String? { action.title.flatMap { $0.isEmpty ? nil : $0 } }
    /// A symbol beside a title is at the title's 13 pt instead of 18; a bitmap keeps its size.
    static func sizeBesideTitle(_ image: UIImage) -> CGSize {
        guard image.isSystemSymbol else { return image.size }
        func small(_ length: CGFloat) -> CGFloat { (length * 13 / 18 * 2).rounded() / 2 }
        return CGSize(width: small(image.size.width), height: small(image.size.height))
    }
}

/// A revealed action's button: a pill of the action's colour with its image and 13 pt white
/// title, or on a tall row an image's pill over the title in the secondary label colour.
@preconcurrency @MainActor
final class SwipeActionButton: UIControl {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    required init?(coder: NSCoder) { return nil }

    let action: UIContextualAction
    var look: SwipeStripLook { didSet { setNeedsDisplay() } }
    init(action: UIContextualAction, look: SwipeStripLook) {
        self.action = action
        self.look = look
        super.init(frame: .zero)
        accessibilityLabel = action.title
    }

    /// The pill in the button, which is as high as the row.
    var pillFrame: CGRect {
        let group = look.pillHeight + (look.isStacked ? SwipeStripLook.spacing + SwipeStripLook.titleHeight : 0)
        return CGRect(x: 0, y: (bounds.height - group) / 2, width: bounds.width, height: look.pillHeight)
    }

    override func drawContent(into list: inout DisplayList, context: PaintContext, style: UIUserInterfaceStyle) {
        let pill = pillFrame
        let shape = Path(roundedRect: context.absoluteRect(pill), cornerRadius: look.cornerRadius, style: .continuous)
        list.append(.fillPath(shape, (action.backgroundColor ?? .systemGray3).rgba(for: style)))
        let white = RGBA(r: 255, g: 255, b: 255)
        let font = SwipeStripLook.font
        let title = SwipeStripLook.title(of: action)
        let titleWidth = title.map { UILabel.measuredWidth(of: $0, font: font) } ?? 0
        let beside = title != nil && !look.isStacked
        let imageSize = action.image.map { beside ? SwipeStripLook.sizeBesideTitle($0) : $0.size } ?? .zero
        var x = pill.midX - (beside ? titleWidth + (action.image == nil ? 0 : imageSize.width + SwipeStripLook.spacing) : imageSize.width) / 2
        if let image = action.image {
            // A template image (a symbol) is white; any other keeps its colours. The pill clips it.
            let isTemplate = image.renderingMode == .alwaysTemplate || (image.renderingMode == .automatic && image.isSystemSymbol)
            list.append(.save)
            list.append(.clipPath(shape))
            UIImageView.paint(image, in: context.absoluteRect(CGRect(x: x, y: pill.midY - imageSize.height / 2, width: imageSize.width, height: imageSize.height)),
                              tint: isTemplate ? white : nil, scale: context.scale, style: style, into: &list)
            list.append(.restore)
            x += imageSize.width + SwipeStripLook.spacing
        }
        guard let title else { return }
        let middle = look.isStacked ? pill.maxY + SwipeStripLook.spacing + SwipeStripLook.titleHeight / 2 : pill.midY
        if look.isStacked { x = pill.midX - titleWidth / 2 }
        list.append(.drawText(title, DisplayFont(font.resolved), origin: CGPoint(x: context.origin.x + x, y: context.origin.y + middle - font.lineHeight / 2 + font.ascender),
                              look.isStacked ? UIColor.secondaryLabel.rgba(for: style) : white))
    }
}

/// The row of an open swipe, which slides over the table's ground; the cell draws it.
@preconcurrency @MainActor
final class SwipedRowSlab: UIView {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    required init?(coder: NSCoder) { return nil }
    private weak var cell: UITableViewCell?
    /// Holds the slab where the row was, clipped to the row's card.
    let clip = UIView()
    init(cell: UITableViewCell) {
        self.cell = cell
        super.init(frame: cell.bounds)
        clip.isUserInteractionEnabled = false
        clip.clipsToBounds = true
        clip.addSubview(self)
    }
    override func drawContent(into list: inout DisplayList, context: PaintContext, style: UIUserInterfaceStyle) {
        cell?.drawSwipedRow(into: &list, context: context, style: style)
    }
}
