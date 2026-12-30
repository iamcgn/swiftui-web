// Grid fixtures: rows of cells, spacing, cell modifiers (column span, column alignment, anchor,
// unsized axes), grid alignment, flexible cells and a non-row child spanning the columns.
import SwiftUI
import FixtureKit

public enum GridFixtures {
    /// Cells of different widths and heights: columns as wide as their widest cell, rows as tall as their tallest.
    public static let basic = Fixture("grid/basic", size: CGSize(width: 320, height: 200)) {
        Grid {
            GridRow {
                Text("A").probe("a")
                Text("BB").probe("bb")
                Text("CCC").probe("ccc")
            }
            .probe("row1")
            GridRow {
                Color.red.frame(width: 30, height: 20).probe("red")
                Text("E").probe("e")
                Color.blue.frame(width: 50, height: 40).probe("blue")
            }
            GridRow {
                Text("G").probe("g")
                Text("H").probe("h")
            }
        }
        .probe("grid")
    }

    /// Explicit spacings and a top-leading alignment.
    public static let spacing = Fixture("grid/spacing", size: CGSize(width: 320, height: 200)) {
        Grid(alignment: .topLeading, horizontalSpacing: 20, verticalSpacing: 4) {
            GridRow {
                Text("A").probe("a")
                Color.red.frame(width: 30, height: 30).probe("red")
            }
            GridRow {
                Color.blue.frame(width: 60, height: 20).probe("blue")
                Text("H").probe("h")
            }
        }
        .probe("grid")
    }

    /// Cell modifiers: a two-column span, per-column alignment, an anchor, unsized axes, and a
    /// non-row child spanning every column.
    public static let modifiers = Fixture("grid/modifiers", size: CGSize(width: 320, height: 240)) {
        Grid(alignment: .leading) {
            GridRow {
                Text("Header").gridCellColumns(2).probe("header")
                Text("CCC").probe("ccc")
            }
            GridRow {
                Text("A").gridColumnAlignment(.trailing).probe("a")
                Color.red.frame(width: 60, height: 40).probe("red")
                Text("E").gridCellAnchor(.bottomTrailing).probe("e")
            }
            Color.green.frame(height: 4).probe("divider")
            GridRow {
                Color.blue.gridCellUnsizedAxes(.horizontal).frame(height: 20).probe("blue")
                Text("H").probe("h")
            }
        }
        .probe("grid")
    }

    /// Grid alignment across rows and columns.
    public static let alignment = Fixture("grid/alignment", size: CGSize(width: 320, height: 200)) {
        HStack(alignment: .top, spacing: 16) {
            Grid(alignment: .bottomTrailing) {
                GridRow {
                    Text("A").probe("a")
                    Color.red.frame(width: 40, height: 40).probe("red")
                }
                GridRow {
                    Color.blue.frame(width: 60, height: 20).probe("blue")
                    Text("H").probe("h")
                }
            }
            .probe("bottomTrailing")
            Grid(alignment: .center) {
                GridRow {
                    Text("A").probe("ca")
                    Color.red.frame(width: 40, height: 40).probe("cred")
                }
                GridRow {
                    Color.blue.frame(width: 60, height: 20).probe("cblue")
                    Text("H").probe("ch")
                }
            }
            .probe("center")
        }
        .probe("row")
    }

    /// Flexible cells share the space a frame gives the grid.
    public static let flexible = Fixture("grid/flexible", size: CGSize(width: 320, height: 200)) {
        Grid {
            GridRow {
                Text("A").probe("a")
                Color.red.frame(height: 20).probe("red")
                Text("CCC").probe("ccc")
            }
            GridRow {
                Color.blue.frame(height: 30).probe("blue")
                Text("E").probe("e")
                Color.green.frame(height: 30).probe("green")
            }
        }
        .frame(width: 280)
        .probe("grid")
    }

    /// Rows with more cells than the widest earlier row, combined with spans (sw-custom-layout).
    public static let growingSpans = Fixture("grid/growing-spans", size: CGSize(width: 320, height: 200)) {
        Grid(horizontalSpacing: 10, verticalSpacing: 10) {
            GridRow {
                Color.red.frame(width: 50, height: 20).gridCellColumns(2).probe("r1a")
                Color.blue.frame(width: 30, height: 20).probe("r1b")
            }
            GridRow {
                Color.green.frame(width: 20, height: 20).probe("r2a")
                Color.orange.frame(width: 20, height: 20).probe("r2b")
                Color.purple.frame(width: 20, height: 20).probe("r2c")
                Color.gray.frame(width: 20, height: 20).probe("r2d")
            }
            GridRow {
                Color.cyan.frame(width: 30, height: 20).probe("r3a")
                Color.black.frame(width: 90, height: 20).gridCellColumns(3).probe("r3b")
            }
        }
        .probe("grid")
    }

