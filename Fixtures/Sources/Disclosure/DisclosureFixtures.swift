// DisclosureGroup fixtures: a collapsed group that expands in a step, an expanded group, a
// custom label, and nested groups.
import SwiftUI
import FixtureKit

@Observable
public final class DisclosureModel {
    public var expanded = false
    public init() {}
}

public enum DisclosureFixtures {
    public static let basic = Fixture(
        "disclosure/basic", size: CGSize(width: 320, height: 300),
        model: { DisclosureModel() },
        steps: [FixtureStep("expand") { $0.expanded = true }]
    ) { model in
        VStack(alignment: .leading, spacing: 12) {
            DisclosureGroup("Details", isExpanded: Binding(get: { model.expanded }, set: { model.expanded = $0 })) {
                Text("Inside").probe("inside")
                Toggle("Option", isOn: .constant(true)).probe("toggle")
            }
            .probe("group")
            DisclosureGroup(isExpanded: .constant(true)) {
                Text("Shown").probe("shownContent")
            } label: {
                Label("Network", image: "icon").probe("customLabel")
            }
            .probe("expanded")
            DisclosureGroup("Outer", isExpanded: .constant(true)) {
                DisclosureGroup("Inner", isExpanded: .constant(true)) {
                    Text("Nested").probe("nested")
                }
                .probe("inner")
            }
            .probe("outer")
        }
        .padding(20)
        .probe("stack")
    }

    /// An open group whose content hangs over its own bounds on every side, by a square on each
    /// corner, and one whose content is wider than the group.
    public static let clip = Fixture("disclosure/clip", size: CGSize(width: 240, height: 220)) {
        VStack(spacing: 30) {
            DisclosureGroup(isExpanded: .constant(true)) {
                Color.green.frame(width: 60, height: 40)
                    .overlay(alignment: .topLeading) { Color.red.frame(width: 20, height: 20).offset(x: -10, y: -10) }
                    .overlay(alignment: .topTrailing) { Color.blue.frame(width: 20, height: 20).offset(x: 10, y: -10) }
                    .overlay(alignment: .bottomLeading) { Color.blue.frame(width: 20, height: 20).offset(x: -10, y: 10) }
                    .overlay(alignment: .bottomTrailing) { Color.red.frame(width: 20, height: 20).offset(x: 10, y: 10) }
                    .probe("inside")
            } label: {
                Color.gray.frame(width: 40, height: 16)
            }
            .frame(width: 120)
            .probe("open")
            DisclosureGroup(isExpanded: .constant(true)) {
                Color.orange.frame(width: 160, height: 20).probe("wideInside")
            } label: {
                Color.gray.frame(width: 40, height: 16)
            }
            .frame(width: 100)
            .probe("wide")
        }
        .probe("stack")
    }

    public static let all: [Fixture] = [basic, clip]
}
