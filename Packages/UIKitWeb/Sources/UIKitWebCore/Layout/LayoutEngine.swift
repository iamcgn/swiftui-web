// The Auto Layout engine (decision 0014, Phase 3; Docs/elements/UIKit/AutoLayout.md): one
// Cassowary solve per layout pass over a root's subtree. Every view gets four variables (its
// origin and size in its superview's coordinates); a view that translates its autoresizing
// mask into constraints pins them to its frame, one that does not is placed by the solution;
// intrinsic content sizes become hugging and compression-resistance inequalities; the
// `NSLayoutConstraint`s held by the views relate attribute expressions in the holder's
// coordinates; the system layout guides are insets of their owner and a guide the app made has
// four variables of its own in its owner's coordinates. Solved frames land on the pixel grid.

@preconcurrency @MainActor
final class LayoutEngine {
    private struct Variables {
        let x, y, width, height: LayoutVariable
    }

    private let root: UIView
    private let solver = CassowarySolver()
    private var variables: [ObjectIdentifier: Variables] = [:]
    private var placed: [UIView] = []
    private var guides: [UILayoutGuide] = []
    private let scale: CGFloat
    /// The required rows added so far and where each came from, kept to explain a conflict.
    private var requiredRows: [(row: LayoutConstraintRow, origin: RequiredOrigin)] = []
    /// The frame pins already logged as broken, so a conflict is logged once.
    private static var reportedFramePins: Set<String> = []

    /// Where a required row came from: a constraint the app made, a view's frame pinned
    /// because it translates its autoresizing mask, the root's own size or origin, or a
    /// floor that keeps a size from going negative (never named in a report).
    private enum RequiredOrigin {
        case constraint(NSLayoutConstraint)
        case frame(UIView, String, Double)
        case root(UIView, String, Double)
        case floor
    }

    /// Whether `root`'s subtree needs a solve: a constraint anywhere, or a view placed by layout.
    static func hasConstraints(_ view: UIView) -> Bool {
        if !view.layoutState.constraints.isEmpty { return true }
        if !view.translatesAutoresizingMaskIntoConstraints, view.superview != nil { return true }
        return view.subviews.contains { hasConstraints($0) }
    }

    /// Builds the tableau for `root`'s subtree. `rootSize` fixes the root's size when given
    /// (a layout pass); a fitting solve leaves it to `fit`.
    init(root: UIView, fixRoot: Bool) {
        self.root = root
        scale = UIScreen.main.scale
        let rootVariables = variables(for: root)
        // The root is the origin of its own space.
        require(LayoutConstraintRow(expression: LinearExpression(rootVariables.x), relation: .equal, strength: LayoutStrength.required), .root(root, "Left", 0))
        require(LayoutConstraintRow(expression: LinearExpression(rootVariables.y), relation: .equal, strength: LayoutStrength.required), .root(root, "Top", 0))
        if fixRoot {
            require(LayoutConstraintRow(expression: LinearExpression(rootVariables.width, constant: -root.bounds.width), relation: .equal, strength: LayoutStrength.required), .root(root, "Width", Double(root.bounds.width)))
            require(LayoutConstraintRow(expression: LinearExpression(rootVariables.height, constant: -root.bounds.height), relation: .equal, strength: LayoutStrength.required), .root(root, "Height", Double(root.bounds.height)))
        }
        addGuides(of: root)
        for subview in root.subviews { add(subview) }
        addConstraints(of: root)
    }

