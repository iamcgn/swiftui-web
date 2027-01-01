// `privacySensitive(_:)`'s frame (API/Redaction.swift): under the privacy reason the marked view
// keeps the size its content has unredacted and centres the redacted content in it, as SwiftUI
// does (Docs/elements/Redaction.md, "Where privacySensitive sits"). The content is measured twice
// for a proposal: once as it is unredacted, with its subtree's memoised sizes set aside, for the
// view's size, and once redacted, for where it is placed.

@MainActor
package final class PrivacySensitiveNode<Content: View>: UnaryLayoutModifierNode<Content, _PrivacySensitiveLayout> {
    /// Whether the privacy reason hides the content here; otherwise the node is its content.
    private var hides: Bool { modifier.sensitive && environment.redactionReasons.contains(.privacy) }

    override package var changesChildSize: Bool { hides }

    override package func measure(_ target: ViewNode, proposal: ProposedViewSize) -> CGSize {
        guard hides else { return super.measure(target, proposal: proposal) }
        return unredactedSize(of: target, proposal: proposal)
    }

    override package func dimensions(of target: ViewNode, in proposal: ProposedViewSize) -> ViewDimensions {
        guard hides else { return super.dimensions(of: target, in: proposal) }
        let childDims = target.dimensions(in: proposal)
        let size = targets.count == 1 ? sizeThatFits(proposal) : unredactedSize(of: target, proposal: proposal)
        return childDims.offset(by: childOrigin(childDims, in: size), size: size)
    }

    /// The redacted content sits in the middle of the unredacted size.
    override package func childOrigin(_ child: ViewDimensions, in size: CGSize) -> CGPoint {
        guard hides else { return .zero }
        return CGPoint(x: (size.width - child.width) / 2, y: (size.height - child.height) / 2)
    }

    /// The size `target` has for `proposal` with the privacy redaction lifted. Its subtree's
    /// memoised sizes are redacted ones, so they are forgotten before and after; inside another
    /// marked view's unredacted measurement the content is measured as it is.
    private func unredactedSize(of target: ViewNode, proposal: ProposedViewSize) -> CGSize {
        guard !_PrivacyMeasurement.unredacted else { return target.sizeThatFits(proposal) }
        forgetSizes(below: child)
        _PrivacyMeasurement.unredacted = true
        let size = target.sizeThatFits(proposal)
        _PrivacyMeasurement.unredacted = false
        forgetSizes(below: child)
        return size
    }

    private func forgetSizes(below node: ViewNode) {
        node.invalidateSizeMemo()
        // A modifier's proxies for the elements of a list stand beside the structural tree.
        for layoutChild in node.layoutChildren where layoutChild !== node { layoutChild.invalidateSizeMemo() }
        for structural in node.structuralChildren { forgetSizes(below: structural) }
    }

    override package var nodeDescription: String { "PrivacySensitive" }
}
