// TextEditor fixtures: the macOS multi-line editor (geometry in frames, wrapping, an empty one),
// sizing in stacks, font and colour modifiers, disabled, and a behaviour fixture whose text
// follows the model.
import SwiftUI
import FixtureKit

/// Drives `texteditor/steps`.
@Observable
public final class TextEditorModel {
    public var text = "Hello"
    public init() {}
}

public enum TextEditorFixtures {
    public static let basic = Fixture("texteditor/basic", size: CGSize(width: 320, height: 320)) {
        VStack(spacing: 12) {
            TextEditor(text: .constant("Hello\nWorld")).frame(height: 60).probe("lines")
            TextEditor(text: .constant(TextMetricsRequests.paragraph)).frame(height: 80).probe("wrapping")
            TextEditor(text: .constant("")).frame(height: 40).probe("empty")
            TextEditor(text: .constant("Hello")).frame(width: 160, height: 40).probe("narrow")
        }
        .padding(20)
        .probe("stack")
    }

    public static let sizing = Fixture("texteditor/sizing", size: CGSize(width: 320, height: 240)) {
        VStack(spacing: 8) {
            Text("Above").probe("above")
            TextEditor(text: .constant("Hello")).probe("fill")
            HStack(spacing: 8) {
                TextEditor(text: .constant("Left")).probe("left")
                Text("Right").probe("right")
            }
            .frame(height: 60)
            .probe("row")
        }
        .probe("stack")
    }

    public static let styles = Fixture("texteditor/styles", size: CGSize(width: 320, height: 320)) {
        VStack(spacing: 12) {
            TextEditor(text: .constant("Hello")).font(.title).frame(height: 60).probe("title")
            TextEditor(text: .constant("Hello")).foregroundColor(.red).frame(height: 40).probe("red")
            TextEditor(text: .constant("Hello")).disabled(true).frame(height: 40).probe("disabled")
            TextEditor(text: .constant("Hello\nWorld")).lineSpacing(10).frame(height: 60).probe("spaced")
            TextEditor(text: .constant("Hello")).scrollContentBackground(.hidden).frame(height: 40).probe("noBackground")
        }
        .padding(20)
        .probe("stack")
    }

    public static let steps = Fixture(
        "texteditor/steps", size: CGSize(width: 320, height: 160),
        model: { TextEditorModel() },
        steps: [
            FixtureStep("append") { $0.text = "Hello\nWorld" },
            FixtureStep("clear") { $0.text = "" },
        ]
    ) { model in
        VStack(spacing: 12) {
            TextEditor(text: Binding(get: { model.text }, set: { model.text = $0 })).frame(height: 60).probe("editor")
            Text(model.text.isEmpty ? "Empty" : "Filled").probe("echo")
        }
        .padding(20)
        .probe("stack")
    }

    /// Corners (sw-texteditor): a presented find navigator, `lineLimit` on an editor, long
    /// content (twenty lines in a 60 pt frame: the editor scrolls, the first lines show), and a
    /// selection binding (its layout is the plain editor's).
    public static let corners = Fixture("texteditor/corners", size: CGSize(width: 360, height: 300)) {
        VStack(spacing: 12) {
            FindableEditor().frame(width: 300, height: 100).probe("find")
            TextEditor(text: .constant("One\nTwo\nThree\nFour")).lineLimit(2).frame(width: 300, height: 60).probe("limited")
            TextEditor(text: .constant((1...20).map { "Line \($0)" }.joined(separator: "\n"))).frame(width: 300, height: 60).probe("long")
            Text("Below").probe("below")
        }
    }

    /// The text view's faces: with no font the editor draws AppKit's Helvetica 12, which the
    /// environment's traits turn into other faces; a font of the environment takes them as text does.
    public static let faces = Fixture("texteditor/faces", size: CGSize(width: 360, height: 400)) {
        let text = "Hello 123\nWorld"
        return HStack(alignment: .top, spacing: 8) {
            VStack(spacing: 8) {
                TextEditor(text: .constant(text)).bold().probe("bold")
                TextEditor(text: .constant(text)).fontWeight(.medium).probe("medium")
                TextEditor(text: .constant(text)).fontWeight(.light).probe("light")
                TextEditor(text: .constant(text)).italic().probe("italic")
                TextEditor(text: .constant(text)).monospaced().probe("monospaced")
                TextEditor(text: .constant(text)).monospaced().bold().italic().probe("monospacedBold")
                TextEditor(text: .constant(text)).fontDesign(.serif).probe("serif")
                TextEditor(text: .constant(text)).fontDesign(.rounded).probe("rounded")
            }
            VStack(spacing: 8) {
                TextEditor(text: .constant(text)).font(.body).probe("body")
                TextEditor(text: .constant(text)).font(.body).bold().probe("bodyBold")
                TextEditor(text: .constant(text)).font(.system(size: 13)).probe("system")
                TextEditor(text: .constant(text)).font(.system(size: 13)).italic().probe("systemItalic")
                TextEditor(text: .constant(text)).font(.system(size: 13, design: .serif)).probe("systemSerif")
                TextEditor(text: .constant(text)).font(.system(size: 17)).monospaced().probe("systemMonospaced")
                TextEditor(text: .constant(text)).font(.largeTitle).probe("largeTitle")
                TextEditor(text: .constant(text)).font(.caption).lineSpacing(4).probe("captionSpaced")
            }
        }
        .padding(8)
    }

