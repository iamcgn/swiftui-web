// Vertical (growing) text fields and formatted values (Docs/elements/TextField.md, "Forms"). The
// plain style keeps these goldens free of the rounded bezel, whose metrics moved on macOS 26.6
// (21 pt tall, narrower insets) while the older text field goldens stay at 26.2.
import SwiftUI
import FixtureKit

/// The note the vertical fields wrap.
public let fixtureFieldNote = "A long note that wraps onto several lines in a narrow field"

/// Longer than the fields that show it.
public let fixtureLongFieldText = "Check the spelling or try a new search."

/// Fields narrower than their text or their prompt.
struct LongFields: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Notes", text: .constant(fixtureLongFieldText)).textFieldStyle(.plain).probe("plain")
            TextField("Notes", text: .constant(fixtureLongFieldText)).textFieldStyle(.roundedBorder).probe("rounded")
            TextField(fixtureLongFieldText, text: .constant("")).textFieldStyle(.roundedBorder).probe("prompt")
            TextField("Notes", text: .constant(fixtureLongFieldText)).textFieldStyle(.roundedBorder).disabled(true).probe("disabled")
            TextField("Notes", text: .constant(fixtureLongFieldText)).textFieldStyle(.plain).multilineTextAlignment(.trailing).probe("trailing")
        }
        .frame(width: 150)
    }
}

/// Short text aligned inside wider fields.
struct AlignedFields: View {
    /// iOS leaves a password's bullets out of captures.
    var password = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Name", text: .constant("Hello")).textFieldStyle(.plain).multilineTextAlignment(.trailing).probe("trailing")
            TextField("Name", text: .constant("Hello")).textFieldStyle(.plain).multilineTextAlignment(.center).probe("center")
            TextField("Name", text: .constant("Hello")).textFieldStyle(.roundedBorder).multilineTextAlignment(.trailing).probe("roundedTrailing")
            TextField("Name", text: .constant("Hello")).textFieldStyle(.roundedBorder).multilineTextAlignment(.center).probe("roundedCenter")
            TextField("Name", text: .constant("")).textFieldStyle(.roundedBorder).multilineTextAlignment(.trailing).probe("prompt")
            if password {
                SecureField("Password", text: .constant("Banana")).textFieldStyle(.roundedBorder).multilineTextAlignment(.trailing).probe("secure")
            }
        }
        .frame(width: 150)
    }
}

public enum TextFieldFormsFixtures {
    /// Text and a prompt too long for their fields, none of them focused.
    public static let long = Fixture("textfield/long", size: CGSize(width: 300, height: 240)) {
        LongFields().probe("stack")
    }

    /// The same on iPhone.
    public static let iosLong = Fixture("ios/textfield/long", size: CGSize(width: 320, height: 300)) {
        LongFields().probe("stack")
    }.platform(.iOS)

    /// `multilineTextAlignment` on fields: short text, a prompt, a password, both bezels.
    public static let aligned = Fixture("textfield/aligned", size: CGSize(width: 300, height: 320)) {
        AlignedFields().probe("stack")
    }

    public static let iosAligned = Fixture("ios/textfield/aligned", size: CGSize(width: 320, height: 420)) {
        AlignedFields(password: false).probe("stack")
    }.platform(.iOS)

    /// `axis: .vertical`: a wrapped note, a short one, reserved lines, a line limit and a range.
    public static let vertical = Fixture("textfield/vertical", size: CGSize(width: 300, height: 300)) {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Notes", text: .constant(fixtureFieldNote), axis: .vertical).frame(width: 200).probe("wrapped")
            TextField("Notes", text: .constant("Short"), axis: .vertical).frame(width: 200).probe("short")
            TextField("Notes", text: .constant(""), axis: .vertical).lineLimit(3, reservesSpace: true).frame(width: 200).probe("reserved")
            TextField("Notes", text: .constant(fixtureFieldNote), axis: .vertical).lineLimit(2).frame(width: 200).probe("capped")
            TextField("Notes", text: .constant(fixtureFieldNote), axis: .vertical).lineLimit(2...4).frame(width: 200).probe("ranged")
            TextField("Notes", text: .constant("Short")).frame(width: 200).probe("single")
        }
        .textFieldStyle(.plain)
        .probe("stack")
    }

    /// Values through format styles and a formatter; `fixedSize` so the frames carry the text.
    public static let formatted = Fixture("textfield/formatted", size: CGSize(width: 300, height: 240)) {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Age", value: .constant(1234), format: .number.locale(Locale(identifier: "en_US"))).fixedSize().probe("int")
            TextField("Price", value: .constant(3.14159), format: .number.locale(Locale(identifier: "en_US"))).fixedSize().probe("double")
            TextField("Share", value: .constant(0.25), format: .percent.locale(Locale(identifier: "en_US"))).fixedSize().probe("percent")
            TextField("Amount", value: .constant(12.5), format: .currency(code: "USD").locale(Locale(identifier: "en_US"))).fixedSize().probe("currency")
            TextField("Count", value: .constant(42), formatter: NumberFormatter()).fixedSize().probe("formatter")
            TextField("Placeholder", text: .constant("Hello")).fixedSize().probe("fixedText")
            TextField("Placeholder", text: .constant("")).fixedSize().probe("fixedEmpty")
        }
        .textFieldStyle(.plain)
        .probe("stack")
    }

    /// The vertical field on iPhone: plain (the default) and rounded, wrapped and short.
    public static let iosVertical = Fixture("ios/textfield/vertical", size: CGSize(width: 375, height: 667)) {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Notes", text: .constant(fixtureFieldNote), axis: .vertical).frame(width: 300).probe("plain")
            TextField("Notes", text: .constant(fixtureFieldNote), axis: .vertical).textFieldStyle(.roundedBorder).frame(width: 300).probe("rounded")
            TextField("Notes", text: .constant("Short"), axis: .vertical).textFieldStyle(.roundedBorder).frame(width: 300).probe("short")
            TextField("Notes", text: .constant(""), axis: .vertical).lineLimit(3, reservesSpace: true).textFieldStyle(.roundedBorder).frame(width: 300).probe("reserved")
        }
        .frame(maxHeight: .infinity, alignment: .top)   // the reserved field's height is approximate: nothing sits below it
        .probe("stack")
    }.platform(.iOS)

    public static let all: [Fixture] = [vertical, formatted, long, aligned, iosVertical, iosLong, iosAligned]
}
