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

    public static let indeterminate = Fixture("progress/indeterminate", size: CGSize(width: 240, height: 220)) {
        VStack(spacing: 20) {
            ProgressView().probe("spinner")
            ProgressView("Working").probe("spinnerLabelled")
            ProgressView().progressViewStyle(.linear).probe("bar")
            ProgressView().controlSize(.small).probe("small")
        }
        .probe("stack")
    }

    public static let all: [Fixture] = [basic, indeterminate, sizes]
}
