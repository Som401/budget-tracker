import Foundation

enum Direction: String, Codable { case `in`, out }

enum Account: String, Codable, CaseIterable, Identifiable {
    case revolut, sg, cash
    var id: String { rawValue }
    var name: String {
        switch self {
        case .revolut: "Revolut"
        case .sg: "SG"
        case .cash: "Cash"
        }
    }
}

/// The amount in the currency really paid, when it was not euros.
struct ForeignAmount: Codable, Equatable {
    var value: String
    var currency: String

    init(_ value: Decimal, _ currency: String) {
        self.value = "\(value)"
        self.currency = currency
    }

    var decimal: Decimal { Decimal(string: value, locale: Locale(identifier: "en_US_POSIX")) ?? 0 }
}

/// One payment or movement. Amounts are euro cents, always positive; `direction` gives the sign.
/// Fields added after the first release must be optional, so older files and backups still open.
struct Transaction: Codable, Identifiable, Equatable {
    enum Source: String, Codable { case manual, notification, statement }

    var id = UUID()
    var day: Day
    var time: Date?
    var name: String
    var amount: Int
    var direction: Direction
    var account: Account
    var categoryID: String
    /// Only this part counts, when the payment was shared.
    var share: Int?
    var original: ForeignAmount?
    var source: Source
    /// True once a bank statement contains it.
    var confirmed = false
    var needsReview = false
    /// Set when it may be the same payment as another one. It is not counted until that is answered.
    var duplicateOf: UUID?
    /// The notification it came from, with balances masked.
    var bankText: String?
    /// Recognises the same notification arriving twice.
    var fingerprint: String?
    /// Which statement line this is, so the same line is never added twice.
    var statementKey: String?
    var importID: UUID?

    var category: Category { Category.with(id: categoryID) }
    /// The part that is really this person's.
    var counted: Int { min(share ?? amount, amount) }
    var isHeld: Bool { duplicateOf != nil }

    /// Effect on spending: a refund lowers it.
    var spending: Int { isHeld || category.kind != .spending ? 0 : direction == .out ? counted : -counted }
    var income: Int { isHeld || category.kind != .income ? 0 : direction == .in ? counted : -counted }
    /// Money moved to the Livret, minus money taken back.
    var saved: Int { isHeld || categoryID != Category.savings.id ? 0 : direction == .out ? amount : -amount }
    /// Effect on the cash in the wallet.
    var cash: Int {
        if isHeld { return 0 }
        if account == .cash { return direction == .in ? amount : -amount }
        return categoryID == Category.withdrawal.id && direction == .out ? amount : 0
    }
}

/// A notification that was kept but not counted.
struct SetAside: Codable, Identifiable, Equatable {
    enum Reason: String, Codable {
        /// Not understood, so a person must look at it.
        case unclear
        /// An alert, an offer or a summary.
        case notMoney
        /// The same notification again.
        case repeated
    }

    var id = UUID()
    var receivedAt: Date
    var title: String
    var text: String
    var amount: Int?
    var reason: Reason
    var fingerprint: String?
}

/// Everything the app knows. The data file and the backup file both contain exactly this.
struct AppData: Codable, Equatable {
    var version = 1
    var transactions: [Transaction] = []
    var setAside: [SetAside] = []
    /// Remembered choices for shops: "carrefour" gives "groceries".
    var rules: [String: String] = [:]
    var calendar = MonthCalendar()
    /// Dinars for one euro, as text so it stays exact.
    var dinarsPerEuro = "3.40"
    /// Newest first. Optional because files from the first version don't have it.
    var imports: [ImportRecord]?

    static let currentVersion = 1
}

enum Money {
    static func cents(_ value: Decimal) -> Int {
        var input = value * 100, output = Decimal()
        NSDecimalRound(&output, &input, 0, .plain)
        return NSDecimalNumber(decimal: output).intValue
    }

    static func decimal(_ cents: Int) -> Decimal { Decimal(cents) / 100 }

    /// Reads what a person types, with a comma or a point. Nothing else is accepted.
    static func typed(_ text: String) -> Decimal? {
        let s = text.filter { !$0.isWhitespace }.replacingOccurrences(of: ",", with: ".")
        guard !s.isEmpty, s.count <= 12, s.allSatisfy({ ("0"..."9").contains($0) || $0 == "." }),
              s.filter({ $0 == "." }).count <= 1, s != "." else { return nil }
        return Decimal(string: s, locale: Locale(identifier: "en_US_POSIX"))
    }

    static func euros(fromDinars value: Decimal, rate: String) -> Int? {
        guard let rate = typed(rate), rate > 0 else { return nil }
        return cents(value / rate)
    }
}