    /// A guide the app made (`addLayoutGuide`) is a rectangle of its own in its owner's space,
    /// placed only by the constraints on it; the system guides stay insets of their owner.
    /// A scroll view's content guide is one too, its origin pinned to the content's.
    private func addGuides(of view: UIView) {
        let own = view.layoutState.guides + [view.layoutState.contentGuide].compactMap { $0 }
        for guide in own where guide.systemInsets == nil {
            let v = variables(for: guide)
            require(LayoutConstraintRow(expression: LinearExpression(v.width), relation: .greaterThanOrEqual, strength: LayoutStrength.required), .floor)
            require(LayoutConstraintRow(expression: LinearExpression(v.height), relation: .greaterThanOrEqual, strength: LayoutStrength.required), .floor)
            if guide.isScrollContent {
                require(LayoutConstraintRow(expression: LinearExpression(v.x), relation: .equal, strength: LayoutStrength.required), .floor)
                require(LayoutConstraintRow(expression: LinearExpression(v.y), relation: .equal, strength: LayoutStrength.required), .floor)
                // A side nothing constrains keeps the size the app set: the weakest wish, so any
                // constraint on the guide (or the content's hugging) outweighs it.
                if let scroll = view as? UIScrollView {
                    solver.add(LayoutConstraintRow(expression: LinearExpression(v.width, constant: -Double(scroll.contentSize.width)), relation: .equal, strength: LayoutStrength.weight(priority: 1)))
                    solver.add(LayoutConstraintRow(expression: LinearExpression(v.height, constant: -Double(scroll.contentSize.height)), relation: .equal, strength: LayoutStrength.weight(priority: 1)))
                }
            }
            guides.append(guide)
        }
    }

    private func variables(for item: AnyObject) -> Variables {
        if let existing = variables[ObjectIdentifier(item)] { return existing }
        let made = Variables(x: LayoutVariable("x"), y: LayoutVariable("y"), width: LayoutVariable("w"), height: LayoutVariable("h"))
        variables[ObjectIdentifier(item)] = made
        return made
    }

    /// Adds a view below the root: its frame as required constraints when it translates its
    /// autoresizing mask, else its intrinsic size inequalities; then its subtree.
    private func add(_ view: UIView) {
        let v = variables(for: view)
        if view.translatesAutoresizingMaskIntoConstraints {
            let frame = view.frame
            require(LayoutConstraintRow(expression: LinearExpression(v.x, constant: -frame.minX), relation: .equal, strength: LayoutStrength.required), .frame(view, "minX", Double(frame.minX)))
            require(LayoutConstraintRow(expression: LinearExpression(v.y, constant: -frame.minY), relation: .equal, strength: LayoutStrength.required), .frame(view, "minY", Double(frame.minY)))
            require(LayoutConstraintRow(expression: LinearExpression(v.width, constant: -frame.width), relation: .equal, strength: LayoutStrength.required), .frame(view, "width", Double(frame.width)))
            require(LayoutConstraintRow(expression: LinearExpression(v.height, constant: -frame.height), relation: .equal, strength: LayoutStrength.required), .frame(view, "height", Double(frame.height)))
        } else {
            // A stack view's arranged subviews are laid out by the stack (UIKit's stack makes
            // their constraints itself); the solver sizes them but does not place them.
            if !(view.superview is UIStackView) { placed.append(view) }
            // The intrinsic size is the alignment rect's; the frame adds the alignment rect
            // insets (uikit/autolayout/hugging: a segmented control's 31 pt intrinsic height
            // under its 0.5 pt insets makes a 32 pt frame).
            let intrinsic = view._layoutIntrinsicSize
            let insets = view.alignmentRectInsets
            if intrinsic.width >= 0 {
                let width = intrinsic.width + insets.left + insets.right
                addIntrinsic(v.width, width, hugging: view.contentHuggingPriority(for: .horizontal), resistance: view.contentCompressionResistancePriority(for: .horizontal))
            }
            if intrinsic.height >= 0 {
                let height = intrinsic.height + insets.top + insets.bottom
                addIntrinsic(v.height, height, hugging: view.contentHuggingPriority(for: .vertical), resistance: view.contentCompressionResistancePriority(for: .vertical))
            }
            // Sizes are never negative.
            require(LayoutConstraintRow(expression: LinearExpression(v.width), relation: .greaterThanOrEqual, strength: LayoutStrength.required), .floor)
            require(LayoutConstraintRow(expression: LinearExpression(v.height), relation: .greaterThanOrEqual, strength: LayoutStrength.required), .floor)
        }
        addGuides(of: view)
        for subview in view.subviews { add(subview) }
        addConstraints(of: view)
    }

