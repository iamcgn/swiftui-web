// Localized text as an app writes it: `Text` keys with interpolated values looked up in the
// package's tables, plural forms chosen by the values. `Plurals.stringsdict` has a zero, one and
// other form; `Catalog.xcstrings` has a plain entry, a plural variation and a substitution with
// its own plural; `String(localized:)` reads the same tables. A number shows in the locale's
// format, as on iOS ("1,250").
import SwiftUI

enum LocalizedCheck {
    static var text: Text {
        Text("localized: ")
            + Text("\(0) rockets", tableName: "Plurals", bundle: .module) + Text(" | ")
            + Text("\(1) rockets", tableName: "Plurals", bundle: .module) + Text(" | ")
            + Text("\(1250) rockets", tableName: "Plurals", bundle: .module) + Text(" | ")
            + Text(verbatim: String(localized: "\(2) rockets", table: "Plurals", bundle: .module)) + Text(" | ")
            + Text("launch.title", tableName: "Catalog", bundle: .module) + Text(" | ")
            + Text("\(1) boosters landed", tableName: "Catalog", bundle: .module) + Text(" | ")
            + Text("\("Ada") has \(1) crew", tableName: "Catalog", bundle: .module)
    }
}
