// SF Symbols and labels in the iOS profile: symbol sizes at the iOS text styles and the
// icon/title layout of a `Label`, alone and as list rows.
import SwiftUI
import FixtureKit

public enum IOSSymbolFixtures {
    public static let symbols = Fixture("ios/symbol/basic", size: CGSize(width: 320, height: 300)) {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "star").probe("star")
                Image(systemName: "gear").probe("gear")
                Image(systemName: "wifi").probe("wifi")
                Image(systemName: "chevron.right").probe("chevron")
                Text("Hello").probe("text")
            }
            .probe("row")
            HStack(spacing: 12) {
                Image(systemName: "star").font(.title).probe("starTitle")
                Image(systemName: "star").font(.largeTitle).probe("starLarge")
                Image(systemName: "star").font(.footnote).probe("starFootnote")
                Image(systemName: "star").imageScale(.large).probe("starLargeScale")
                Image(systemName: "star").font(.body.weight(.bold)).probe("starBold")
            }
            .probe("sizes")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "star").probe("baselineStar")
                Text("Hello").probe("baselineText")
            }
            .probe("baseline")
        }
        .probe("stack")
    }.platform(.iOS)

    public static let labels = Fixture("ios/label/basic", size: CGSize(width: 320, height: 300)) {
        VStack(alignment: .leading, spacing: 12) {
            Label { Text("Wi-Fi").probe("title") } icon: { Image(systemName: "wifi").probe("icon") }.probe("label")
            Label { Text("Bluetooth").probe("titleT") } icon: { Image(systemName: "gear").probe("iconT") }.font(.title).probe("labelTitle")
            Label("Wi-Fi", systemImage: "wifi").labelStyle(.iconOnly).probe("iconOnly")
            Label("Wi-Fi", systemImage: "wifi").labelStyle(.titleOnly).probe("titleOnly")
        }
        .probe("stack")
    }.platform(.iOS)

    public static let labelRows = Fixture("ios/label/list", size: CGSize(width: 320, height: 300)) {
        List {
            Label { Text("Wi-Fi").probe("title1") } icon: { Image(systemName: "wifi").probe("icon1") }.probe("row1")
            Label { Text("Bluetooth").probe("title2") } icon: { Image(systemName: "gear").probe("icon2") }.probe("row2")
            NavigationLink(destination: Text("Pushed")) {
                Label { Text("Settings").probe("title3") } icon: { Image(systemName: "star").probe("icon3") }
            }
            .probe("row3")
        }
        .probe("list")
    }.platform(.iOS)

    /// Twelve symbols of different shapes (square, wide, tall, flat) at the nine iOS text
    /// styles (`ios/symbol/classes`): what the symbol size table has to give on iOS.
    public static let classes = Fixture("ios/symbol/classes", size: CGSize(width: 320, height: 640)) {
        VStack(alignment: .leading, spacing: 0) {
            IOSSymbolRows(tag: "caption2", cell: 23, font: .caption2)
            IOSSymbolRows(tag: "caption", cell: 24, font: .caption)
            IOSSymbolRows(tag: "footnote", cell: 25, font: .footnote)
            IOSSymbolRows(tag: "subheadline", cell: 27, font: .subheadline)
            IOSSymbolRows(tag: "body", cell: 29, font: .body)
            IOSSymbolRows(tag: "title3", cell: 32, font: .title3)
            IOSSymbolRows(tag: "title2", cell: 34, font: .title2)
            IOSSymbolRows(tag: "title", cell: 40, font: .title)
            IOSSymbolRows(tag: "largeTitle", cell: 46, font: .largeTitle)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(8)
    }.platform(.iOS)

    /// The same symbols at the body size in five weights and the small and large image
    /// scales, and at the footnote size in semibold (`ios/symbol/weights`).
    public static let weights = Fixture("ios/symbol/weights", size: CGSize(width: 320, height: 560)) {
        VStack(alignment: .leading, spacing: 0) {
            IOSSymbolRows(tag: "light", cell: 29, font: .body.weight(.light))
            IOSSymbolRows(tag: "medium", cell: 29, font: .body.weight(.medium))
            IOSSymbolRows(tag: "semibold", cell: 29, font: .body.weight(.semibold))
            IOSSymbolRows(tag: "bold", cell: 29, font: .body.weight(.bold))
            IOSSymbolRows(tag: "heavy", cell: 29, font: .body.weight(.heavy))
            IOSSymbolRows(tag: "small", cell: 29, font: .body, scale: .small)
            IOSSymbolRows(tag: "large", cell: 29, font: .body, scale: .large)
            IOSSymbolRows(tag: "footnoteSemibold", cell: 25, font: .footnote.weight(.semibold))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(8)
    }.platform(.iOS)

    public static let all: [Fixture] = [symbols, labels, labelRows, classes, weights]
}

/// Two rows of six symbols in one font and image scale, each centred in a cell of a fixed
/// size (so one symbol's size does not move the next) and probed as "<tag>-<symbol>".
struct IOSSymbolRows: View {
    var tag: String
    var cell: CGFloat
    var font: Font
    var scale: Image.Scale = .medium
    static let first = ["star", "heart.fill", "chevron.right", "chevron.down", "circle", "plus.circle.fill"]
    static let second = ["arrow.up.arrow.down", "line.3.horizontal", "iphone", "mic", "trash", "ellipsis"]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            row(Self.first)
            row(Self.second)
        }
        .font(font)
        .imageScale(scale)
    }

    func row(_ names: [String]) -> some View {
        HStack(spacing: 0) {
            ForEach(names, id: \.self) { name in
                Image(systemName: name).probe("\(tag)-\(name)")
                    .frame(width: 50, height: cell)
            }
        }
    }
}