    private func addIntrinsic(_ variable: LayoutVariable, _ size: CGFloat, hugging: UILayoutPriority, resistance: UILayoutPriority) {
        // width <= intrinsic at the hugging priority; width >= intrinsic at the resistance.
        solver.add(LayoutConstraintRow(expression: LinearExpression(variable, constant: -size), relation: .lessThanOrEqual, strength: LayoutStrength.weight(priority: hugging.rawValue)))
        solver.add(LayoutConstraintRow(expression: LinearExpression(variable, constant: -size), relation: .greaterThanOrEqual, strength: LayoutStrength.weight(priority: resistance.rawValue)))
    }

    private func addConstraints(of holder: UIView) {
        for constraint in holder.layoutState.constraints {
            guard let first = constraint.firstItem, let lhs = expression(of: first, constraint.firstAttribute, in: holder) else { continue }
            var expression = lhs
            if let second = constraint.secondItem, constraint.secondAttribute != .notAnAttribute,
               let rhs = self.expression(of: second, constraint.secondAttribute, in: holder) {
                expression = lhs - rhs * Double(constraint.multiplier)
            }
            expression = expression + Double(-constraint.constant)
            let relation: LayoutRelation
            switch constraint.relation {
            case .equal: relation = .equal
            case .lessThanOrEqual: relation = .lessThanOrEqual
            case .greaterThanOrEqual: relation = .greaterThanOrEqual
            }
            let row = LayoutConstraintRow(expression: expression, relation: relation, strength: LayoutStrength.weight(priority: constraint.priority.rawValue))
            if row.strength == LayoutStrength.required {
                require(row, .constraint(constraint))
            } else {
                solver.add(row)
            }
        }
    }

    // MARK: Unsatisfiable constraints

    /// Adds a required row. One that conflicts with the required rows before it is left out
    /// (UIKit breaks a constraint to recover) and logged once with the rows it conflicts with.
    private func require(_ row: LayoutConstraintRow, _ origin: RequiredOrigin) {
        if solver.add(row) {
            requiredRows.append((row, origin))
        } else {
            reportUnsatisfiable(row, origin)
        }
    }

    private func reportUnsatisfiable(_ row: LayoutConstraintRow, _ origin: RequiredOrigin) {
        guard let broken = line(for: origin) else { return }
        switch origin {
        case .constraint(let constraint):
            if constraint.reportedUnsatisfiable { return }
            constraint.reportedUnsatisfiable = true
        default:
            if !Self.reportedFramePins.insert(broken).inserted { return }
        }
        let conflict = conflictingRows(with: row)
        let lines = conflict.compactMap { line(for: requiredRows[$0].origin) } + [broken]
        let mentionsAutoresizing = lines.contains { $0.hasPrefix("<NSAutoresizingMaskLayoutConstraint") }
        var text = [
            "[LayoutConstraints] Unable to simultaneously satisfy constraints.",
            "\tProbably at least one of the constraints in the following list is one you don't want. ",
            "\tTry this: ",
            "\t\t(1) look at each constraint and try to figure out which you don't expect; ",
            "\t\t(2) find the code that added the unwanted constraint or constraints and fix it. ",
        ].joined(separator: "\n") + "\n"
        if mentionsAutoresizing {
            text += "\t(Note: If you're seeing NSAutoresizingMaskLayoutConstraints that you don't understand, refer to the documentation for the UIView property translatesAutoresizingMaskIntoConstraints) \n"
        }
        text += "(\n" + lines.map { "    \"\($0)\"" }.joined(separator: ",\n") + "\n)\n\n"
        text += "Will attempt to recover by breaking constraint \n\(broken)\n\n"
        text += "Make a symbolic breakpoint at UIViewAlertForUnsatisfiableConstraints to catch this in the debugger.\n"
        text += "The methods in the UIConstraintBasedLayoutDebugging category on UIView listed in <UIKitCore/UIView.h> may also be helpful."
        NSLayoutConstraint.unsatisfiableConstraintsLog(text)
    }

