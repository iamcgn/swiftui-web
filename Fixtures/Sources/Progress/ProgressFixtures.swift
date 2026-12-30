// ProgressView fixtures: determinate linear bars (bare, labelled, with value labels, tinted,
// sized), determinate circular rings, and the indeterminate spinner and bar (animated: their
// pixels are approximate, their frames exact).
import SwiftUI
import FixtureKit

public enum ProgressFixtures {
    public static let basic = Fixture("progress/basic", size: CGSize(width: 320, height: 400)) {
        VStack(spacing: 14) {
            ProgressView(value: 0.4).probe("bare")
            ProgressView("Loading", value: 0.6).probe("labelled")
            ProgressView(value: 0.3) { Text("Copying") } currentValueLabel: { Text("30%") }.probe("valueLabel")
            ProgressView(value: 0.7).tint(.red).probe("tinted")
            ProgressView(value: 0.5).frame(width: 120).probe("narrow")
            HStack(spacing: 20) {
                ProgressView(value: 0.4).progressViewStyle(.circular).probe("ring")
                ProgressView("Ring", value: 0.75).progressViewStyle(.circular).probe("ringLabelled")
                ProgressView(value: 1).progressViewStyle(.circular).probe("ringFull")
            }
            .probe("rings")
            ProgressView(value: 25, total: 50).progressViewStyle(.linear).probe("total")
        }
        .padding(20)
        .probe("stack")
    }

    /// Control sizes (macOS 27): the ring, the spinner and the bar at each size, with a label.
    public static let sizes = Fixture("progress/sizes", size: CGSize(width: 360, height: 400)) {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                ProgressView(value: 0.4).progressViewStyle(.circular).controlSize(.mini).probe("ringMini")
                ProgressView(value: 0.4).progressViewStyle(.circular).controlSize(.small).probe("ringSmall")
                ProgressView(value: 0.4).progressViewStyle(.circular).probe("ringRegular")
                ProgressView(value: 0.4).progressViewStyle(.circular).controlSize(.large).probe("ringLarge")
                ProgressView(value: 0.4).progressViewStyle(.circular).controlSize(.extraLarge).probe("ringExtraLarge")
            }
            .probe("rings")
            HStack(spacing: 16) {
                ProgressView().controlSize(.mini).probe("spinnerMini")
                ProgressView().controlSize(.small).probe("spinnerSmall")
                ProgressView().probe("spinnerRegular")
                ProgressView().controlSize(.large).probe("spinnerLarge")
                ProgressView().controlSize(.extraLarge).probe("spinnerExtraLarge")
            }
            .probe("spinners")
            ProgressView(value: 0.4).controlSize(.mini).probe("barMini")
            ProgressView(value: 0.4).controlSize(.small).probe("barSmall")
            ProgressView(value: 0.4).controlSize(.large).probe("barLarge")
            ProgressView(value: 0.4).controlSize(.extraLarge).probe("barExtraLarge")
            ProgressView("Loading", value: 0.4).controlSize(.small).probe("labelledSmall")
            ProgressView("Loading", value: 0.4).controlSize(.large).probe("labelledLarge")
            ProgressView("Ring", value: 0.4).progressViewStyle(.circular).controlSize(.small).probe("ringLabelledSmall")
        }
        .padding(20)
        .probe("stack")
    }

    /// Labels at the other control sizes (macOS 27): mini over a bar and under a ring, large under a ring.
    public static let sizeLabels = Fixture("progress/size-labels", size: CGSize(width: 300, height: 260)) {
        VStack(alignment: .leading, spacing: 14) {
            ProgressView("Loading", value: 0.4).controlSize(.mini).probe("miniBar")
            ProgressView("Ring", value: 0.4).progressViewStyle(.circular).controlSize(.mini).probe("miniRing")
            ProgressView("Ring").controlSize(.mini).probe("miniSpinner")
            ProgressView("Ring", value: 0.4).progressViewStyle(.circular).controlSize(.large).probe("largeRing")
            ProgressView(value: 0.4) { Text("Loading") } currentValueLabel: { Text("Ring") }.controlSize(.small).probe("smallValue")
        }
        .padding(20)
        .probe("stack")
    }

    /// The ideal sizes of controls offered nothing (macOS 27): what `fixedSize()` makes of them.
    public static let idealSizes = Fixture("progress/ideal-sizes", size: CGSize(width: 360, height: 420)) {
        VStack(alignment: .leading, spacing: 10) {
            ProgressView(value: 0.4).fixedSize().probe("bar")
            ProgressView().progressViewStyle(.linear).fixedSize().probe("indeterminate")
            ProgressView("Loading", value: 0.4).fixedSize().probe("labelledBar")
            List { Text("Hello") }.fixedSize().probe("list")
        }
        .padding(20)
        .probe("stack")
    }

    /// The ring, the spinner and the bar in the dark appearance (macOS 27).
    public static let dark = Fixture("dark/progress", size: CGSize(width: 300, height: 200)) {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 16) {
                ProgressView(value: 0.4).progressViewStyle(.circular).probe("ring")
                ProgressView(value: 0.4).progressViewStyle(.circular).controlSize(.small).probe("ringSmall")
                ProgressView(value: 1).progressViewStyle(.circular).probe("ringFull")
                ProgressView().probe("spinner")
                ProgressView().controlSize(.small).probe("spinnerSmall")
            }
            .probe("row")
            ProgressView(value: 0.4).probe("bar")
            ProgressView(value: 0.4).controlSize(.small).probe("barSmall")
            ProgressView("Loading", value: 0.4).controlSize(.small).probe("labelledSmall")
        }
        .padding(20)
        .probe("stack")
    }.colorScheme(.dark)

    public static let indeterminate = Fixture("progress/indeterminate", size: CGSize(width: 240, height: 220)) {
        VStack(spacing: 20) {
            ProgressView().probe("spinner")
            ProgressView("Working").probe("spinnerLabelled")
            ProgressView().progressViewStyle(.linear).probe("bar")
            ProgressView().controlSize(.small).probe("small")
        }
        .probe("stack")
    }

    public static let all: [Fixture] = [basic, indeterminate, sizes, sizeLabels, idealSizes, dark]
}
