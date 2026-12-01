// Reserved regions (iOS 27.1): a page has nothing over it and no fold, so a geometry proxy lists
// no region of either kind, whatever the options, and an app's side insets from them are zero.
import Testing
import SwiftUI
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct ReservedRegionTests {
    @Test func aPageHasNoReservedRegions() {
        final class Box { var occlusions: [ReservedRegion]?; var divisions: [ReservedRegion]? }
        let box = Box()
        let runtime = Runtime()
        runtime.mount(GeometryReader { proxy in
            let _ = {
                box.occlusions = proxy.reservedRegions(kind: .occlusion)
                box.divisions = proxy.reservedRegions(kind: .division, options: .includeInactive, layoutDirectionBehavior: .fixed)
            }()
            Color.red
        })
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(box.occlusions == [])
        #expect(box.divisions == [])
    }

    @Test func kindsAndOptionsAreValues() {
        #expect(ReservedRegion.Kind.occlusion == .occlusion)
        #expect(ReservedRegion.Kind.occlusion != .division)
        let options: ReservedRegion.QueryOptions = [.includeInactive]
        #expect(options.contains(.includeInactive))
        #expect(!ReservedRegion.QueryOptions().contains(.includeInactive))
    }
}
#endif