    /// A smallest set of the required rows so far that `row` cannot be satisfied with: the rows
    /// that share variables with it (directly or through each other), then each one dropped
    /// that the conflict survives without.
    private func conflictingRows(with row: LayoutConstraintRow) -> [Int] {
        var variables = Set(row.expression.terms.keys)
        var chosen = Set<Int>()
        var grew = true
        while grew {
            grew = false
            for (index, entry) in requiredRows.enumerated() where !chosen.contains(index) {
                let terms = entry.row.expression.terms.keys
                if terms.contains(where: { variables.contains($0) }) {
                    chosen.insert(index)
                    variables.formUnion(terms)
                    grew = true
                }
            }
        }
        var conflict = chosen.sorted()
        // Narrowing re-solves the set once per row: past a few hundred rows, list them all.
        guard conflict.count <= 300 else { return conflict }
        var position = 0
        while position < conflict.count {
            var trial = conflict
            trial.remove(at: position)
            if Self.satisfiable(trial.map { requiredRows[$0].row } + [row]) {
                position += 1
            } else {
                conflict = trial
            }
        }
        return conflict
    }

    private static func satisfiable(_ rows: [LayoutConstraintRow]) -> Bool {
        let solver = CassowarySolver()
        return rows.allSatisfy { solver.add($0) }
    }

    /// A row as the report lists it: the constraint's own description, a frame pin as UIKit's
    /// autoresizing-mask constraint, the root's size as its encapsulated layout constraint.
    private func line(for origin: RequiredOrigin) -> String? {
        switch origin {
        case .constraint(let constraint):
            return constraint.description
        case .frame(let view, let attribute, let value):
            let mask = view.autoresizingMask
            func axis(_ leading: UIView.AutoresizingMask, _ size: UIView.AutoresizingMask, _ trailing: UIView.AutoresizingMask) -> String {
                let flexible = [mask.contains(leading), mask.contains(size), mask.contains(trailing)]
                // A mask that lets nothing stretch keeps the far margin flexible.
                let marks = flexible.contains(true) ? flexible : [false, false, true]
                return marks.map { $0 ? "&" : "-" }.joined()
            }
            let codes = "h=\(axis(.flexibleLeftMargin, .flexibleWidth, .flexibleRightMargin)) v=\(axis(.flexibleTopMargin, .flexibleHeight, .flexibleBottomMargin))"
            var text = "<NSAutoresizingMaskLayoutConstraint:\(layoutAddress(view)) \(codes) \(layoutItemName(view)).\(attribute) == \(layoutNumber(value))   (active"
            if let superview = view.superview { text += ", names: '|':\(layoutItemName(superview))" }
            return text + ")>"
        case .root(let view, let edge, let value):
            // The root is the origin of its own space: nothing an app wrote, never listed.
            if edge == "Left" || edge == "Top" { return nil }
            // A controller's root view is sized by its container; any other root by its frame.
            if view.owningViewController == nil, view.translatesAutoresizingMaskIntoConstraints {
                return line(for: .frame(view, edge.lowercased(), value))
            }
            return "<NSLayoutConstraint:\(layoutAddress(view)) 'UIView-Encapsulated-Layout-\(edge)' \(layoutItemName(view)).\(edge.lowercased()) == \(layoutNumber(value))   (active)>"
        case .floor:
            return nil
        }
    }

