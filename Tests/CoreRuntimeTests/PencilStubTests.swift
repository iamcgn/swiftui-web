// Apple Pencil's double tap and squeeze are stubs only: each modifier warns once in the console,
// and the view it modifies draws as before.
import Testing
import SwiftUI
import SwiftUIWebCore
import WebFoundation

@Suite(.serialized) @MainActor struct PencilStubTests {
    @Test func thePencilModifiersWarnThatTheyAreStubs() {
        _ = Text("Canvas").onPencilDoubleTap { _ in }
        _ = Text("Canvas").onPencilSqueeze { _ in }
        #expect(_WebStub.hasWarned("View.onPencilDoubleTap(perform:)"))
        #expect(_WebStub.hasWarned("View.onPencilSqueeze(perform:)"))
    }
}
