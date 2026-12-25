// Decision 0028: the goldens move to macOS 27.0.1 and iOS 27.2 family by family. Each golden's
// meta.json says which OS it came from; FixtureKit's generated `GoldenBaselines.previous` lists
// the fixtures still on the previous baseline, which FixtureRunner runs against that baseline's
// metrics. This checks the generated list against what the goldens on disk say
// (`scripts/golden-baselines.py --write` after recapturing a family).
#if !os(WASI)
import Testing
import SwiftUI
import SwiftUIWebCore
import FixtureKit
import SwiftUIWebFixtures
import Foundation

@Suite struct GoldenBaselineTests {
    private struct Meta: Decodable {
        let os: String?
        let macOS: String?
    }

    /// The OS's major version a golden's meta.json records ("os": "iOS 27.2" since the decision,
    /// the bare "macOS": "26.2.0" before it).
    private static func major(of meta: Meta) -> Int? {
        if let os = meta.os, let version = os.split(separator: " ").last { return version.split(separator: ".").first.flatMap { Int($0) } }
        return meta.macOS?.split(separator: ".").first.flatMap { Int($0) }
    }

    private static func previousOnDisk() throws -> Set<String> {
        let root = Goldens.root
        var previous: Set<String> = []
        let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        while let url = enumerator?.nextObject() as? URL {
            guard url.lastPathComponent == "meta.json" else { continue }
            let name = url.deletingLastPathComponent().path.dropFirst(root.path.count).drop { $0 == "/" }
            guard !name.hasPrefix("uikit/") else { continue }
            let meta = try JSONDecoder().decode(Meta.self, from: Data(contentsOf: url))
            let major = try #require(Self.major(of: meta), "\(name): meta.json names no OS")
            if major < 27 { previous.insert(String(name)) }
        }
        return previous
    }

    /// The iOS goldens still captured as 16-bit Display P3 on the iOS 27.0 and 27.2 simulators,
    /// before the harness asked for the standard range (#1215): their recapture belongs to the
    /// PR that next recaptures their family. The list only shrinks; delete it with its last entry.
    static let sixteenBitGoldens: Set<String> = [
        "ios/alert/basic", "ios/alert/stacked",
        "ios/button/basic", "ios/button/looks",
        "ios/color/system",
        "ios/datepicker/compact", "ios/datepicker/wheel",
        "ios/dialog/basic", "ios/dialog/bottom-leading", "ios/dialog/source", "ios/dialog/top-trailing",
        "ios/form/basic",
        "ios/label/basic", "ios/label/list",
        "ios/layout/basics",
        "ios/list/basic", "ios/list/compact", "ios/list/editing", "ios/list/footer", "ios/list/footer-header", "ios/list/multiselect", "ios/list/plain", "ios/list/sectionspacing", "ios/list/selection", "ios/list/spacing",
        "ios/nav/subtitle", "ios/nav/subtitle-inline", "ios/nav/subtitle-scroll",
        "ios/progress/basic",
        "ios/scroll/geometry", "ios/scroll/position",
        "ios/sheet/basic", "ios/sheet/fullscreen", "ios/sheet/medium", "ios/sheet/nav", "ios/sheet/nav-titled",
        "ios/text/bold-trait", "ios/text/dynamic-ax4", "ios/text/dynamic-clamped", "ios/text/dynamic-xsmall", "ios/text/dynamic-xxxlarge", "ios/text/styles",
        "ios/unavailable/basic", "ios/unavailable/sizes",
    ]

    /// Every golden image is an 8-bit PNG tagged sRGB with no embedded profile. On the Xcode 27
    /// simulators `UIGraphicsImageRenderer` defaults to 16-bit Display P3 and `pngData()` then
    /// writes premultiplied values as straight alpha, darkening every translucent pixel; the
    /// harnesses ask for the standard range (decision 0028, addendum), and this fails on a
    /// capture that did not. A listed golden that has since been recaptured is not a failure:
    /// the PR that recaptures it can merge beside this list.
    @Test func everyGoldenImageIs8BitSRGB() throws {
        var wrong: [String] = []
        let root = Goldens.root
        let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)
        while let url = enumerator?.nextObject() as? URL {
            guard url.pathExtension == "png" else { continue }
            let file = String(url.path.dropFirst(root.path.count + 1))
            let fixture = String(url.deletingLastPathComponent().path.dropFirst(root.path.count + 1))
            let bytes = [UInt8](try Data(contentsOf: url))
            guard bytes.count > 33 else { wrong.append(file); continue }
            // IHDR's bit depth is the 25th byte; the chunks before the first IDAT say how the
            // colours are tagged.
            var chunks: Set<String> = []
            var index = 8
            while index + 8 <= bytes.count {
                let length = bytes[index..<index + 4].reduce(0) { $0 << 8 | Int($1) }
                let type = String(decoding: bytes[index + 4..<index + 8], as: UTF8.self)
                if type == "IDAT" { break }
                chunks.insert(type)
                index += 12 + length
            }
            if bytes[24] != 8 || chunks.contains("iCCP") || !chunks.contains("sRGB") {
                if !Self.sixteenBitGoldens.contains(fixture) { wrong.append(file) }
            }
        }
        #expect(wrong.isEmpty, "not 8-bit sRGB (recapture with the current harness): \(wrong.sorted().prefix(20))")
    }

    /// Every golden from the previous baseline is listed. A listed fixture whose golden has since
    /// been recaptured is not a failure here: a PR that recaptures goldens can merge beside one
    /// that regenerated the list, and that fixture's own frames and pixels fail if the two
    /// baselines differ for it. `scripts/golden-baselines.py --check` is the strict form.
    @Test func everyGoldenOnThePreviousBaselineIsListed() throws {
        let onDisk = try Self.previousOnDisk()
        let missing = onDisk.subtracting(GoldenBaselines.previous).sorted()
        #expect(missing.isEmpty, "on the previous baseline but not listed (run scripts/golden-baselines.py --write): \(missing)")
    }

    /// A fixture on the previous baseline runs with that baseline's profile, a moved one with
    /// the profile the runtime ships.
    @Test @MainActor func runnersTakeTheBaselineTheirGoldenCameFrom() throws {
        let fixtures = AllFixtures.all
        if let old = fixtures.first(where: { GoldenBaselines.previous.contains($0.name) }) {
            #expect(FixtureRunner(old).runtime.rootEnvironment.platformProfile.isPreviousBaseline)
        }
        if let moved = fixtures.first(where: { !GoldenBaselines.previous.contains($0.name) }) {
            #expect(!FixtureRunner(moved).runtime.rootEnvironment.platformProfile.isPreviousBaseline)
        }
    }

    /// Until a family moves a metric, the previous tables hold the same values as the shipped ones.
    @Test func thePreviousProfilesKeepTheirPlatform() {
        #expect(PlatformProfile.iOS26.isIOS && !PlatformProfile.macOS26.isIOS)
        #expect(PlatformProfile.iOS26.isPreviousBaseline && PlatformProfile.macOS26.isPreviousBaseline)
        #expect(!PlatformProfile.iOS.isPreviousBaseline && !PlatformProfile.macOS.isPreviousBaseline)
    }
}
#endif