    /// The linear expression of an item's attribute in `holder`'s coordinates: a view's own
    /// variables plus the origins of its ancestors below the holder; a guide's owner inset.
    private func expression(of item: AnyObject, _ attribute: NSLayoutConstraint.Attribute, in holder: UIView) -> LinearExpression? {
        let view: UIView
        var insets = UIEdgeInsets.zero
        var isGuide = false
        var ownGuide: UILayoutGuide?
        if let v = item as? UIView {
            view = v
        } else if let guide = item as? UILayoutGuide, let owner = guide.owningView {
            view = owner
            isGuide = true
            if let system = guide.systemInsets {
                insets = system(owner)
            } else {
                ownGuide = guide
            }
        } else {
            return nil
        }
        guard variables[ObjectIdentifier(view)] != nil || view === root || view.isDescendant(of: root) else { return nil }
        let v = variables(for: ownGuide ?? view)
        // The view's origin in the holder's space (an app-made guide's own origin on top).
        var left = LinearExpression()
        var top = LinearExpression()
        if view !== holder {
            var current: UIView? = view
            while let node = current, node !== holder, node !== root || holder === root {
                let nv = variables(for: node)
                left = left + LinearExpression(nv.x)
                top = top + LinearExpression(nv.y)
                if node === root { break }
                current = node.superview
            }
        }
        if ownGuide != nil {
            left = left + LinearExpression(v.x)
            top = top + LinearExpression(v.y)
        }
        var width = LinearExpression(v.width)
        var height = LinearExpression(v.height)
        if isGuide, ownGuide == nil {
            left = left + insets.left
            top = top + insets.top
            width = width - (insets.left + insets.right)
            height = height - (insets.top + insets.bottom)
        }
        let margins = isGuide ? UIEdgeInsets.zero : view.effectiveLayoutMargins
        // Leading and trailing follow the view's direction. Right to left they are measured
        // from the right, as UIKit's engine mirrors them: the right edge leads, and a positive
        // constant between two of them moves toward the left (the coordinate is negated).
        let rightToLeft = view.effectiveUserInterfaceLayoutDirection == .rightToLeft
        switch attribute {
        case .leading: return rightToLeft ? (left + width) * Double(-1) : left
        case .trailing: return rightToLeft ? left * Double(-1) : left + width
        case .leadingMargin: return rightToLeft ? (left + width - margins.right) * Double(-1) : left + margins.left
        case .trailingMargin: return rightToLeft ? (left + margins.left) * Double(-1) : left + width - margins.right
        case .left: return left
        case .right: return left + width
        case .top: return top
        case .bottom: return top + height
        case .width: return width
        case .height: return height
        case .centerX: return left + width * 0.5
        case .centerY: return top + height * 0.5
        case .leftMargin: return left + margins.left
        case .rightMargin: return left + width - margins.right
        case .topMargin: return top + margins.top
        case .bottomMargin: return top + height - margins.bottom
        case .centerXWithinMargins: return left + (width + (margins.left - margins.right)) * 0.5
        case .centerYWithinMargins: return top + (height + (margins.top - margins.bottom)) * 0.5
        case .firstBaseline, .lastBaseline:
            // The baseline sits where it does in the intrinsic height, moving with the centring.
            let intrinsic = view._layoutIntrinsicSize
            let reference = intrinsic.height >= 0 ? intrinsic.height : view.bounds.height
            let baselines = view.textBaselines(in: CGSize(width: max(view.bounds.width, intrinsic.width), height: reference))
            let offset = attribute == .firstBaseline ? baselines.first : baselines.last
            return top + (height - reference) * 0.5 + offset
        case .notAnAttribute: return nil
        }
    }

