// Painting a view through a projection (3D rotations, `projectionEffect`, geometry effects).

extension ProjectionTransform {
    package var display: DisplayProjection {
        DisplayProjection(m11: m11, m12: m12, m13: m13, m21: m21, m22: m22, m23: m23, m31: m31, m32: m32, m33: m33)
    }
}

extension ViewNode {
    /// Paints `body` through `projection`, given in the coordinates of a view at `origin`. An
    /// affine projection is one transform. A perspective one is a projection group: the
    /// painters draw the content into a layer and the layer through the projection
    /// (`DisplayCommand.beginProjection`). Nothing is drawn when a corner of the view is at or
    /// behind the eye, as in SwiftUI (Docs/elements/Transform.md, "Perspective").
    package func paintProjected(_ projection: ProjectionTransform, origin: CGPoint, size: CGSize, into list: inout DisplayList, body: (inout DisplayList) -> Void) {
        let absolute = projection.about(origin)
        if absolute.m13 == 0, absolute.m23 == 0 {
            guard absolute.m33 > 0 else { return }
            return paintTransformed(absolute.affine, into: &list, body: body)
        }
        let frame = CGRect(origin: origin, size: size)
        let corners = [CGPoint(x: frame.minX, y: frame.minY), CGPoint(x: frame.maxX, y: frame.minY),
                       CGPoint(x: frame.maxX, y: frame.maxY), CGPoint(x: frame.minX, y: frame.maxY)]
        guard corners.allSatisfy({ absolute.w(at: $0) > 1e-6 }) else { return }
        var content = DisplayList()
        body(&content)
        guard !content.commands.isEmpty else { return }
        // The layer covers the frame and what the content paints outside it, with the reach of
        // its shadows and blurs (three sigma).
        var bounds = frame.union(content.paintedExtent())
        for command in content.commands {
            switch command {
            case .beginShadow(_, let radius, let offset):
                bounds = bounds.union(bounds.offsetBy(dx: offset.width, dy: offset.height).insetBy(dx: -3 * radius, dy: -3 * radius))
            case .beginFilter(.blur(let radius, false), _):
                bounds = bounds.insetBy(dx: -3 * radius, dy: -3 * radius)
            default: break
            }
        }
        list.append(.beginProjection(absolute.display, bounds: bounds))
        list.commands.append(contentsOf: content.commands)
        list.append(.endGroup)
    }
}