    /// The iOS text view's lines: the body font by default, and fonts and traits of the environment.
    public static let linesIOS = Fixture("ios/texteditor/lines", size: CGSize(width: 390, height: 620)) {
        let text = "Hello 123\nWorld"
        return HStack(alignment: .top, spacing: 8) {
            VStack(spacing: 8) {
                TextEditor(text: .constant(text)).probe("plain")
                TextEditor(text: .constant(text)).bold().probe("bold")
                TextEditor(text: .constant(text)).italic().probe("italic")
                TextEditor(text: .constant(text)).monospaced().probe("monospaced")
                TextEditor(text: .constant(text)).fontDesign(.serif).probe("serif")
                TextEditor(text: .constant(text)).lineSpacing(6).probe("spaced")
            }
            VStack(spacing: 8) {
                TextEditor(text: .constant(text)).font(.system(size: 13)).probe("system13")
                TextEditor(text: .constant(text)).font(.system(size: 17)).probe("system17")
                TextEditor(text: .constant(text)).font(.title).probe("title")
                TextEditor(text: .constant(text)).font(.caption).probe("caption")
                TextEditor(text: .constant(text)).font(.custom("Helvetica", size: 17)).probe("helvetica")
                TextEditor(text: .constant(TextMetricsRequests.paragraph)).probe("wrapping")
            }
        }
        .padding(8)
    }.platform(.iOS)

    /// Every text style in the iOS text view (two lines each), and a named font at another size.
    public static let stylesIOS = Fixture("ios/texteditor/styles", size: CGSize(width: 390, height: 620)) {
        let text = "Hello 123\nWorld"
        return HStack(alignment: .top, spacing: 8) {
            VStack(spacing: 8) {
                TextEditor(text: .constant(text)).font(.largeTitle).probe("largeTitle")
                TextEditor(text: .constant(text)).font(.title2).probe("title2")
                TextEditor(text: .constant(text)).font(.title3).probe("title3")
                TextEditor(text: .constant(text)).font(.headline).probe("headline")
                TextEditor(text: .constant(text)).font(.subheadline).probe("subheadline")
                TextEditor(text: .constant(text)).font(.callout).probe("callout")
            }
            VStack(spacing: 8) {
                TextEditor(text: .constant(text)).font(.footnote).probe("footnote")
                TextEditor(text: .constant(text)).font(.caption).probe("caption")
                TextEditor(text: .constant(text)).font(.caption2).probe("caption2")
                TextEditor(text: .constant(text)).font(.custom("Helvetica", size: 12)).probe("helvetica12")
                TextEditor(text: .constant(text)).font(.system(size: 24)).probe("system24")
                TextEditor(text: .constant(text)).font(.system(size: 17, design: .serif)).probe("serif17")
            }
        }
        .padding(8)
    }.platform(.iOS)

    public static let all: [Fixture] = [basic, sizing, styles, steps, corners, faces, linesIOS, stylesIOS]
}

/// A text editor with its find navigator presented (macOS 26's `findNavigator(isPresented:)`
/// on an editor; older harness targets show the plain editor).
struct FindableEditor: View {
    var body: some View {
        // The macOS 26 SDK (Xcode 27, Swift 6.3) knows the editor's find navigator; CI's macOS
        // 15 toolchain does not and builds the plain editor (the golden comes from the newer OS).
        #if compiler(>=6.2)
        if #available(macOS 26.0, iOS 16.0, *) {
            TextEditor(text: .constant("Find me here")).findNavigator(isPresented: .constant(true))
        } else {
            TextEditor(text: .constant("Find me here"))
        }
        #else
        TextEditor(text: .constant("Find me here"))
        #endif
    }
}