    /// Solves and moves every placed view to its frame, on the pixel grid of its superview.
    func apply() {
        solver.solve()
        for view in placed {
            let v = variables(for: view)
            let x = round(solver.value(of: v.x)), y = round(solver.value(of: v.y))
            let right = round(solver.value(of: v.x) + solver.value(of: v.width)), bottom = round(solver.value(of: v.y) + solver.value(of: v.height))
            let frame = CGRect(x: x, y: y, width: max(0, right - x), height: max(0, bottom - y))
            if view.frame != frame { view.frame = frame }
        }
        for guide in guides {
            let v = variables(for: guide)
            let x = round(solver.value(of: v.x)), y = round(solver.value(of: v.y))
            let right = round(solver.value(of: v.x) + solver.value(of: v.width)), bottom = round(solver.value(of: v.y) + solver.value(of: v.height))
            guide.layoutFrame = CGRect(x: x, y: y, width: max(0, right - x), height: max(0, bottom - y))
            // The content guide's solved size is what the scroll view scrolls over.
            if guide.isScrollContent, let scroll = guide.owningView as? UIScrollView, scroll.contentSize != guide.layoutFrame.size {
                scroll.contentSize = guide.layoutFrame.size
            }
        }
    }

    /// The size the root takes when `target` is proposed at the fitting priorities.
    func fit(_ target: CGSize, horizontal: UILayoutPriority, vertical: UILayoutPriority) -> CGSize {
        let v = variables(for: root)
        solver.add(LayoutConstraintRow(expression: LinearExpression(v.width, constant: -Double(target.width)), relation: .equal, strength: LayoutStrength.weight(priority: horizontal.rawValue)))
        solver.add(LayoutConstraintRow(expression: LinearExpression(v.height, constant: -Double(target.height)), relation: .equal, strength: LayoutStrength.weight(priority: vertical.rawValue)))
        solver.solve()
        return CGSize(width: round(solver.value(of: v.width)), height: round(solver.value(of: v.height)))
    }

    /// How hard an ambiguity probe pulls: far below priority 1's weight, so the pull moves a
    /// number only where every constraint (optional ones included) leaves it free.
    static let probeStrength = 1e-3

    /// The four numbers this solve gives `view` (origin and size in its superview's space, off
    /// the pixel grid), after a probe pulls one of them (0 to 3 in that order) toward `target`;
    /// nil when the solve doesn't place the view (it translates its mask, or a stack places it).
    func solution(for view: UIView, pulling part: Int? = nil, toward target: Double = 0) -> [Double]? {
        guard placed.contains(where: { $0 === view }) else { return nil }
        let v = variables(for: view)
        let numbers = [v.x, v.y, v.width, v.height]
        if let part {
            solver.add(LayoutConstraintRow(expression: LinearExpression(numbers[part], constant: -target), relation: .equal, strength: Self.probeStrength))
        }
        solver.solve()
        return numbers.map { solver.value(of: $0) }
    }

    /// Solves with a probe pulling one of `view`'s numbers toward `target`, then moves every
    /// placed view to that solution, so views the constraints tie to it move with it.
    func apply(pulling view: UIView, part: Int, toward target: Double) {
        let v = variables(for: view)
        let numbers = [v.x, v.y, v.width, v.height]
        solver.add(LayoutConstraintRow(expression: LinearExpression(numbers[part], constant: -target), relation: .equal, strength: Self.probeStrength))
        apply()
    }

    private func round(_ value: Double) -> CGFloat {
        (CGFloat(value) * scale).rounded() / scale
    }

    /// After a solve: gives every wrapping label narrower than its text the width it was
    /// solved to, so a second pass can size its height for that width (UIKit's automatic
    /// preferred layout width). Returns whether a second pass is needed.
    func wrapLabelsForSecondPass() -> Bool {
        var needed = false
        for view in placed {
            guard let label = view as? UILabel, label.numberOfLines != 1, label.preferredMaxLayoutWidth == 0, label.text?.isEmpty == false else { continue }
            let width = round(solver.value(of: variables(for: label).width))
            guard width > 0, width != label.layoutWrapWidth else { continue }
            let unbounded = label.textSize(fitting: nil).width
            if width < unbounded || label.layoutWrapWidth > 0 {
                label.layoutWrapWidth = width
                needed = true
            }
        }
        return needed
    }
}

