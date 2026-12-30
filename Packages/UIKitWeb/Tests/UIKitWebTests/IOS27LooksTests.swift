// iOS 27 looks the pixel tier cannot hold, since its threshold lets pale fills pass: the fills
// and strokes the moved fixtures emit, against the colours of their goldens.
import Testing
import UIKit
import UIKitFixtureKit
import UIKitFixtures
@testable import UIKitWebCore

@Suite @MainActor struct IOS27LooksTests {
    private struct Fill { let color: RGBA, bounds: CGRect }

    /// The solid fills `name` emits, after its first `steps` steps.
    private func fills(_ name: String, steps: Int = 0) throws -> [Fill] {
        let fixture = try #require(AllUIKitFixtures.all.first { $0.name == name })
        let runner = UIKitFixtureRunner(fixture, textEngine: try Goldens.textEngine(), assets: Goldens.assets)
        _ = runner.render(scale: 2)
        for step in 0..<steps { runner.apply(step: step); _ = runner.render(scale: 2) }
        return runner.render(scale: 2).commands.compactMap {
            switch $0 {
            case .fillPath(let path, let color, _): Fill(color: color, bounds: path.boundingRect)
            case .fillRRect(let rect, _, let color): Fill(color: color, bounds: rect)
            case .fillRect(let rect, let color): Fill(color: color, bounds: rect)
            default: nil
            }
        }
    }

    @Test func aCollectionListsGroundIsTheGroupedBackground() throws {
        let ground = RGBA(r: 242, g: 242, b: 247)
        #expect(UIColor.systemGroupedBackground.rgba(for: .light) == ground)
        #expect(try fills("uikit/collection/listheaders").contains { $0.color == ground && $0.bounds.width == 320 })
    }

    /// The card's content and its separator keep 20 from its edges.
    @Test func aCardsSeparatorIsTwentyIn() throws {
        let line = UIColor.separator.rgba(for: .light)
        let lines = try fills("uikit/collection/listheaders").filter { $0.color == line }
        #expect(!lines.isEmpty && lines.allSatisfy { $0.bounds.minX == 36 && $0.bounds.width == 248 }, "\(lines)")
    }

    @Test(arguments: [("uikit/table/pinned", CGFloat(28)), ("uikit/collection/plainlist", 44.5)])
    func aPinnedHeaderEndsInAHairline(name: String, height: CGFloat) throws {
        let line = UIColor.separator.rgba(for: .light)
        let hairline = try fills(name, steps: 1).filter { $0.color == line && $0.bounds.height == 0.5 }
        #expect(hairline.map(\.bounds) == [CGRect(x: 0, y: height - 0.5, width: 320, height: 0.5)])
    }

    /// Pushed half out, the header has faded by half and the strip has not moved.
    @Test func aPushedHeaderLeavesItsStrip() throws {
        let line = UIColor.separator.rgba(for: .light)
        #expect(try fills("uikit/table/pinned", steps: 2).contains { $0.color == line && $0.bounds == CGRect(x: 0, y: 27.5, width: 320, height: 0.5) })
        #expect(PinnedHeaderStrip.contentAlpha(height: 28, push: 14) == 0.5)
        #expect(PinnedHeaderStrip.contentAlpha(height: 28, push: 40) == 0)
        #expect(PinnedHeaderStrip.contentAlpha(height: 28, push: 0) == 1)
    }

    @Test func theChosenDaySitsOnTheLabelColour() throws {
        #expect(try fills("uikit/datepicker/inline").contains { $0.color == UIColor.label.rgba(for: .light) && $0.bounds.width == $0.bounds.height && $0.bounds.width > 30 })
    }

    /// 185 over white, 32 over black; the selected tab's lens takes 32 down to 9.
    @Test func darkGlass() throws {
        func over(_ ground: Double, _ color: RGBA) -> Double { (color.red * color.alpha + ground / 255 * (1 - color.alpha)) * 255 }
        #expect(abs(over(255, GlassPainter.darkTint) - 185) < 1)
        #expect(abs(over(0, GlassPainter.darkTint) - 32) < 1)
        let lens = try #require(try fills("uikit/dark/tabs").first { $0.bounds.size == CGSize(width: 94, height: 54) })
        #expect(abs(over(32, lens.color) - 9) < 1.5)
    }

    @Test func aMinimalSearchFieldHasItsCapsule() throws {
        let capsules = try fills("uikit/dark/search").filter { $0.color == GlassPainter.darkTint && $0.bounds.minX == 8 && $0.bounds.height == 44 }
        #expect(capsules.count == 3, "\(capsules)")
    }

    /// 172 over the bar's 10, at the top and bottom of both bars.
    @Test func aDarkSearchBarsHairlinesAreBright() throws {
        let lines = try fills("uikit/dark/search").filter { $0.bounds.height == 0.5 && $0.bounds.width == 320 }
        #expect(lines.count == 4 && lines.allSatisfy { abs($0.color.alpha * 245 + 10 - 172) < 1 }, "\(lines)")
    }

    /// The title and the message share a leading edge; the buttons are one grey, the cancel
    /// action's too, and the fields share one pill.
    @Test func alertsAreGreyGlass() throws {
        let grey = AlertCardView.controlFill(for: .light)
        #expect(try fills("uikit/alert/basic", steps: 1).filter { $0.color == grey }.map(\.bounds) == [CGRect(x: 16, y: 265.5, width: 140, height: 48), CGRect(x: 164, y: 265.5, width: 140, height: 48)])
        #expect(try fills("uikit/alert/textfields", steps: 1).contains { $0.color == grey && $0.bounds == CGRect(x: 15, y: 135, width: 290, height: 96) })
        let alert = UIAlertController(title: "Title", message: nil, preferredStyle: .alert)
        let ok = UIAlertAction(title: "OK", style: .default)
        alert.addAction(ok)
        alert.preferredAction = ok
        alert.view.bounds.size = alert.cardSize(width: 320)
        alert.view.layoutIfNeeded()
        #expect(alert.view.bounds.height == 130)
        #expect(alert.view.subviews.compactMap { $0 as? AlertActionButton }.map(\.isPreferred) == [true])
    }

    @Test func theDarkDimIsDeeper() throws {
        #expect(try fills("uikit/dark/alert", steps: 1).contains { $0.color == RGBA(red: 0, green: 0, blue: 0, alpha: 0.48) && $0.bounds.width == 320 })
        #expect(try fills("uikit/alert/basic", steps: 1).contains { $0.color == RGBA(red: 0, green: 0, blue: 0, alpha: 0.2) && $0.bounds.width == 320 })
    }

    /// A disabled switch fades as one picture: its knob stays opaque inside the group.
    @Test func aDisabledSwitchFadesWhole() throws {
        let knobs = try fills("uikit/dark/basiccontrols").filter { $0.color == .white && $0.bounds.height < 28 && $0.bounds.height > 20 }
        #expect(knobs.count == 3, "\(knobs.map(\.bounds))")
    }
}
