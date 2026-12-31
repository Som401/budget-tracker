import Foundation

/// One import, kept so that it can be undone.
struct ImportRecord: Codable, Identifiable, Equatable {
    var id = UUID()
    var date: Date
    var account: Account
    var first: Day, last: Day
    var added: Int, matched: Int
}

/// What an import did, or would do.
struct ImportReport: Equatable {
    var added: [Transaction] = []
    /// Payments typed or captured before, now confirmed by the bank.
    var matched: [Transaction] = []
    var alreadySaved = 0
    var toReview: Int { added.filter(\.needsReview).count }
}

extension AppData {
    /// Adds a statement. The check screen runs this on a copy, so what it shows is what gets saved.
    @discardableResult
    mutating func add(_ statement: Statement, at now: Date) -> ImportReport {
        var report = ImportReport(), seen: [String: Int] = [:]
        var known = Set(transactions.compactMap(\.statementKey))
        let batch = UUID(), account = statement.account

        for line in statement.lines {
            // Two equal payments on one day are told apart by their number, so a file imported twice adds nothing.
            let same = "\(account.rawValue)|\(line.day)|\(line.direction.rawValue)|\(line.amount)"
            let number = seen[same, default: 0]
            seen[same] = number + 1
            let key = "\(same)|\(number)"
            if known.contains(key) { report.alreadySaved += 1; continue }
            known.insert(key)

            if let i = match(line, account) {
                transactions[i].confirmed = true
                transactions[i].statementKey = key
                transactions[i].importID = batch
                report.matched.append(transactions[i])
            } else {
                let choice = Self.category(line, account, rules)
                let new = Transaction(day: line.day, name: line.name, amount: line.amount, direction: line.direction,
                                      account: account, categoryID: choice.category.id, source: .statement, confirmed: true,
                                      needsReview: !choice.sure, bankText: line.bankText, statementKey: key, importID: batch)
                transactions.append(new)
                report.added.append(new)
            }
        }
        if let first = statement.lines.map(\.day).min(), let last = statement.lines.map(\.day).max(),
           !report.added.isEmpty || !report.matched.isEmpty {
            imports = [ImportRecord(id: batch, date: now, account: account, first: first, last: last,
                                    added: report.added.count, matched: report.matched.count)] + (imports ?? [])
        }
        return report
    }

    /// Removes what an import added. Payments that were there before stay.
    mutating func undoImport(_ id: UUID) {
        for t in transactions where t.importID == id && t.source == .statement { delete(t.id) }
        for i in transactions.indices where transactions[i].importID == id {
            transactions[i].confirmed = false
            transactions[i].statementKey = nil
            transactions[i].importID = nil
        }
        imports?.removeAll { $0.id == id }
    }

    /// A payment typed or captured earlier: same account, amount and direction, a few days apart at most.
    /// The same shop name wins, then the closest day.
    private func match(_ line: StatementLine, _ account: Account) -> Int? {
        let name = Categoriser.key(line.name)
        func distance(_ t: Transaction) -> Int {
            let other = Categoriser.key(t.name)
            let sameName = !other.isEmpty && !name.isEmpty && (name.contains(other) || other.contains(name))
            return abs(t.day.days(until: line.day)) + (sameName ? 0 : 100)
        }
        return transactions.indices.filter { i in
            let t = transactions[i]
            return t.source != .statement && !t.confirmed && !t.isHeld && t.account == account && t.direction == line.direction
                && t.amount == line.amount && abs(t.day.days(until: line.day)) <= 5
        }.min { distance(transactions[$0]) < distance(transactions[$1]) }
    }

    private static func category(_ line: StatementLine, _ account: Account, _ rules: [String: String]) -> (category: Category, sure: Bool) {
        let t = Categoriser.key(line.bankText)
        func says(_ pattern: String) -> Bool { t.range(of: "\\b(?:\(pattern))\\b", options: .regularExpression) != nil }

        // First, because a fee also repeats the words of the payment it belongs to.
        if t.hasPrefix("frais ") || says("bank fee|cotisation|commission|agios") { return (Category.with(id: "fees"), true) }
        if says("livret") { return (.savings, true) }
        // Money between SG and Revolut appears on both statements and is neither spending nor income.
        if account == .sg && says("revolut") { return (.transfer, true) }
        if account == .revolut && says("topup|top up|recharge|rechargement|ajout d argent") { return (.transfer, true) }
        if says("exchange|change de devises|to pocket|vers le coffre") { return (.transfer, true) }
        if line.direction == .out && says("atm|retrait|retrait dab|cash withdrawal") { return (.withdrawal, true) }
        if line.direction == .in && says("salaire|salary|paie|paye") { return (.income, true) }

        let person = says("vir|virement|transfer")
        let shop = person ? nil : Categoriser.shop(line.name, rules: rules)
        if line.direction == .out { return shop.map { ($0, true) } ?? (.uncategorised, false) }
        // Money back from a shop lowers spending there.
        if let shop, shop.kind == .spending { return (shop, true) }
        return (.unsortedIn, false)
    }
}