/// Per-view Auto Layout state, kept out of `UIView`'s declaration.
@preconcurrency @MainActor
final class ViewLayoutState {
    var constraints: [NSLayoutConstraint] = []
    var guides: [UILayoutGuide] = []
    var safeAreaGuide: UILayoutGuide?
    var marginsGuide: UILayoutGuide?
    /// A scroll view's content and frame guides, made when first asked for.
    var contentGuide: UILayoutGuide?
    var frameGuide: UILayoutGuide?
    var needsUpdateConstraints = true
    /// Which way `exerciseAmbiguityInLayout` moved the view last.
    var exercisedForward = false
}

extension UIView {
    /// Runs the constraint pass for the subtree rooted here: `updateConstraints` where asked,
    /// then a solve that places the constrained views. Called at the start of a root's layout.
    func solveConstraintsIfNeeded() {
        updateConstraintsIfNeeded()
        guard LayoutEngine.hasConstraints(self) else { return }
        let engine = LayoutEngine(root: self, fixRoot: true)
        engine.apply()
        if engine.wrapLabelsForSecondPass() { LayoutEngine(root: self, fixRoot: true).apply() }
    }

    /// Another frame the constraints allow this view, besides the one they solve to: a probe
    /// weaker than every constraint pulls each of its four numbers `pull` points from the
    /// solution in turn, and the first pull that moves the view gives the frame (on the pixel
    /// grid). Nil when the view's layout is fully specified, it translates its autoresizing
    /// mask, a stack places it, or it has no superview.
    func ambiguousFrame(pull: Double) -> CGRect? {
        guard let probe = ambiguityProbe(pull: pull) else { return nil }
        let moved = probe.moved
        let scale = UIScreen.main.scale
        func grid(_ value: Double) -> CGFloat { (CGFloat(value) * scale).rounded() / scale }
        let x = grid(moved[0]), y = grid(moved[1])
        let right = grid(moved[0] + moved[2]), bottom = grid(moved[1] + moved[3])
        return CGRect(x: x, y: y, width: max(0, right - x), height: max(0, bottom - y))
    }

    /// The first of this view's four numbers that a probe `pull` points from the solution
    /// moves, with the root, the probe's target and the numbers it moves to.
    func ambiguityProbe(pull: Double) -> (root: UIView, part: Int, target: Double, moved: [Double])? {
        guard !translatesAutoresizingMaskIntoConstraints, superview != nil else { return nil }
        var root: UIView = self
        while let parent = root.superview { root = parent }
        guard let solved = LayoutEngine(root: root, fixRoot: true).solution(for: self) else { return nil }
        for part in 0..<4 {
            let target = solved[part] + pull
            guard let moved = LayoutEngine(root: root, fixRoot: true).solution(for: self, pulling: part, toward: target),
                  zip(moved, solved).contains(where: { abs($0 - $1) > 0.25 }) else { continue }
            return (root, part, target, moved)
        }
        return nil
    }

    /// The size the subtree's constraints give this view for `targetSize`, or nil when nothing
    /// in it is constrained (callers fall back to intrinsic sizes).
    func constrainedSizeFitting(_ targetSize: CGSize, horizontal: UILayoutPriority, vertical: UILayoutPriority) -> CGSize? {
        guard LayoutEngine.hasConstraints(self) else { return nil }
        updateConstraintsIfNeeded()
        let engine = LayoutEngine(root: self, fixRoot: false)
        let size = engine.fit(targetSize, horizontal: horizontal, vertical: vertical)
        if engine.wrapLabelsForSecondPass() { return LayoutEngine(root: self, fixRoot: false).fit(targetSize, horizontal: horizontal, vertical: vertical) }
        return size
    }
}
