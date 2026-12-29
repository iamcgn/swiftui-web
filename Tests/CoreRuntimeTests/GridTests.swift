// Grid (Phase 2): column sizing from rigid cells, flexible columns sharing a proposal, spanning
// cells spreading extra width, anchors and column alignment, vertical spacing from cells.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct GridTests {
    private func runtime<V: View>(_ view: V, size: CGSize = CGSize(width: 300, height: 200)) -> Runtime {
        let runtime = Runtime()
        runtime.mount(view)
        runtime.layout(in: size)
        return runtime
    }

    @Test func rigidColumnsAndSpans() {
        let r = runtime(Grid(horizontalSpacing: 10, verticalSpacing: 5) {
            GridRow {
                Color.red.frame(width: 20, height: 10)._probe("a")
                Color.red.frame(width: 40, height: 20)._probe("b")
            }
            GridRow {
                Color.blue.frame(width: 90, height: 10).gridCellColumns(2)._probe("wide")
            }
            GridRow {
                Color.green.frame(width: 10, height: 10).gridCellAnchor(.topTrailing)._probe("anchored")
                Color.green.frame(width: 10, height: 10).gridColumnAlignment(.trailing)._probe("trailing")
            }
        }._probe("grid"))
        // Columns 20 and 40 plus the 10 gap = 70; the 90-wide span adds 10 to each column: 30 + 10 + 50.
        #expect(r.probeFrames["grid"]?.size == CGSize(width: 90, height: 50))
        let grid = r.probeFrames["grid"]!
        #expect(r.probeFrames["a"] == CGRect(x: grid.minX + 5, y: grid.minY + 5, width: 20, height: 10))   // centred in 30 × 20
        #expect(r.probeFrames["wide"] == CGRect(x: grid.minX, y: grid.minY + 25, width: 90, height: 10))
        #expect(r.probeFrames["anchored"] == CGRect(x: grid.minX + 20, y: grid.minY + 40, width: 10, height: 10))
        #expect(r.probeFrames["trailing"] == CGRect(x: grid.minX + 80, y: grid.minY + 40, width: 10, height: 10))
    }

    @Test func flexibleColumnsShareTheProposal() {
        let r = runtime(Grid(horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow {
                Color.red.frame(height: 10)._probe("flex1")
                Color.blue.frame(width: 50, height: 10)._probe("rigid")
                Color.green.frame(height: 10)._probe("flex2")
            }
        }.frame(width: 250)._probe("grid"))
        #expect(r.probeFrames["flex1"]?.width == 100 && r.probeFrames["flex2"]?.width == 100 && r.probeFrames["rigid"]?.width == 50)
        // A flexible spanning child fills the row and spreads the extra over its columns.
        let s = runtime(Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow {
                Color.red.frame(width: 20, height: 10)._probe("a")
                Color.blue.frame(width: 40, height: 10)._probe("b")
            }
            Color.green.frame(height: 4)._probe("divider")
        }.frame(width: 200)._probe("grid"))
        #expect(s.probeFrames["divider"]?.width == 200)
        #expect(s.probeFrames["b"]?.minX == s.probeFrames["grid"]!.minX + 20 + 70)   // column 1 grew by 70
    }

    // Measured on macOS 27 (`grid/forms`).
    @Test func columnsSqueezeToTheirCellsMinimums() {
        let r = runtime(Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            GridRow {
                Color.red.frame(minWidth: 20, idealWidth: 80, maxWidth: 80).frame(height: 14)._probe("a")
                Color.blue.frame(minWidth: 20, idealWidth: 30, maxWidth: 30).frame(height: 14)._probe("b")
                Color.green.frame(width: 30, height: 14)._probe("c")
            }
        }.frame(width: 130)._probe("grid"))
        // 118 for the columns: the fixed one keeps 30, the one with least to give is offered
        // half the rest and stays 30, the other takes what is left.
        #expect(r.probeFrames["a"]?.width == 58 && r.probeFrames["b"]?.width == 30 && r.probeFrames["c"]?.width == 30)
        // With room for the ideals nothing grows past them.
        let roomy = runtime(Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            GridRow {
                Color.red.frame(minWidth: 20, idealWidth: 80, maxWidth: 80).frame(height: 14)._probe("a")
                Color.green.frame(width: 30, height: 14)._probe("c")
            }
        }.frame(width: 200)._probe("grid"))
        #expect(roomy.probeFrames["a"]?.width == 80)
    }

    @Test func aColumnOfHigherPriorityIsServedFirst() {
        let r = runtime(Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            GridRow {
                Color.green.frame(height: 10).layoutPriority(1)._probe("first")
                Color.orange.frame(height: 10)._probe("second")
                Color.purple.frame(width: 30, height: 10)._probe("fixed")
            }
        }.frame(width: 130)._probe("grid"))
        // Everything but the gaps goes to the priority column; the fixed one still takes its
        // 30, so the row runs 30 pt past the 130.
        #expect(r.probeFrames["first"]?.width == 118 && r.probeFrames["second"]?.width == 0 && r.probeFrames["fixed"]?.width == 30)
        #expect(r.probeFrames["fixed"]!.maxX - r.probeFrames["first"]!.minX == 160)
    }

    @Test func flexibleRowsShareTheHeight() {
        let r = runtime(Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            GridRow { Color.red._probe("one") }
            GridRow { Color.green._probe("two") }
            GridRow { Color.blue.frame(width: 10, height: 10)._probe("fixed") }
        }.frame(width: 60, height: 60))
        #expect(r.probeFrames["one"]?.height == 19 && r.probeFrames["two"]?.height == 19 && r.probeFrames["fixed"]?.height == 10)
        // A flexible row keeps its fixed cell's height when its share is less.
        let mixed = runtime(Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            GridRow { Color.red.frame(width: 10, height: 30); Color.orange._probe("over") }
            GridRow { Color.green._probe("under"); Color.blue.frame(width: 10, height: 10) }
        }.frame(width: 80, height: 60))
        #expect(mixed.probeFrames["over"]?.height == 30 && mixed.probeFrames["under"]?.height == 27)
    }

    @Test func aFlexibleCellThatDoesNotSizeItsColumnStillCountsInTheSharing() {
        let r = runtime(Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            GridRow { Color.red.frame(width: 40, height: 20); Color.red.frame(width: 30, height: 30)._probe("fixed") }
            GridRow { Color.green.gridCellUnsizedAxes(.vertical)._probe("wide"); Color.blue.gridCellUnsizedAxes(.horizontal)._probe("tall") }
        }.frame(width: 133, height: 130)._probe("frame"))
        // 127 for two columns: the flexible one takes half; the other keeps its 30.
        #expect(r.probeFrames["wide"]?.width == 63.5 && r.probeFrames["tall"]?.width == 30)
    }

    @Test func aSpanPastTheColumnsLeavesThemAtTheirWidths() {
        let r = runtime(Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            GridRow { Color.red.frame(width: 20, height: 14)._probe("a"); Color.blue.frame(width: 26, height: 14)._probe("b") }
            GridRow { Color.green.frame(width: 70, height: 14).gridCellColumns(4)._probe("past") }
        }._probe("grid"))
        let grid = r.probeFrames["grid"]!
        #expect(grid.width == 70)
        #expect(r.probeFrames["a"]?.minX == grid.minX && r.probeFrames["b"]?.minX == grid.minX + 26)
    }
    /// Measured on macOS 27.0.1 (`grid/spacers`): spacers take what is left over once every
    /// column and row has its size, not a share of the offer.
    @Test func spacersTakeWhatTheGridHasLeftOver() {
        let r = Runtime()
        r.mount(Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            GridRow {
                Color.red.frame(width: 30, height: 20)._probe("a")
                Color.green.frame(width: 50, height: 20)._probe("wide")
                Color.blue.frame(width: 30, height: 20)._probe("b")
            }
            GridRow {
                Color.orange.frame(width: 20, height: 14)
                Spacer()._probe("spacer")
                Color.purple.frame(width: 20, height: 14)
            }
        }._probe("grid").frame(width: 200, height: 70))
        r.layout(in: CGSize(width: 200, height: 70))
        let grid = r.probeFrames["grid"]!, spacer = r.probeFrames["spacer"]!
        // 200 - 12 of gaps - 30 - 50 - 30 = 78 for the spacer; its column is the wider of 50 and 78.
        // 70 - 6 - 20 - 14 = 30 for its row.
        #expect(spacer.size == CGSize(width: 78, height: 30), "\(spacer)")
        #expect(grid.size == CGSize(width: 150, height: 56), "\(grid)")
    }

    /// Measured on macOS 27.0.1 (`grid/priority-pairs`): a spacer and a flexible column of one
    /// raised priority share everything but the gaps; so do a flexible column and the columns
    /// a flexible cell of its priority spans.
    @Test func cellsOfOneRaisedPriorityShare() {
        let r = Runtime()
        r.mount(VStack(spacing: 0) {
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                GridRow {
                    Color.red.frame(width: 30, height: 20)._probe("fixed")
                    Spacer().layoutPriority(1)._probe("spacer")
                    Color.blue.layoutPriority(1)._probe("colour")
                }
            }.frame(width: 200, height: 40)
            Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                GridRow {
                    Color.red.gridCellColumns(2).layoutPriority(1)._probe("span")
                    Color.blue.layoutPriority(1)._probe("column")
                }
                GridRow {
                    Color.orange.frame(width: 20, height: 14)._probe("c")
                    Color.purple.frame(width: 30, height: 14)._probe("d")
                    Color.pink.frame(width: 20, height: 14)
                }
            }.frame(width: 180, height: 60)
        })
        r.layout(in: CGSize(width: 200, height: 100))
        #expect(r.probeFrames["spacer"]!.width == 94 && r.probeFrames["colour"]!.width == 94 && r.probeFrames["fixed"]!.width == 30)
        #expect(r.probeFrames["span"]!.width == 118 && r.probeFrames["column"]!.width == 56)
        // The span's 20 and 30 pt columns grow equally, to 51 and 61.
        #expect(abs(r.probeFrames["d"]!.midX - r.probeFrames["c"]!.midX - 62) < 0.001)
    }

    /// A spacer's least length is no width the flexible column leaves room for: the colour takes
    /// all but the fixed cell and the gaps, and the grid runs over by the spacer's 40 (measured on
    /// macOS 27.0.1; `grid/unsized` has the same with 15). A fixed cell of 40 in the spacer's
    /// column does hold its width.
    @Test(arguments: [false, true]) func aSpacerBesideAFlexibleColumn(overACell: Bool) {
        let r = Runtime()
        r.mount(Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            GridRow {
                Color.red.frame(width: 30, height: 20)
                Spacer(minLength: overACell ? 8 : 40)._probe("spacer")
                Color.green._probe("flexible")
            }
            if overACell {
                GridRow {
                    Color.red.frame(width: 30, height: 14)
                    Color.blue.frame(width: 40, height: 14)
                    Color.blue.frame(width: 20, height: 14)
                }
            }
        }._probe("grid").frame(width: 300, height: 70))
        r.layout(in: CGSize(width: 300, height: 70))
        #expect(r.probeFrames["spacer"]!.size == CGSize(width: 40, height: overACell ? 50 : 70), "\(r.probeFrames["spacer"]!)")
        #expect(r.probeFrames["flexible"]!.width == (overACell ? 218 : 258))
        #expect(r.probeFrames["grid"]!.width == (overACell ? 300 : 340))
    }

    @Test func aRowOfHigherPriorityIsServedFirst() {
        let r = Runtime()
        r.mount(Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            GridRow { Color.red._probe("plain") }
            GridRow { Color.green.layoutPriority(1)._probe("first") }
            GridRow { Color.purple.frame(width: 20, height: 10)._probe("fixed") }
        }._probe("grid").frame(width: 100, height: 110))
        r.layout(in: CGSize(width: 100, height: 110))
        // Everything but the gaps to the row of priority 1; the fixed row keeps its 10, 10 pt over.
        #expect(r.probeFrames["first"]!.height == 98 && r.probeFrames["plain"]!.height == 0 && r.probeFrames["fixed"]!.height == 10)
        #expect(r.probeFrames["grid"]!.height == 120)
    }

    /// `grid/spacer-priorities`: spacers share the leftover from the largest minimum down, and
    /// one with a priority takes everything but the gaps.
    @Test func spacersShareByTheirMinimumsAndPriorities() {
        #expect(_GridPlanner.spacerShares([1, 3], floors: [10, 70], priorities: [0, 0], leftover: 86, available: 176) == [16, 70])
        #expect(_GridPlanner.spacerShares([1, 3], floors: [10, 70], priorities: [0, 0], leftover: 72, available: 132) == [10, 70])
        #expect(_GridPlanner.spacerShares([1, 2], floors: [8, 8], priorities: [0, 0], leftover: 152, available: 182) == [76, 76])
        #expect(_GridPlanner.spacerShares([1, 2], floors: [8, 8], priorities: [1, 0], leftover: 122, available: 182) == [182, 8])
    }

    /// grid/flexible-rows: columns offered no width, and a row that stops growing.
    @Test func flexibleColumnsOfferedNoWidthAndCappedRows() {
        let fixed = runtime(Grid(horizontalSpacing: 2, verticalSpacing: 2) {
            GridRow { Color.red._probe("cell"); Color.orange }
            GridRow { Color.yellow; Color.green }
        }.fixedSize()._probe("grid"))
        #expect(fixed.probeFrames["grid"]?.size == CGSize(width: 22, height: 22))
        #expect(fixed.probeFrames["cell"]?.size == CGSize(width: 10, height: 10))
        let capped = runtime(Grid(horizontalSpacing: 2, verticalSpacing: 2) {
            GridRow { Color.red.frame(maxHeight: 15)._probe("capped") }
            GridRow { Color.orange._probe("free") }
        }.frame(width: 30, height: 60))
        #expect(capped.probeFrames["capped"]?.height == 15)
        #expect(capped.probeFrames["free"]?.height == 43)
    }

    /// layout/stack-flex-order and fixed-stack-cross-layouts: the stack rules found beside it.
    @Test func stacksServeTheNeediestEndlessChildFirstAndKeepTheirFirstCrossSize() {
        let order = runtime(VStack(spacing: 0) {
            Color.red._probe("a"); Color.blue.frame(minHeight: 28)._probe("b"); Color.green.frame(minHeight: 40)._probe("c")
        }.frame(width: 30, height: 90))
        #expect(order.probeFrames["a"]?.height == 22)
        #expect(order.probeFrames["b"]?.height == 28)
        #expect(order.probeFrames["c"]?.height == 40)
        let cross = runtime(HStack(spacing: 4) {
            Color.blue.frame(width: 10, height: 40)
            Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                GridRow { Color.red._probe("cell"); Color.orange }
                GridRow { Color.yellow; Color.green }
            }._probe("grid")
        }.fixedSize()._probe("row"))
        #expect(cross.probeFrames["row"]?.size == CGSize(width: 36, height: 40))
        #expect(cross.probeFrames["grid"]?.size == CGSize(width: 22, height: 40))
        #expect(cross.probeFrames["cell"]?.size == CGSize(width: 10, height: 19))
    }
}
#endif
