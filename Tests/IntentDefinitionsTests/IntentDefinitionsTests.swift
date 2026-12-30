// The declarations the IntentDefinitions plugin writes from Base.lproj/Widgets.intentdefinition,
// as Xcode generates them for a widget's configuration (Dime's budget and insights widgets):
// an intent's parameters (an object, an enum, a Boolean, several strings), its response codes,
// its handling protocol with the options provider and the resolve methods, a custom type and an
// enum with their resolution results, and the intent in an `IntentConfiguration`.
import Testing
import SwiftUI
import Intents
import WidgetKit

#if !os(WASI)
private struct BudgetEntry: TimelineEntry {
    let date: Date
    let configuration: BudgetConfigurationIntent
}

private struct BudgetProvider: IntentTimelineProvider {
    func placeholder(in context: Context) -> BudgetEntry { BudgetEntry(date: Date(timeIntervalSince1970: 0), configuration: BudgetConfigurationIntent()) }
    func getSnapshot(for configuration: BudgetConfigurationIntent, in context: Context, completion: @escaping (BudgetEntry) -> Void) {
        completion(BudgetEntry(date: Date(timeIntervalSince1970: 0), configuration: configuration))
    }
    func getTimeline(for configuration: BudgetConfigurationIntent, in context: Context, completion: @escaping (Timeline<BudgetEntry>) -> Void) {
        completion(Timeline(entries: [BudgetEntry(date: Date(timeIntervalSince1970: 0), configuration: configuration)], policy: .never))
    }
}

/// An Intents extension's handler, as Dime's lists its budgets.
private final class BudgetHandler: INExtension, BudgetConfigurationIntentHandling {
    override func handler(for _: INIntent) -> Any { self }
    func provideBudgetOptionsCollection(for intent: BudgetConfigurationIntent, with completion: @escaping (INObjectCollection<Budget>?, (any Error)?) -> Void) {
        completion(INObjectCollection(items: [Budget(identifier: "food", display: "Food"), Budget(identifier: "rent", display: "Rent")]), nil)
    }
}

/// A handler that resolves the parameters, as an app checks a widget's configuration: a budget
/// it asks about, a period it needs, and categories it takes one by one.
private final class ResolvingHandler: BudgetConfigurationIntentHandling {
    func resolveBudget(for intent: BudgetConfigurationIntent, with completion: @escaping (BudgetConfigurationBudgetResolutionResult) -> Void) {
        if intent.budget?.identifier == "old" {
            completion(.unsupported(forReason: .archived))
            return
        }
        guard let budget = intent.budget else {
            completion(.disambiguation(with: [Budget(identifier: "food", display: "Food"), Budget(identifier: "rent", display: "Rent")]))
            return
        }
        completion(.success(with: budget))
    }
    func resolvePeriod(for intent: BudgetConfigurationIntent) async -> PeriodResolutionResult {
        intent.period == .unknown ? .needsValue() : .success(with: intent.period)
    }
    func resolveCategories(for intent: BudgetConfigurationIntent, with completion: @escaping ([INStringResolutionResult]) -> Void) {
        completion((intent.categories ?? []).map { category -> INStringResolutionResult in
            category.isEmpty ? INStringResolutionResult.unsupported() : INStringResolutionResult.success(with: category)
        })
    }
}

@Suite struct IntentDefinitionsTests {
    @Test func anIntentHasItsParametersUnsetAtFirst() {
        let intent = BudgetConfigurationIntent()
        #expect(intent.budget == nil && intent.period == .unknown && intent.showsIncome == nil && intent.categories == nil)
        intent.budget = Budget(identifier: "food", display: "Food")
        intent.budget?.amount = 120
        intent.period = .month
        intent.showsIncome = true
        intent.categories = ["Groceries", "Dining"]
        #expect(intent.budget?.displayString == "Food" && intent.budget?.amount?.intValue == 120)
        #expect(intent.period.rawValue == 2 && intent.showsIncome?.boolValue == true && intent.categories?.count == 2)
        // An intent with no parameters, as Clendar's `ConfigurationIntent`.
        _ = ConfigurationIntent()
    }

