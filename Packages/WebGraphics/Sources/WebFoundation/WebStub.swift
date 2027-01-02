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
// on the line above the call, so a search for "Stub only (SwiftUI Web)" lists every one. Native
// tests call stubs from many threads at once, so one lock guards what the helper keeps: Apple's
// Foundation's lock natively, and on wasm WebFoundation's own, which never waits.
#if !os(WASI)
import Foundation
#endif

/// The one console warning a stub writes the first time an app uses it.
public enum _WebStub {
    nonisolated(unsafe) private static var _log: (String) -> Void = { print($0) }
    nonisolated(unsafe) private static var said: [String: String] = [:]
    private static let lock = NSLock()

    /// Where the warning goes: the browser's console.warn when the canvas host runs, `print`
    /// elsewhere.
    public static var log: (String) -> Void {
        get { lock.withLock { _log } }
        set { lock.withLock { _log = newValue } }
    }

    /// Warns once that `api` is a stub only here, and what won't happen (`instead`, as in "every
    /// request fails with .unavailable").
    public static func used(_ api: String, _ instead: String) {
        say(api, "SwiftUI Web: \(api) is a stub only, with no route in a browser or the desktop app: \(instead).")
    }

    private static func say(_ api: String, _ line: String) {
        let write: ((String) -> Void)? = lock.withLock {
            guard said[api] == nil else { return nil }
            said[api] = line
            return _log
        }
        write?(line)
    }

    /// Warns once that `api` is a stub only in a page, though the desktop app could do it later
    /// (it runs the same page for now): a socket, the person's photos or contacts, Face ID.
    public static func pageOnly(_ api: String, _ instead: String) {
        say(api, "SwiftUI Web: \(api) is a stub only in a browser and, for now, the desktop app: \(instead).")
    }

    /// Whether `api` has warned already.
    public static func hasWarned(_ api: String) -> Bool { warning(for: api) != nil }

    /// The warning `api` wrote, if it has warned.
    public static func warning(for api: String) -> String? { lock.withLock { said[api] } }
}
