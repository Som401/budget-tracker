import Foundation

/// Everything a person can change. Kept away from the screens so it can be checked on its own.
extension AppData {
    /// Payments waiting for an answer, newest first.
    var toReview: [Transaction] {
        transactions.filter { $0.needsReview || $0.isHeld }.sorted(by: Self.newestFirst)
    }

    var unclear: [SetAside] { setAside.filter { $0.reason == .unclear } }
    var reviewCount: Int { toReview.count + unclear.count }

    /// Withdrawals minus cash payments. Nil until a withdrawal is known, because cash alone says nothing.
    var cashLeft: Int? {
        guard transactions.contains(where: { $0.account != .cash && $0.cash != 0 }) else { return nil }
        return transactions.reduce(0) { $0 + $1.cash }
    }

    static func newestFirst(_ a: Transaction, _ b: Transaction) -> Bool {
        if a.day != b.day { return a.day > b.day }
        return (a.time ?? a.day.date) > (b.time ?? b.day.date)
    }

    func transaction(_ id: UUID) -> Transaction? { transactions.first { $0.id == id } }

    /// Adds or replaces a payment that a person filled in.
    mutating func save(_ t: Transaction) {
        var t = t
        if let share = t.share, share >= t.amount { t.share = nil }
        t.needsReview = t.categoryID == Category.unsortedIn.id
        if let i = transactions.firstIndex(where: { $0.id == t.id }) { transactions[i] = t } else { transactions.append(t) }
        learn(from: t)
    }

    mutating func setCategory(_ category: Category, of id: UUID) {
        guard var t = transaction(id) else { return }
        t.categoryID = category.id
        save(t)
    }

    /// Remembers the category of a shop, and uses it for other payments there that still wait.
    private mutating func learn(from t: Transaction) {
        let key = Categoriser.key(t.name)
        guard t.direction == .out, !key.isEmpty, t.category.kind == .spending,
              t.categoryID != Category.uncategorised.id, !isPerson(t) else { return }
        rules[key] = t.categoryID
        for i in transactions.indices where transactions[i].needsReview && transactions[i].direction == .out
            && Categoriser.key(transactions[i].name) == key && !isPerson(transactions[i]) {
            transactions[i].categoryID = t.categoryID
            transactions[i].needsReview = false
        }
    }

    private func isPerson(_ t: Transaction) -> Bool { t.bankText.map(Capture.isPersonTransfer) ?? false }

    mutating func delete(_ id: UUID) {
        transactions.removeAll { $0.id == id }
        for i in transactions.indices where transactions[i].duplicateOf == id { transactions[i].duplicateOf = nil }
    }

    /// Answers "is this the same payment?". The one kept is the older entry, with its category and share.
    mutating func settleDuplicate(_ id: UUID, same: Bool) {
        guard let i = transactions.firstIndex(where: { $0.id == id }), let other = transactions[i].duplicateOf else { return }
        transactions[i].duplicateOf = nil
        guard same, let j = transactions.firstIndex(where: { $0.id == other }) else { return }
        let new = transactions[i]
        if transactions[j].source == .manual {
            transactions[j].source = new.source
            transactions[j].time = new.time
            transactions[j].day = new.day
            transactions[j].bankText = new.bankText
            transactions[j].fingerprint = new.fingerprint
            transactions[j].original = transactions[j].original ?? new.original
        }
        delete(id)
    }

    mutating func dismiss(_ id: UUID) {
        guard let i = setAside.firstIndex(where: { $0.id == id }) else { return }
        setAside[i].reason = .notMoney
    }

    mutating func removeSetAside(_ id: UUID) { setAside.removeAll { $0.id == id } }

    /// A payment to fill in by hand, started from a notification that was set aside.
    func draft(from item: SetAside) -> Transaction {
        Transaction(day: Day(item.receivedAt), time: item.receivedAt, name: item.title, amount: item.amount ?? 0,
                    direction: .out, account: .revolut,
                    categoryID: (Categoriser.shop(item.title, rules: rules) ?? .uncategorised).id,
                    source: .notification, bankText: item.text, fingerprint: item.fingerprint)
    }
}