    @Test func theEnumAndTheResponseCodesAreXcodesNumbers() {
        #expect(Period.allCases.map(\.rawValue) == [0, 1, 2])
        #expect(BudgetConfigurationIntentResponse.Code.success.rawValue == 4)
        #expect(BudgetConfigurationIntentResponse.Code.overBudget.rawValue == 100)
        let response = BudgetConfigurationIntentResponse(code: .failure, userActivity: nil)
        #expect(response.code == .failure)
    }

    @Test func aHandlerListsTheOptionsAndTheRestHaveDefaults() {
        let handler = BudgetHandler()
        #expect(handler.handler(for: BudgetConfigurationIntent()) as? BudgetHandler === handler)
        var names: [String] = []
        handler.provideBudgetOptionsCollection(for: BudgetConfigurationIntent()) { collection, _ in
            names = collection?.allItems.map(\.displayString) ?? []
        }
        #expect(names == ["Food", "Rent"])
        var code: BudgetConfigurationIntentResponse.Code?
        handler.handle(intent: BudgetConfigurationIntent()) { code = $0.code }
        #expect(code == .success)
    }

    @Test func aHandlerResolvesTheParameters() async {
        let handler = ResolvingHandler()
        let intent = BudgetConfigurationIntent()
        // No budget yet: the user picks between the two.
        var budget: BudgetResolutionResult?
        handler.resolveBudget(for: intent) { budget = $0 }
        #expect(budget?._kind == .disambiguation && (budget?._values as? [Budget])?.map(\.displayString) == ["Food", "Rent"])
        // The async form the generated default writes calls the completion form.
        intent.budget = Budget(identifier: "rent", display: "Rent")
        let resolved = await handler.resolveBudget(for: intent)
        #expect(resolved._kind == .success && (resolved._value as? Budget)?.identifier == "rent")

        #expect(await handler.resolvePeriod(for: intent)._kind == .needsValue)
        intent.period = .month
        let period = await handler.resolvePeriod(for: intent)
        #expect(period._kind == .success && period._value as? Period == .month)

        intent.categories = ["Groceries", ""]
        var categories: [INStringResolutionResult] = []
        handler.resolveCategories(for: intent) { categories = $0 }
        #expect(categories.map(\._kind) == [.success, .unsupported(reason: 0)] && categories.first?._value as? String == "Groceries")

        // A budget the app has archived: the definition's own reason, numbered from 1.
        intent.budget = Budget(identifier: "old", display: "Old")
        let archived = await handler.resolveBudget(for: intent)
        #expect(archived._kind == .unsupported(reason: 1) && BudgetConfigurationBudgetUnsupportedReason.overdrawn.rawValue == 2)
        let wrapped = BudgetConfigurationBudgetResolutionResult(budgetResolutionResult: .success(with: Budget(identifier: "x", display: "X")))
        #expect(wrapped._kind == .success && (wrapped._value as? Budget)?.identifier == "x")

        // A parameter the app doesn't resolve doesn't matter, in either form.
        var showsIncome: INBooleanResolutionResult?
        handler.resolveShowsIncome(for: intent) { showsIncome = $0 }
        #expect(showsIncome?._kind == .notRequired)
        #expect(await handler.resolveShowsIncome(for: intent)._kind == .notRequired)
        #expect(INBooleanResolutionResult.confirmationRequired(with: true)._value as? Bool == true)
    }

    @MainActor @Test func theIntentConfiguresAWidget() {
        let configuration = IntentConfiguration(kind: "Budget", intent: BudgetConfigurationIntent.self, provider: BudgetProvider()) { entry in
            Text(entry.configuration.budget?.displayString ?? "No budget")
        }
        #expect(configuration.kind == "Budget")
        #expect(configuration._view(for: BudgetEntry(date: Date(), configuration: BudgetConfigurationIntent())) != nil)
    }
}
#endif
