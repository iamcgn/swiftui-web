// `os_log`'s format strings as the os and OSLog shadows read them (issue 628): a message is
// written with its arguments kept, so an entry read back gives each placeholder its own value,
// even where two placeholders sit side by side.
import Testing
import WebFoundation

@Suite struct OSLogFormatTests {
    @Test func placeholdersSplitTheFormatIntoRuns() {
        let runs = _OSLogFormat.runs("id %{public}d of %@: 100%% at %.2f")
        #expect(runs.map(\.literal) == ["id ", " of ", ": 100% at ", ""])
        #expect(runs.map(\.placeholder) == ["%{public}d", "%@", "%.2f", ""])
        #expect(runs.map(\.conversion) == ["d", "@", "f", nil])
        #expect(_OSLogFormat.runs("%ld items").map(\.conversion) == ["d", nil])
    }

    @Test func renderingPutsEachArgumentInPlace() {
        let rendered = _OSLogFormat.render("%@%@", ["x", "y"])
        #expect(rendered.message == "xy")
        #expect(rendered.arguments == ["x", "y"])
        let short = _OSLogFormat.render("%@ and %@", ["only"])
        #expect(short.message == "only and ")
        #expect(short.arguments == ["only"])
    }

    @Test func adjacentPlaceholdersKeepTheirOwnValues() {
        let rendered = _OSLogFormat.render("%@%@", ["x", "y"])
        let values = _OSLogFormat.arguments(_OSLogFormat.runs("%@%@"), message: rendered.message,
                                            recorded: rendered.arguments)
        #expect(values == ["x", "y"])
    }

    @Test func aMessageWithoutItsArgumentsSaysWhatItCannotSeparate() {
        // Read back from the text alone, `xy` could be any split, so neither value is given.
        #expect(_OSLogFormat.arguments(_OSLogFormat.runs("%@%@"), message: "xy", recorded: nil) == [nil, nil])
        // A literal between them separates them.
        #expect(_OSLogFormat.arguments(_OSLogFormat.runs("%@/%@"), message: "x/y", recorded: nil) == ["x", "y"])
        #expect(_OSLogFormat.arguments(_OSLogFormat.runs("a%@%@b%@c"), message: "a12b3c", recorded: nil) == [nil, nil, "3"])
        #expect(_OSLogFormat.arguments(_OSLogFormat.runs("[%@] (%d)"), message: "[a] (7)", recorded: nil) == ["a", "7"])
        // A message that doesn't follow its format gives nothing.
        #expect(_OSLogFormat.arguments(_OSLogFormat.runs("[%@]"), message: "a]", recorded: nil) == nil)
    }

    @Test func recordedArgumentsStopAtTheLastOne() {
        #expect(_OSLogFormat.arguments(_OSLogFormat.runs("%@ %@"), message: "a ", recorded: ["a"]) == ["a", nil])
    }
}
