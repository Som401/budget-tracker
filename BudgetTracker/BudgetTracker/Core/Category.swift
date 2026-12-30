import Foundation

struct Category: Identifiable, Hashable {
    enum Kind { case spending, income, neutral }

    let id: String
    let name: String
    let symbol: String
    let kind: Kind

    static let uncategorised = Category(id: "uncategorised", name: "Uncategorised", symbol: "questionmark", kind: .spending)
    /// Money that arrived and still needs an answer. It counts as nothing until then.
    static let unsortedIn = Category(id: "unsorted-in", name: "Money received", symbol: "arrow.down", kind: .neutral)
    static let income = Category(id: "income", name: "Income", symbol: "arrow.down.circle", kind: .income)
    static let savings = Category(id: "savings", name: "Savings", symbol: "banknote", kind: .neutral)
    static let transfer = Category(id: "transfer", name: "Between my accounts", symbol: "arrow.left.arrow.right", kind: .neutral)
    static let payback = Category(id: "payback", name: "Payback", symbol: "person.2", kind: .neutral)
    static let withdrawal = Category(id: "withdrawal", name: "Cash withdrawal", symbol: "eurosign.bank.building", kind: .neutral)

    static let spending: [Category] = [
        Category(id: "groceries", name: "Groceries", symbol: "cart", kind: .spending),
        Category(id: "food", name: "Restaurants and coffee", symbol: "fork.knife", kind: .spending),
        Category(id: "shopping", name: "Shopping", symbol: "bag", kind: .spending),
        Category(id: "transport", name: "Transport", symbol: "tram", kind: .spending),
        Category(id: "housing", name: "Housing", symbol: "house", kind: .spending),
        Category(id: "bills", name: "Bills and phone", symbol: "bolt", kind: .spending),
        Category(id: "subs", name: "Subscriptions", symbol: "repeat", kind: .spending),
        Category(id: "travel", name: "Travel", symbol: "airplane", kind: .spending),
        Category(id: "health", name: "Health", symbol: "cross.case", kind: .spending),
        Category(id: "leisure", name: "Leisure", symbol: "ticket", kind: .spending),
        Category(id: "gifts", name: "Gifts", symbol: "gift", kind: .spending),
        Category(id: "insurance", name: "Insurance", symbol: "shield", kind: .spending),
        Category(id: "taxes", name: "Taxes", symbol: "building.columns", kind: .spending),
        Category(id: "fees", name: "Bank fees", symbol: "percent", kind: .spending),
        uncategorised,
    ]

    private static let byID = Dictionary(uniqueKeysWithValues:
        (spending + [unsortedIn, income, savings, transfer, payback, withdrawal]).map { ($0.id, $0) })

    /// An unknown id, for example from a newer backup, stays visible as uncategorised.
    static func with(id: String) -> Category { byID[id] ?? uncategorised }

    /// What a person can choose for money in that direction.
    static func choices(for direction: Direction) -> [Category] {
        switch direction {
        case .out: spending + [withdrawal, savings, transfer, payback]
        case .in: [income, payback, transfer, savings] + spending
        }
    }
}