    /// A fixed cell of `grid/forms`.
    struct Cell: View {
        let color: Color
        let width: CGFloat
        let height: CGFloat
        init(_ color: Color, _ width: CGFloat, _ height: CGFloat) { self.color = color; self.width = width; self.height = height }
        var body: some View { color.frame(width: width, height: height) }
    }

    /// Grid forms outside the earlier fixtures (`grid/forms`): a row's own alignment, anchors at
    /// unit points and in a spanning cell, two column alignments in one column, cells unsized
    /// on each axis, dividers and plain views between rows, a span past the columns, a nested
    /// grid, a grid squeezed into less than its width, rows sharing a height, layout
    /// priorities on columns, and cells with a least and a greatest width.
    public static let forms = Fixture("grid/forms", size: CGSize(width: 440, height: 520)) {
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 16) {
                Grid(alignment: .center, horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow(alignment: .top) {
                        Cell(.red, 30, 40).probe("rTall")
                        Cell(.blue, 30, 16).probe("rTop")
                        Cell(.green, 20, 10).gridCellAnchor(.bottom).probe("rAnchored")
                    }
                    GridRow(alignment: .bottom) {
                        Cell(.red, 20, 30).probe("bTall")
                        Cell(.blue, 40, 10).probe("bBottom")
                        Cell(.green, 30, 12).gridCellAnchor(UnitPoint(x: 0.25, y: 0.75)).probe("bUnit")
                    }
                    GridRow {
                        Cell(.orange, 20, 10).gridCellColumns(2).gridCellAnchor(.trailing).probe("spanAnchored")
                        Cell(.purple, 10, 24).probe("spanSide")
                    }
                }
                .probe("rows")
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Cell(.red, 50, 12).probe("wide")
                        Cell(.blue, 40, 12)
                    }
                    GridRow {
                        Cell(.green, 20, 12).gridColumnAlignment(.leading).probe("first")
                        Cell(.orange, 10, 12).gridColumnAlignment(.trailing).probe("trailing")
                    }
                    GridRow {
                        Cell(.purple, 20, 12).gridColumnAlignment(.trailing).probe("second")
                        Cell(.pink, 10, 12).probe("follows")
                    }
                }
                .probe("columns")
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Cell(.red, 40, 20).probe("u1")
                        Cell(.blue, 30, 30).probe("u2")
                    }
                    GridRow {
                        Color.green.gridCellUnsizedAxes(.vertical).probe("unsizedV")
                        Color.orange.gridCellUnsizedAxes(.horizontal).probe("unsizedH")
                    }
                    GridRow {
                        Color.purple.gridCellUnsizedAxes([.horizontal, .vertical]).probe("unsizedBoth")
                        Cell(.pink, 10, 14).probe("u3")
                    }
                }
                .frame(width: 133, height: 130)
                .probe("unsized")
            }
            HStack(alignment: .top, spacing: 16) {
                HStack(spacing: 6) {
                    Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                        GridRow {
                            Cell(.red, 40, 14).probe("d1")
                            Cell(.blue, 30, 14).probe("d2")
                        }
                        Divider().probe("divider")
                        GridRow {
                            Cell(.green, 20, 14)
                            Cell(.orange, 50, 14).probe("d3")
                        }
                    }
                    .probe("divided")
                    Cell(.gray, 20, 20).probe("beside")
                }
                .frame(width: 170)
                .probe("dividedRow")
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Cell(.red, 40, 14)
                        Cell(.blue, 30, 14)
                    }
                    Divider().gridCellUnsizedAxes(.horizontal).probe("dividerUnsized")
                    Cell(.purple, 24, 10).probe("plainFixed")
                }
                .probe("between")
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Cell(.red, 20, 14).probe("p1")
                        Cell(.blue, 20, 14).probe("p2")
                    }
                    GridRow {
                        Cell(.green, 70, 14).gridCellColumns(4).probe("past")
                    }
                    GridRow {
                        Cell(.orange, 10, 14).probe("p3")
                        Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                            GridRow { Cell(.purple, 12, 8); Cell(.pink, 12, 8) }
                            GridRow { Cell(.pink, 12, 8); Cell(.purple, 12, 8) }
                        }
                        .probe("nested")
                    }
                }
                .probe("spans")
            }
            HStack(alignment: .top, spacing: 16) {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Color.red.frame(minWidth: 20, idealWidth: 80, maxWidth: 80).frame(height: 14).probe("q1")
                        Color.blue.frame(minWidth: 20, idealWidth: 60, maxWidth: 60).frame(height: 14).probe("q2")
                        Cell(.green, 30, 14).probe("q3")
                    }
                    GridRow {
                        Color.orange.frame(height: 10).probe("q4")
                        Cell(.purple, 10, 10).probe("q5")
                    }
                }
                .frame(width: 130)
                .probe("squeezed")
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Cell(.red, 30, 14).probe("f1")
                        Cell(.blue, 20, 14).probe("f2")
                    }
                    Color.pink.frame(height: 8).probe("plainFlexible")
                }
                .frame(width: 120)
                .probe("flexibleBetween")
            }
            HStack(spacing: 10) {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow { Cell(.red, 30, 14).probe("t1"); Color.green.probe("tallCell") }
                    GridRow { Cell(.blue, 10, 10).probe("t2"); Cell(.blue, 10, 10) }
                }
                .frame(width: 100, height: 60).probe("oneFlexibleRow")
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow { Color.red.probe("share1") }
                    GridRow { Color.green.probe("share2") }
                    GridRow { Cell(.blue, 10, 10).probe("share3") }
                }
                .frame(width: 60, height: 60).probe("twoFlexibleRows")
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow { Cell(.red, 10, 30).probe("m1"); Color.orange.probe("m2") }
                    GridRow { Color.green.probe("m3"); Cell(.blue, 10, 10).probe("m4") }
                }
                .frame(width: 80, height: 60).probe("mixedRows")
            }
            HStack(spacing: 10) {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Color.green.frame(height: 10).layoutPriority(1).probe("y1")
                        Color.orange.frame(height: 10).probe("y2")
                        Cell(.purple, 30, 10).probe("y3")
                    }
                }
                .frame(width: 130).probe("priority")
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Color.green.frame(height: 10).layoutPriority(-1).probe("z1")
                        Color.orange.frame(height: 10).probe("z2")
                        Cell(.purple, 30, 10).probe("z3")
                    }
                }
                .frame(width: 130).probe("lowPriority")
            }
            HStack(spacing: 10) {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Color.red.frame(minWidth: 20, idealWidth: 80, maxWidth: 80).frame(height: 14).probe("x1a")
                        Color.blue.frame(minWidth: 20, idealWidth: 60, maxWidth: 60).frame(height: 14).probe("x1b")
                        Cell(.green, 30, 14).probe("x1c")
                    }
                }
                .frame(width: 200).probe("roomy")
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Color.red.frame(minWidth: 50, idealWidth: 80, maxWidth: 80).frame(height: 14).probe("x2a")
                        Color.blue.frame(minWidth: 20, idealWidth: 60, maxWidth: 60).frame(height: 14).probe("x2b")
                        Cell(.green, 30, 14).probe("x2c")
                    }
                }
                .frame(width: 130).probe("minimums")
            }
            HStack(spacing: 10) {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Color.red.frame(minWidth: 20, idealWidth: 80, maxWidth: 80).frame(height: 14).probe("x3a")
                        Color.blue.frame(minWidth: 20, idealWidth: 30, maxWidth: 30).frame(height: 14).probe("x3b")
                        Cell(.green, 30, 14).probe("x3c")
                    }
                }
                .frame(width: 130).probe("smallIdeal")
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Color.red.frame(minWidth: 20, idealWidth: 80, maxWidth: 80).frame(height: 14).probe("x4a")
                        Color.blue.frame(height: 14).probe("x4b")
                    }
                }
                .frame(width: 130).probe("cappedAndFree")
            }
        }
        .probe("stack")
    }

    /// Spacers as cells and between rows, and priorities on rows (`grid/spacers`): a spacer in
    /// a row beside fixed cells, with a least length, under a wider cell, unsized on an axis,
    /// between two rows; flexible rows with a layout priority on one, and on its cell.
    public static let spacers = Fixture("grid/spacers", size: CGSize(width: 440, height: 760)) {
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 16) {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Cell(.red, 30, 20).probe("s1a")
                        Spacer().probe("s1spacer")
                        Cell(.blue, 30, 20).probe("s1b")
                    }
                }
                .frame(width: 200, height: 40)
                .border(.gray)
                .probe("inRow")
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Cell(.red, 30, 20).probe("s2a")
                        Spacer(minLength: 40).probe("s2spacer")
                        Cell(.blue, 30, 20).probe("s2b")
                    }
                }
                .frame(width: 90, height: 40)
                .border(.gray)
                .probe("minLength")
            }
            HStack(alignment: .top, spacing: 16) {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Cell(.red, 30, 20).probe("s3a")
                        Cell(.green, 50, 20).probe("s3wide")
                        Cell(.blue, 30, 20).probe("s3b")
                    }
                    GridRow {
                        Cell(.orange, 20, 14).probe("s3c")
                        Spacer().probe("s3spacer")
                        Cell(.purple, 20, 14).probe("s3d")
                    }
                }
                .frame(width: 200, height: 70)
                .border(.gray)
                .probe("underWide")
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Cell(.red, 30, 20).probe("s4a")
                        Spacer().gridCellUnsizedAxes(.horizontal).probe("s4spacer")
                        Cell(.blue, 30, 20).probe("s4b")
                    }
                }
                .frame(width: 180, height: 70)
                .border(.gray)
                .probe("unsizedSpacer")
            }
            HStack(alignment: .top, spacing: 16) {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Cell(.red, 30, 20).probe("s5a")
                        Cell(.blue, 40, 20).probe("s5b")
                    }
                    Spacer().probe("s5spacer")
                    GridRow {
                        Cell(.green, 30, 20).probe("s5c")
                        Cell(.orange, 40, 20).probe("s5d")
                    }
                }
                .frame(width: 120, height: 110)
                .border(.gray)
                .probe("betweenRows")
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Color.red.probe("p1a")
                        Color.blue.probe("p1b")
                    }
                    GridRow {
                        Color.green.layoutPriority(1).probe("p1c")
                        Color.orange.probe("p1d")
                    }
                    GridRow {
                        Cell(.purple, 20, 10).probe("p1e")
                        Cell(.pink, 20, 10).probe("p1f")
                    }
                }
                .frame(width: 100, height: 110)
                .border(.gray)
                .probe("rowPriority")
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Color.red.frame(minHeight: 10).probe("p2a")
                        Cell(.blue, 20, 14).probe("p2b")
                    }
                    GridRow {
                        Color.green.frame(minHeight: 30).layoutPriority(1).probe("p2c")
                        Cell(.orange, 20, 14).probe("p2d")
                    }
                    GridRow {
                        Color.purple.frame(minHeight: 10).layoutPriority(-1).probe("p2e")
                        Cell(.pink, 20, 14).probe("p2f")
                    }
                }
                .frame(width: 100, height: 110)
                .border(.gray)
                .probe("rowPriorities")
            }
            HStack(alignment: .top, spacing: 16) {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Cell(.red, 30, 20).probe("f1a")
                        Spacer().probe("f1s")
                        Cell(.green, 50, 20).probe("f1b")
                        Spacer().probe("f1t")
                    }
                    GridRow {
                        Cell(.orange, 20, 14).probe("f1c")
                        Cell(.purple, 40, 14).probe("f1d")
                        Cell(.orange, 20, 14).probe("f1e")
                        Cell(.purple, 10, 14).probe("f1f")
                    }
                }
                .frame(width: 300, height: 70).border(.gray).probe("twoSpacers")
            }
            HStack(alignment: .top, spacing: 16) {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Cell(.red, 30, 20).probe("f2a")
                        Spacer().probe("f2s")
                        Color.green.probe("f2b")
                    }
                    GridRow {
                        Cell(.orange, 20, 14).probe("f2c")
                        Cell(.purple, 40, 14).probe("f2d")
                        Cell(.orange, 20, 14).probe("f2e")
                    }
                }
                .frame(width: 200, height: 70).border(.gray).probe("besideFlexible")
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Cell(.red, 30, 20).probe("e5a")
                        Cell(.green, 50, 20).probe("e5wide")
                    }
                    GridRow {
                        Cell(.orange, 20, 14).probe("e5c")
                        Spacer(minLength: 20).probe("e5x")
                    }
                }
                .frame(width: 180, height: 70).border(.gray).probe("longUnderWide")
            }
            HStack(alignment: .top, spacing: 16) {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Cell(.red, 30, 20).probe("g1a")
                        Cell(.green, 50, 20).probe("g1b")
                    }
                    GridRow {
                        Cell(.orange, 20, 14).probe("g1c")
                        Spacer().probe("g1s")
                    }
                    GridRow {
                        Cell(.orange, 20, 30).probe("g1d")
                        Spacer().probe("g1t")
                    }
                }
                .frame(width: 200, height: 150).border(.gray).probe("spacerRows")
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Cell(.red, 30, 20).probe("g3a")
                        Cell(.red, 50, 20).probe("g3b")
                    }
                    Spacer(minLength: 100).probe("g3s")
                }
                .frame(width: 200, height: 150).border(.gray).probe("longBetweenRows")
            }
        }
        .padding(12)
    }

    /// Spacers and priorities in the cases `grid/spacers` left out: spacer columns whose equal
    /// share is below one's minimum, spacers beside cells with a priority, priorities on
    /// columns, and spanning flexible cells with one.
    public static let spacerPriorities = Fixture("grid/spacer-priorities", size: CGSize(width: 440, height: 420)) {
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 16) {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Cell(.red, 30, 20).probe("u1a")
                        Spacer(minLength: 10).probe("u1small")
                        Cell(.blue, 30, 20).probe("u1b")
                        Spacer(minLength: 70).probe("u1large")
                        Cell(.green, 30, 20).probe("u1c")
                    }
                }
                .frame(width: 200, height: 40)
                .border(.gray)
                .probe("unevenMinimums")
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Cell(.red, 30, 20).probe("u2a")
                        Spacer(minLength: 10).probe("u2small")
                        Cell(.blue, 30, 20).probe("u2b")
                        Spacer(minLength: 70).probe("u2large")
                    }
                }
                .frame(width: 150, height: 40)
                .border(.gray)
                .probe("tightMinimums")
            }
            HStack(alignment: .top, spacing: 16) {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Cell(.red, 30, 20).probe("u3a")
                        Spacer().layoutPriority(1).probe("u3first")
                        Spacer().probe("u3second")
                        Cell(.blue, 30, 20).probe("u3b")
                    }
                }
                .frame(width: 200, height: 40)
                .border(.gray)
                .probe("spacerPriority")
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Color.red.probe("u4plain")
                        Spacer().probe("u4spacer")
                        Color.blue.layoutPriority(1).probe("u4first")
                    }
                }
                .frame(width: 180, height: 40)
                .border(.gray)
                .probe("colourPriority")
            }
            HStack(alignment: .top, spacing: 16) {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Color.red.probe("u5a")
                        Color.blue.layoutPriority(1).probe("u5b")
                        Cell(.green, 30, 20).probe("u5c")
                    }
                    GridRow {
                        Cell(.orange, 20, 14).probe("u5d")
                        Color.purple.probe("u5e")
                        Color.pink.probe("u5f")
                    }
                }
                .frame(width: 200, height: 60)
                .border(.gray)
                .probe("columnPriority")
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Color.red.gridCellColumns(2).layoutPriority(1).probe("u6span")
                        Color.blue.probe("u6b")
                    }
                    GridRow {
                        Cell(.orange, 20, 14).probe("u6c")
                        Cell(.green, 30, 14).probe("u6d")
                        Cell(.purple, 20, 14).probe("u6e")
                    }
                }
                .frame(width: 180, height: 60)
                .border(.gray)
                .probe("spanPriority")
            }
            HStack(alignment: .top, spacing: 16) {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Cell(.red, 30, 20).probe("u7a")
                        Cell(.blue, 40, 20).probe("u7b")
                    }
                    Spacer(minLength: 10).probe("u7small")
                    GridRow {
                        Cell(.green, 30, 20).probe("u7c")
                        Cell(.orange, 40, 20).probe("u7d")
                    }
                    Spacer(minLength: 40).probe("u7large")
                }
                .frame(width: 120, height: 110)
                .border(.gray)
                .probe("spacerRowsMinimums")
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Color.red.gridCellColumns(2).probe("u8span")
                        Color.blue.layoutPriority(1).probe("u8b")
                    }
                    GridRow {
                        Cell(.orange, 20, 14).probe("u8c")
                        Cell(.green, 30, 14).probe("u8d")
                        Cell(.purple, 20, 14).probe("u8e")
                    }
                }
                .frame(width: 180, height: 60)
                .border(.gray)
                .probe("spanFlexible")
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// Priorities in the pairs `grid/spacer-priorities` left out: spacers of two raised levels
    /// (and with minimums), a spacer and a flexible column of one raised level, two spacers of
    /// one level, a spanning cell and a column of one level, a lowered priority, priorities
    /// down a column of rows, and a priority on one cell of a flexible column.
    public static let priorityPairs = Fixture("grid/priority-pairs", size: CGSize(width: 440, height: 400)) {
        VStack(spacing: 12) {
            HStack(alignment: .top, spacing: 16) {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Cell(.red, 30, 20).probe("p1a")
                        Spacer().layoutPriority(2).probe("p1two")
                        Spacer().layoutPriority(1).probe("p1one")
                        Spacer().probe("p1none")
                        Cell(.blue, 30, 20).probe("p1b")
                    }
                }
                .frame(width: 200, height: 40)
                .border(.gray)
                .probe("twoLevels")
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Cell(.red, 30, 20).probe("p2a")
                        Spacer(minLength: 40).layoutPriority(1).probe("p2one")
                        Spacer(minLength: 40).layoutPriority(2).probe("p2two")
                        Cell(.blue, 30, 20).probe("p2b")
                    }
                }
                .frame(width: 200, height: 40)
                .border(.gray)
                .probe("twoLevelMinimums")
            }
            HStack(alignment: .top, spacing: 16) {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Cell(.red, 30, 20).probe("p3a")
                        Spacer().layoutPriority(1).probe("p3spacer")
                        Color.blue.layoutPriority(1).probe("p3colour")
                    }
                }
                .frame(width: 200, height: 40)
                .border(.gray)
                .probe("spacerAndColumn")
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Spacer().layoutPriority(1).probe("p4first")
                        Cell(.red, 30, 20).probe("p4a")
                        Spacer().layoutPriority(1).probe("p4second")
                    }
                }
                .frame(width: 200, height: 40)
                .border(.gray)
                .probe("equalSpacers")
            }
            HStack(alignment: .top, spacing: 16) {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Color.red.gridCellColumns(2).layoutPriority(1).probe("p5span")
                        Color.blue.layoutPriority(1).probe("p5b")
                    }
                    GridRow {
                        Cell(.orange, 20, 14).probe("p5c")
                        Cell(.purple, 30, 14).probe("p5d")
                        Cell(.pink, 20, 14).probe("p5e")
                    }
                }
                .frame(width: 180, height: 60)
                .border(.gray)
                .probe("spanAndColumn")
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Color.red.layoutPriority(-1).probe("p6low")
                        Color.blue.probe("p6plain")
                        Cell(.green, 30, 20).probe("p6c")
                    }
                }
                .frame(width: 200, height: 40)
                .border(.gray)
                .probe("negativePriority")
            }
            HStack(alignment: .top, spacing: 16) {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Color.red.layoutPriority(1).probe("p7top")
                    }
                    GridRow {
                        Color.blue.probe("p7middle")
                    }
                    GridRow {
                        Cell(.green, 30, 20).probe("p7bottom")
                    }
                }
                .frame(width: 120, height: 90)
                .border(.gray)
                .probe("rowPriorities")
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Color.red.probe("p8a")
                        Color.blue.probe("p8b")
                    }
                    GridRow {
                        Color.green.layoutPriority(1).probe("p8c")
                        Cell(.orange, 30, 20).probe("p8d")
                    }
                }
                .frame(width: 200, height: 60)
                .border(.gray)
                .probe("priorityInColumn")
            }
        }
        .padding(12)
    }

    /// Rows of flexible cells under an offered height, and columns of them under no width.
    public static let flexibleRows = Fixture("grid/flexible-rows", size: CGSize(width: 420, height: 300)) { flexibleRowsBody() }

    @MainActor static func flexibleRowsBody() -> some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    GridRow { Color.red.probe("a11"); Color.orange }
                    GridRow { Color.yellow; Color.green.probe("a22") }
                }
                .frame(width: 70, height: 60).probe("a")
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    GridRow { Text("A").probe("bText"); Text("B") }
                    GridRow { Color.red.probe("bFlex"); Color.orange }
                }
                .frame(width: 70, height: 60).probe("b")
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    GridRow { Color.red.frame(height: 12).probe("cFixed") }
                    GridRow { Color.orange.probe("cFlex") }
                    GridRow { Color.green.frame(minHeight: 30).probe("cMin") }
                }
                .frame(width: 40, height: 80).probe("c")
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    GridRow { Text("A").probe("dText"); Color.red.probe("dFlex") }
                    GridRow { Text("B"); Color.orange.frame(height: 10).probe("dFixed") }
                }
                .frame(width: 70, height: 60).probe("d")
            }
            HStack(spacing: 12) {
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    GridRow { Color.red.probe("e11"); Color.orange }
                    GridRow { Color.yellow; Color.green }
                }
                .fixedSize().probe("e")
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    GridRow { Color.red.probe("f11"); Color.orange }
                    GridRow { Color.yellow; Color.green }
                }
                .fixedSize(horizontal: false, vertical: true).frame(width: 70).probe("f")
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    GridRow { Color.red.probe("g11"); Color.orange }
                    GridRow { Color.yellow; Color.green }
                }
                .fixedSize(horizontal: true, vertical: false).frame(height: 50).probe("g")
                Grid(verticalSpacing: 2) {
                    GridRow { Text("A").probe("hText") }
                    GridRow { Text("B") }
                    GridRow { Color.red.probe("hFlex") }
                }
                .frame(width: 30, height: 30).probe("h")
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    GridRow { Color.red.frame(maxHeight: 15).probe("iMax") }
                    GridRow { Color.orange.probe("iFlex") }
                }
                .frame(width: 30, height: 60).probe("i")
            }
        }
        .probe("stack")
    }

    /// `gridCellUnsizedAxes` on cells of every kind (`grid/unsized`), gaps 2. Row 0: a fixed box
    /// wider than its column, a view of 40 to 90 with an ideal of 50 offered 160, the same
    /// offered nothing, and beside a flexible column in 160. Row 1: a box across two columns, a
    /// minimum across two, a fixed box taller than its row, a view of 26 to 60 tall. Row 2: a
    /// grid offered less than a box across its columns, a spacer beside a colour with and
    /// without a cell between, and default gaps between spacers.
    public static let unsized = Fixture("grid/unsized", size: CGSize(width: 560, height: 330)) {
        VStack(spacing: 20) {
            HStack(spacing: 20) {
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    GridRow { Cell(.red, 20, 20); Color.blue.frame(width: 70, height: 9).gridCellUnsizedAxes(.horizontal).probe("a1") }
                    GridRow { Cell(.red, 10, 10); Cell(.green, 14, 10).probe("a2") }
                }.probe("a").border(.black)
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    GridRow { Cell(.red, 20, 20); Color.blue.frame(minWidth: 40, idealWidth: 50, maxWidth: 90, maxHeight: 9).gridCellUnsizedAxes(.horizontal).probe("b1") }
                    GridRow { Cell(.red, 10, 10); Cell(.green, 14, 10).probe("b2") }
                }.probe("b").border(.black).frame(width: 110, height: 40)
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    GridRow { Cell(.red, 20, 20); Color.blue.frame(minWidth: 40, idealWidth: 50, maxWidth: 90, idealHeight: 9).gridCellUnsizedAxes(.horizontal).probe("c1") }
                    GridRow { Cell(.red, 10, 10); Cell(.green, 14, 10).probe("c2") }
                }.fixedSize().probe("c").border(.black)
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    GridRow { Color.red.probe("d0"); Color.blue.frame(minWidth: 40, idealWidth: 50, maxWidth: 90).gridCellUnsizedAxes(.horizontal).probe("d1") }
                    GridRow { Cell(.red, 10, 10); Cell(.green, 14, 10).probe("d2") }
                }.probe("d").border(.black).frame(width: 130, height: 40)
            }
            HStack(spacing: 20) {
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    GridRow { Cell(.red, 20, 20).probe("e0"); Cell(.green, 30, 20).probe("e2") }
                    Color.blue.frame(width: 90, height: 6).gridCellUnsizedAxes(.horizontal).probe("e1")
                }.probe("e").border(.black)
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    GridRow { Cell(.red, 20, 20).probe("f0"); Cell(.green, 30, 20).probe("f2") }
                    Color.blue.frame(minWidth: 80, minHeight: 7).gridCellUnsizedAxes([.horizontal, .vertical]).probe("f1")
                }.probe("f").border(.black).frame(width: 90, height: 60)
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    GridRow { Cell(.red, 20, 20).probe("g0"); Color.blue.frame(width: 9, height: 44).gridCellUnsizedAxes(.vertical).probe("g1") }
                    GridRow { Cell(.red, 10, 10); Cell(.green, 14, 10).probe("g2") }
                }.probe("g").border(.black)
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    GridRow { Cell(.red, 20, 20).probe("h0"); Color.blue.frame(width: 14).frame(minHeight: 26, idealHeight: 33, maxHeight: 60).gridCellUnsizedAxes(.vertical).probe("h1") }
                    GridRow { Cell(.red, 10, 10); Color.green.frame(width: 14).probe("h2") }
                }.probe("h").border(.black).frame(height: 70)
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    GridRow { Color.blue.gridCellUnsizedAxes(.vertical).probe("i1"); Color.orange.gridCellUnsizedAxes(.vertical) }
                    GridRow { Cell(.red, 20, 30).probe("i2"); Cell(.green, 14, 10) }
                }.probe("i").border(.black).frame(width: 40, height: 60)
            }
            HStack(spacing: 30) {
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    GridRow { Color.red.probe("j0"); Color.green.probe("j2") }
                    Cell(.blue, 90, 6).gridCellColumns(2).probe("j1")
                }.probe("j").border(.black).frame(width: 50, height: 30)
                Grid { GridRow { Cell(.red, 20, 20).probe("k0"); Spacer(minLength: 15).probe("k1"); Color.blue.probe("k2") } }.probe("k").border(.black).frame(width: 100, height: 30)
                Grid { GridRow { Spacer(minLength: 10); Color.blue.probe("l1"); Spacer(minLength: 10) } }.probe("l").border(.black).frame(width: 80, height: 30)
                Grid { GridRow { Cell(.red, 20, 20).probe("m0"); Spacer(); Spacer(); Cell(.green, 14, 20).probe("m1") } }.probe("m").border(.black).frame(width: 90, height: 30)
            }
        }
        .probe("stack")
    }

    /// `grid/unsized` on iOS.
    public static let iOSUnsized = Fixture("ios/layout/grid-unsized", size: unsized.size) { unsized.content() }.platform(.iOS)

    /// Growing cells with a least size in a grid offered less than they need (`grid/minimums`),
    /// gaps 2, each in a bordered box of its own size. Row 0: beside a fixed cell, beside
    /// another growing cell, last of three, over a fixed wider cell. Row 1: across two columns,
    /// a fixed cell across two growing columns, rows with a least height.
    public static let minimums = Fixture("grid/minimums", size: CGSize(width: 420, height: 170)) {
        VStack(spacing: 30) {
            HStack(spacing: 60) {
                Grid(horizontalSpacing: 2, verticalSpacing: 2) { GridRow { Cell(.red, 20, 10).probe("a0"); Color.blue.frame(minWidth: 25).probe("a1") } }.probe("a").border(.black).frame(width: 30, height: 20)
                Grid(horizontalSpacing: 2, verticalSpacing: 2) { GridRow { Color.blue.frame(minWidth: 40).probe("b0"); Color.green.probe("b1") } }.probe("b").border(.black).frame(width: 60, height: 20)
                Grid(horizontalSpacing: 2, verticalSpacing: 2) { GridRow { Color.red.probe("c0"); Color.green.probe("c1"); Color.blue.frame(minWidth: 40).probe("c2") } }.probe("c").border(.black).frame(width: 64, height: 20)
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    GridRow { Color.blue.frame(minWidth: 15).probe("d0"); Color.green.probe("d1") }
                    GridRow { Cell(.red, 30, 6); Cell(.orange, 3, 6) }
                }.probe("d").border(.black).frame(width: 24, height: 20)
            }
            HStack(spacing: 50) {
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    GridRow { Cell(.red, 10, 6).probe("e0"); Cell(.orange, 10, 6).probe("e1") }
                    GridRow { Color.blue.frame(minWidth: 50).gridCellColumns(2).probe("e2") }
                }.probe("e").border(.black).frame(width: 30, height: 20)
                Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                    GridRow { Color.red.probe("f0"); Color.green.probe("f1") }
                    Cell(.blue, 70, 6).gridCellColumns(2).probe("f2")
                }.probe("f").border(.black).frame(width: 40, height: 20)
                Grid(horizontalSpacing: 2, verticalSpacing: 2) { GridRow { Color.blue.frame(minHeight: 30).probe("g0") }; GridRow { Color.green.probe("g1") } }.probe("g").border(.black).frame(width: 40, height: 40)
                Grid(horizontalSpacing: 2, verticalSpacing: 2) { GridRow { Color.blue.frame(minHeight: 30).probe("h0") }; GridRow { Color.green.probe("h1") } }.probe("h").border(.black).frame(width: 40, height: 20)
            }
        }
        .probe("stack")
    }

    /// `grid/minimums` on iOS.
    public static let iOSMinimums = Fixture("ios/layout/grid-minimums", size: minimums.size) { minimums.content() }.platform(.iOS)

    public static let all: [Fixture] = [minimums, iOSMinimums, unsized, iOSUnsized, basic, spacing, modifiers, alignment, flexible, growingSpans, forms, spacers, spacerPriorities, priorityPairs, flexibleRows]
}
