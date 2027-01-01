// Stubs for what no browser or desktop app can reach (Corey, 2027-01-01: "They should be stubbed
// and log a message and carry code comments stating they're stubs only. Apps should still be able
// to build and execute regardless."): Apple services and hardware such as WeatherKit, StoreKit,
// Siri, CloudKit, HealthKit, Game Center, widgets and Live Activities, and in a page the parts only
// the desktop app could do.
//
// A stub keeps the API, so an app builds and runs. It never crashes and never pretends to
// succeed: it answers as a device without the feature does (false from isAvailable, the matching
// error, an empty result, nobody signed in), so the app takes its own fallback. The first time an
// app reaches one, `_WebStub.used` writes one console warning naming the API and what won't happen;
// nothing of the app's data goes in it. Each stub carries the comment
//
//     // Stub only (SwiftUI Web): <what it can't do and why>
//
// on the line above the call, so a search for "Stub only (SwiftUI Web)" lists every one. This file
// uses nothing from Foundation, so it adds nothing to an app that uses none of the stubs.

/// The one console warning a stub writes the first time an app uses it.
public enum _WebStub {
    /// Where the warning goes: the browser's console.warn when the canvas host runs, `print`
    /// elsewhere, or a test's stand-in.
    nonisolated(unsafe) public static var log: (String) -> Void = { print($0) }
    nonisolated(unsafe) private static var said: Set<String> = []

    /// Warns once that `api` is a stub only here, and what won't happen (`instead`, as in "every
    /// request fails with .unavailable").
    public static func used(_ api: String, _ instead: String) {
        guard !said.contains(api) else { return }
        said.insert(api)
        log("SwiftUI Web: \(api) is a stub only, with no route in a browser or the desktop app: \(instead).")
    }

    /// Whether `api` has warned already.
    public static func hasWarned(_ api: String) -> Bool { said.contains(api) }

    /// Forgets the warnings, so a test sees each one again.
    public static func _reset() { said = [] }
}
