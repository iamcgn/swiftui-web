// symbolEffect at rest: inactive and untriggered effects leave the symbol as it is.
import SwiftUI
import FixtureKit

public enum SymbolEffectFixtures {
    public static let basic = Fixture("symboleffect/basic", size: CGSize(width: 240, height: 80), content: {
        HStack(spacing: 24) {
            Image(systemName: "star").symbolEffect(.pulse, isActive: false).probe("pulse")
            Image(systemName: "star").symbolEffect(.bounce, value: 0).probe("bounce")
            Image(systemName: "star").font(.title).symbolEffect(.scale, isActive: false).probe("scale")
            Image(systemName: "star").symbolEffect(.variableColor.iterative, options: .repeating, isActive: false).probe("variable")
        }
        .probe("row")
    })

    /// `Image(systemName:variableValue:)` (sw-symbol-variable): four symbols with variable layers
    /// at five values each, then symbols without such layers, which draw whole at any value.
    /// Fixed cells, so the layout does not depend on the symbols' sizes. Named under `symbol/`:
    /// like the other symbol fixtures its pixels are not compared (the stand-ins are other
    /// drawings: 15 % differ); the golden image records what SwiftUI lights.
    public static let variableValue = Fixture("symbol/variable-value", size: CGSize(width: 260, height: 240), content: {
        VStack(spacing: 0) {
            ForEach(["wifi", "speaker.wave.3", "cellularbars", "chart.bar.fill"], id: \.self) { name in
                HStack(spacing: 0) {
                    ForEach([0, 0.2, 0.5, 0.8, 1], id: \.self) { value in
                        Image(systemName: name, variableValue: value).frame(width: 50, height: 44)
                    }
                }
                .probe(name)
            }
            HStack(spacing: 0) {
                Image(systemName: "star", variableValue: 0).frame(width: 50, height: 44)
                Image(systemName: "heart.fill", variableValue: 0.3).frame(width: 50, height: 44)
                Image(systemName: "gearshape", variableValue: 0.5).frame(width: 50, height: 44)
                Image(systemName: "speaker.wave.3", variableValue: 0.5).foregroundStyle(.red).frame(width: 50, height: 44)
                Image(systemName: "wifi", variableValue: nil).frame(width: 50, height: 44)
            }
            .probe("plain")
        }
        .font(.system(size: 26))
        .frame(width: 260, height: 240)
    })

    public static let all: [Fixture] = [basic, variableValue]
}
