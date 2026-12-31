import Foundation

// Checks the app's logic without XCTest. All names and amounts are invented.
// swiftc -swift-version 5 Core/*.swift NotificationParser.swift ReceivedText.swift CoreCheck/main.swift

var total = 0
var bad = 0

func check(_ name: String, _ ok: Bool) {
    total += 1
    if !ok {
        bad += 1
        print("FAIL", name)
    }
}

// MARK: - Helpers

let base = Date(timeIntervalSince1970: 1_780_000_000)
let today = Day(2026, 5, 28)
let may = BudgetMonth(year: 2026, month: 5)

@discardableResult
func send(_ title: String, _ message: String, minute: Int, into data: inout AppData) -> Capture.Result {
    let received = ReceivedText(title: title, message: message, whole: nil)
    let time: Date = base.addingTimeInterval(TimeInterval(minute * 60))
    return Capture.add(received, at: time, day: today, to: &data)
}

func added(_ result: Capture.Result, _ data: AppData) -> Transaction? {
    if case .added(let id) = result { return data.transaction(id) }
    return nil
}

func manual(_ name: String, _ amount: Int, _ category: String, direction: Direction = .out,
            account: Account = .revolut, share: Int? = nil, day: Day = today) -> Transaction {
    Transaction(day: day, name: name, amount: amount, direction: direction, account: account,
                categoryID: category, share: share, source: .manual)
}

func spent(_ data: AppData) -> Int { data.transactions.reduce(0) { $0 + $1.spending } }
func income(_ data: AppData) -> Int { data.transactions.reduce(0) { $0 + $1.income } }

func stored(_ data: AppData) -> String {
    guard let bytes = try? JSONEncoder().encode(data) else { return "" }
    return String(decoding: bytes, as: UTF8.self)
}

// MARK: - 1. Day

func dayChecks() {
    check("31 Feb clamps to 28", Day(2026, 2, 31) == Day(2026, 2, 28))
    check("31 Feb in a leap year clamps to 29", Day(2028, 2, 31).day == 29)
    check("31 April clamps to 30", Day(2026, 4, 31).day == 30)
    check("add days over year end", Day(2026, 12, 30).adding(days: 3) == Day(2027, 1, 2))
    check("subtract days over year end", Day(2027, 1, 2).adding(days: -3) == Day(2026, 12, 30))
    check("days until", Day(2026, 12, 31).days(until: Day(2027, 1, 1)) == 1)
    check("days until, backwards", Day(2027, 1, 1).days(until: Day(2026, 12, 1)) == -31)

    let encoded = (try? JSONEncoder().encode([Day(2026, 12, 5)])) ?? Data()
    check("JSON form", String(decoding: encoded, as: UTF8.self) == "[\"2026-12-05\"]")
    let decoded = try? JSONDecoder().decode([Day].self, from: Data("[\"2026-12-05\"]".utf8))
    check("JSON read back", decoded == [Day(2026, 12, 5)])

    check("ordering by day", Day(2026, 12, 4) < Day(2026, 12, 5))
    check("ordering by month", Day(2026, 11, 30) < Day(2026, 12, 1))
    check("ordering by year", Day(2026, 12, 31) < Day(2027, 1, 1))

    let instant: Date = ISO8601DateFormatter().date(from: "2026-12-05T23:30:00Z")!
    let zones: [(String, Day)] = [("UTC", Day(2026, 12, 5)), ("Europe/Paris", Day(2026, 12, 6)),
                                  ("America/New_York", Day(2026, 12, 5)), ("Asia/Tokyo", Day(2026, 12, 6))]
    for (zone, expected) in zones {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        check("day of an instant in \(zone)", Day(instant, calendar: calendar) == expected)
    }
}

// MARK: - 2. MonthCalendar

func contiguity(_ calendar: MonthCalendar, _ label: String) {
    var spans: [(month: BudgetMonth, start: Day, end: Day)] = []
    let firstIndex: Int = BudgetMonth(year: 2025, month: 11).index
    let lastIndex: Int = BudgetMonth(year: 2028, month: 3).index
    for index in firstIndex...lastIndex {
        let m = BudgetMonth(index: index)
        spans.append((month: m, start: calendar.start(of: m), end: calendar.end(of: m)))
    }
    var problems: [String] = []
    for i in 1..<spans.count where spans[i - 1].end.adding(days: 1) != spans[i].start {
        problems.append("gap or overlap before \(spans[i].month.key)")
    }
    var day = Day(2026, 1, 1)
    let stop = Day(2028, 1, 1)
    while day < stop {
        let owners = spans.filter { $0.start <= day && day <= $0.end }
        if owners.count != 1 {
            problems.append("\(day) is in \(owners.count) months")
        } else if calendar.month(containing: day) != owners[0].month {
            problems.append("\(day): month(containing:) says \(calendar.month(containing: day).key)")
        }
        day = day.adding(days: 1)
    }
    check("\(label): \(problems.first ?? "")", problems.isEmpty)
}

func monthChecks() {
    let dec = BudgetMonth(year: 2026, month: 12)
    let nov = dec.previous
    let jan = dec.next

    let one = MonthCalendar()
    check("usual 1 start", one.start(of: dec) == Day(2026, 12, 1))
    check("usual 1 end", one.end(of: dec) == Day(2026, 12, 31))

    let late = MonthCalendar(usualDay: 28)
    check("usual 28 start", late.start(of: dec) == Day(2026, 11, 28))
    check("usual 28 end", late.end(of: dec) == Day(2026, 12, 27))

    let five = MonthCalendar(usualDay: 5)
    check("usual 5 start", five.start(of: dec) == Day(2026, 12, 5))
    check("usual 5 end", five.end(of: dec) == Day(2027, 1, 4))

    var changed = MonthCalendar()
    changed.setStart(Day(2026, 12, 3), of: dec)
    check("changed start", changed.start(of: dec) == Day(2026, 12, 3))
    check("changed start moves previous end", changed.end(of: nov) == Day(2026, 12, 2))
    check("changed start keeps own end", changed.end(of: dec) == Day(2026, 12, 31))
    check("changed start keeps previous start", changed.start(of: nov) == Day(2026, 11, 1))
    check("changed start keeps next start", changed.start(of: jan) == Day(2027, 1, 1))
    changed.setStart(Day(2026, 12, 1), of: dec)
    check("back to usual removes the change", changed.changed.isEmpty)

    changed.setStart(Day(2026, 12, 31), of: dec)
    check("clamped 13 days after the 1st", changed.start(of: dec) == Day(2026, 12, 14))
    changed.setStart(Day(2026, 10, 1), of: dec)
    check("clamped 13 days before the 1st", changed.start(of: dec) == Day(2026, 11, 18))

    for usual in 1...28 {
        let plain = MonthCalendar(usualDay: usual)

        var back = plain
        let usualStart = plain.start(of: dec)
        back.setStart(Day(2026, 12, 3), of: dec)
        back.setStart(usualStart, of: dec)
        check("usual \(usual): back to \(usualStart) removes the change, got \(back.start(of: dec))",
              back.changed.isEmpty && back.start(of: dec) == usualStart)

        contiguity(plain, "usual \(usual)")

        var mixed = plain
        mixed.setStart(Day(2026, 3, 14), of: BudgetMonth(year: 2026, month: 3))
        mixed.setStart(Day(2026, 3, 19), of: BudgetMonth(year: 2026, month: 4))
        mixed.setStart(Day(2026, 12, 3), of: dec)
        mixed.setStart(Day(2027, 1, 20), of: BudgetMonth(year: 2027, month: 2))
        contiguity(mixed, "usual \(usual), changes A")

        var other = plain
        other.setStart(Day(2026, 1, 31), of: BudgetMonth(year: 2026, month: 2))
        other.setStart(Day(2026, 2, 1), of: BudgetMonth(year: 2026, month: 3))
        other.setStart(Day(2027, 12, 31), of: BudgetMonth(year: 2027, month: 12))
        other.setStart(Day(2027, 12, 1), of: BudgetMonth(year: 2028, month: 1))
        contiguity(other, "usual \(usual), changes B")
    }
}

// MARK: - 3. Money

func moneyChecks() {
    check("comma", Money.typed("2,35").map(Money.cents) == 235)
    check("point", Money.typed("2.35").map(Money.cents) == 235)
    check("spaces", Money.typed("1 234,50").map(Money.cents) == 123450)
    for text in ["", ".", "1.2.3", "-3", "abc"] {
        check("rejects '\(text)'", Money.typed(text) == nil)
    }
    check("rounds half up", Money.typed("2.345").map(Money.cents) == 235)
    check("rounds down", Money.typed("2.344").map(Money.cents) == 234)
}

// MARK: - 4. Capture

func captureChecks() {
    var card = AppData()
    let r1 = send("Google", "⚒️ Vous avez payé 2,35 € (2,49 $US) à Google\nSolde EUR : 77,77 €", minute: 0, into: &card)
    let google = added(r1, card)
    check("card: added", google != nil)
    check("card: 235 cents", google?.amount == 235)
    check("card: money out", google?.direction == .out)
    check("card: original currency", google?.original?.currency == "USD")
    check("card: original value", google?.original?.decimal == Money.typed("2.49"))
    check("card: name", google?.name == "Google")
    let text = stored(card)
    check("card: data encodes", !text.isEmpty)
    check("card: balance never stored", !text.contains("77,77") && !text.contains("77.77"))

    var dinar = AppData()
    let r2 = send("Shop", "Vous avez payé 12,500 TND (3,70 €) à Shop", minute: 0, into: &dinar)
    for (text, cents) in [("Vous avez payé 3,70 € (12,500 TND) à Shop", 370), ("Vous avez payé 12,500 TND à Shop, soit 3,70 €", 370),
                          ("Vous avez payé 12,500 TND à Shop. Frais : 0,10 €. Total 3,80 €", 380),
                          ("You paid 1,200 USD (€1,034.50) at Shop", 103_450), ("Vous avez payé 300 SEK (26,10 €) à Shop", 2610),
                          ("Vous avez payé 4 200,000 TND (1 235,29 €) à Shop\nSolde EUR : 77,77 €", 123_529)] as [(String, Int)] {
        var one = AppData()
        check("only euros: \(text)", added(send("Shop", text, minute: 0, into: &one), one)?.amount == cents)
    }
    var noEuro = AppData()
    _ = send("Shop", "Vous avez payé 12,500 TND à Shop\nSolde EUR : 77,77 €", minute: 0, into: &noEuro)
    check("no euro amount: asked, not guessed", noEuro.transactions.isEmpty && noEuro.unclear.first?.amount == nil && noEuro.unclear.count == 1)
    check("dinar: 370 cents", added(r2, dinar)?.amount == 370)
    check("dinar: original currency", added(r2, dinar)?.original?.currency == "TND")
    check("dinar: original value", added(r2, dinar)?.original?.decimal == Money.typed("12.5"))

    var known = AppData()
    let r3 = send("Carrefour", "Vous avez payé 8,10 € à Carrefour", minute: 0, into: &known)
    check("known shop: category", added(r3, known)?.categoryID == "groceries")
    check("known shop: no review", known.toReview.isEmpty && added(r3, known) != nil)

    var unknown = AppData()
    let r4 = send("Zorblax", "Vous avez payé 6,00 € à Zorblax", minute: 0, into: &unknown)
    check("unknown shop: uncategorised", added(r4, unknown)?.categoryID == Category.uncategorised.id)
    check("unknown shop: counts as spending", spent(unknown) == 600)
    check("unknown shop: in review", unknown.toReview.count == 1)

    var received = AppData()
    let r5 = send("Nadia", "Nadia vous a envoyé 15,00 €", minute: 0, into: &received)
    check("received: money in", added(r5, received)?.direction == .in)
    check("received: needs review", received.toReview.count == 1)
    check("received: not income", income(received) == 0)
    check("received: not spending", spent(received) == 0)

    var person = AppData()
    let r6 = send("Paul", "Vous avez envoyé 12,00 € à Paul", minute: 0, into: &person)
    check("to Paul: not auto-categorised", added(r6, person)?.categoryID == Category.uncategorised.id)
    check("to Paul: in review", person.toReview.count == 1)

    var refund = AppData()
    send("Carrefour", "Vous avez payé 20,00 € à Carrefour", minute: 0, into: &refund)
    let r7 = send("Carrefour", "Vous avez été remboursé de 5,00 € par Carrefour", minute: 20, into: &refund)
    check("refund: groceries", added(r7, refund)?.categoryID == "groceries")
    check("refund: lowers spending", MonthSummary(may, in: refund).categories.first?.amount == 1500)
    check("refund: not income", income(refund) == 0)

    var cash = AppData()
    let r8 = send("Revolut", "Vous avez retiré 50 €", minute: 0, into: &cash)
    check("withdrawal: category", added(r8, cash)?.categoryID == Category.withdrawal.id)
    check("withdrawal: not spending", spent(cash) == 0)
    check("withdrawal: raises cash left", cash.cashLeft == 5000)

    var aside = AppData()
    let alert = send("Solde faible", "Votre solde est inférieur à 30 €", minute: 0, into: &aside)
    check("alert: not money", alert == .setAside(.notMoney))
    let offer = send("Offre", "Invitez un ami et recevez 200 €", minute: 1, into: &aside)
    check("offer: not money", offer == .setAside(.notMoney))
    let odd = send("Info", "Nouveaux tarifs dès 3,99 €", minute: 2, into: &aside)
    check("unknown wording: unclear", odd == .setAside(.unclear))
    check("set aside: nothing counted", aside.transactions.isEmpty)

    var empty = AppData()
    let e1 = send("", "", minute: 0, into: &empty)
    let e2 = send("", "", minute: 1, into: &empty)
    check("empty: unclear", e1 == .setAside(.unclear))
    check("second empty: unclear", e2 == .setAside(.unclear))
    check("both empty ones stay", empty.unclear.count == 2)
}

// MARK: - 5. Repeats

func repeatChecks() {
    let withBalance = "Vous avez payé 2,35 € à Google\nSolde EUR : 77,77 €"

    var twice = AppData()
    send("Google", withBalance, minute: 0, into: &twice)
    let again = send("Google", withBalance, minute: 5, into: &twice)
    check("repeat within 10 min: set aside", again == .setAside(.repeated))
    check("repeat within 10 min: one payment", twice.transactions.count == 1)
    let later = send("Google", withBalance, minute: 11, into: &twice)
    check("11 min after the first, with an ignored repeat between: new payment", added(later, twice) != nil)

    var apart = AppData()
    send("Google", withBalance, minute: 0, into: &apart)
    let next = send("Google", withBalance, minute: 11, into: &apart)
    check("same text after 11 min: added", added(next, apart) != nil)
    check("same text after 11 min: not held", added(next, apart)?.isHeld == false)
    check("same text after 11 min: both counted", spent(apart) == 470)

    var balances = AppData()
    send("Google", withBalance, minute: 0, into: &balances)
    send("Google", "Vous avez payé 2,35 € à Google\nSolde EUR : 75,42 €", minute: 1, into: &balances)
    check("different balances: two payments", balances.transactions.count == 2)
    check("different balances: both counted", spent(balances) == 470)

    let plain = "Vous avez payé 2,35 € à Google"
    var held = AppData()
    send("Google", plain, minute: 0, into: &held)
    let second = send("Google", plain, minute: 1, into: &held)
    let copy = added(second, held)
    check("no balance: added", held.transactions.count == 2)
    check("no balance: held as duplicate", copy?.isHeld == true)
    check("no balance: not counted", spent(held) == 235)
    check("no balance: in review", held.toReview.contains { $0.id == copy?.id })

    var yes = held
    var no = held
    if let id = copy?.id {
        yes.settleDuplicate(id, same: true)
        no.settleDuplicate(id, same: false)
    }
    check("duplicate settled as same: one", yes.transactions.count == 1 && spent(yes) == 235)
    check("duplicate settled as different: both", no.transactions.count == 2 && spent(no) == 470)
}

// MARK: - 6. Matching with a manual entry

func matchingChecks() {
    let message = "Vous avez payé 2,35 € à Zorblax\nSolde EUR : 70,00 €"

    var data = AppData()
    data.save(manual("Lunch", 235, "food", share: 100))
    let r = send("Zorblax", message, minute: 0, into: &data)
    let note = added(r, data)
    check("manual match: held", note?.isHeld == true)
    check("manual match: counted once", spent(data) == 100)

    var same = data
    var different = data
    if let id = note?.id {
        same.settleDuplicate(id, same: true)
        different.settleDuplicate(id, same: false)
    }
    check("same: one entry", same.transactions.count == 1)
    check("same: manual category kept", same.transactions.first?.categoryID == "food")
    check("same: manual share kept", same.transactions.first?.share == 100)
    check("same: counted once", spent(same) == 100)
    check("not same: two entries", different.transactions.count == 2)
    check("not same: both counted", spent(different) == 335)

    for account in [Account.cash, Account.sg] {
        var other = AppData()
        other.save(manual("Lunch", 235, "food", account: account))
        let result = send("Zorblax", message, minute: 0, into: &other)
        check("manual \(account.rawValue) entry never matches", added(result, other)?.isHeld == false)
    }

    var two = AppData()
    two.save(manual("Lunch", 235, "food"))
    let first = send("Zorblax", message, minute: 0, into: &two)
    let second = send("Zorblax", "Vous avez payé 2,35 € à Zorblax\nSolde EUR : 67,65 €", minute: 1, into: &two)
    check("one manual, two notifications: first held", added(first, two)?.isHeld == true)
    check("one manual, two notifications: second free", added(second, two)?.isHeld == false)

    var merged = two
    if let id = added(first, two)?.id { merged.settleDuplicate(id, same: true) }
    let third = send("Zorblax", "Vous avez payé 2,35 € à Zorblax\nSolde EUR : 65,30 €", minute: 2, into: &merged)
    check("merged entry does not match again", added(third, merged)?.isHeld == false)
}

// MARK: - 7. Learning

func learningChecks() {
    var data = AppData()
    let a = added(send("Zorblax", "Vous avez payé 3,00 € à Zorblax", minute: 0, into: &data), data)
    let b = added(send("Zorblax", "Vous avez payé 4,00 € à Zorblax", minute: 1, into: &data), data)
    let p = added(send("Zorblax", "Vous avez envoyé 5,00 € à Zorblax", minute: 2, into: &data), data)
    check("learning: three waiting", data.toReview.count == 3)
    if let id = a?.id { data.setCategory(Category.with(id: "food"), of: id) }
    let other = b.flatMap { data.transaction($0.id) }
    check("learning: other waiting payment sorted", other?.categoryID == "food" && other?.needsReview == false)
    let transfer = p.flatMap { data.transaction($0.id) }
    check("learning: person transfer untouched",
          transfer?.categoryID == Category.uncategorised.id && transfer?.needsReview == true)
    let future = added(send("Zorblax", "Vous avez payé 6,00 € à Zorblax", minute: 30, into: &data), data)
    check("learning: future payment sorted", future?.categoryID == "food" && future?.needsReview == false)
    let sent = added(send("Zorblax", "Vous avez envoyé 7,00 € à Zorblax", minute: 31, into: &data), data)
    check("learning: future transfer not sorted", sent?.categoryID == Category.uncategorised.id)

    var held = AppData()
    let first = added(send("Google", "Vous avez payé 2,35 € à Google", minute: 0, into: &held), held)
    let second = added(send("Google", "Vous avez payé 2,35 € à Google", minute: 1, into: &held), held)
    check("delete: duplicate starts held", second?.isHeld == true)
    if let id = first?.id { held.delete(id) }
    let released = second.flatMap { held.transaction($0.id) }
    check("delete: held duplicate released", released?.isHeld == false)
    check("delete: released one counts", spent(held) == 235)
}

// MARK: - 8. Shares

func shareChecks() {
    var data = AppData()
    let dinner = manual("Dinner", 9000, "food", share: 3000)
    data.save(dinner)
    check("share counts", spent(data) == 3000)
    for share in [9000, 12000] {
        var all = dinner
        all.share = share
        data.save(all)
        check("share \(share) is cleared", data.transaction(dinner.id)?.share == nil)
        check("share \(share): whole amount counts", spent(data) == 9000)
    }
}

// MARK: - 9. MonthSummary

func summaryChecks() {
    var data = AppData()
    data.save(manual("Pay", 200_000, "income", direction: .in, day: Day(2026, 5, 1)))
    data.save(manual("Market", 30_000, "groceries", day: Day(2026, 5, 3)))
    data.save(manual("Bistro", 20_000, "food", day: Day(2026, 5, 31)))
    data.save(manual("Livret", 40_000, "savings", day: Day(2026, 5, 4)))
    data.save(manual("Livret", 10_000, "savings", direction: .in, day: Day(2026, 5, 20)))
    data.save(manual("Outside", 999, "food", day: Day(2026, 6, 1)))
    let s = MonthSummary(may, in: data)
    check("summary: spent", s.spent == 50_000)
    check("summary: income", s.income == 200_000)
    check("summary: saved", s.saved == 150_000)
    check("summary: saved percent", s.savedPercent == 75)
    check("summary: moved to savings", s.movedToSavings == 30_000)
    check("summary: running length", s.running.count == 31)
    check("summary: running ends at spent", s.running.last == s.spent)
    check("summary: percents sum", s.categories.reduce(0) { $0 + $1.percent } == 100)

    for count in [3, 6, 7, 11] {
        var even = AppData()
        for category in Category.spending.prefix(count) {
            even.save(manual("Item", 1000, category.id))
        }
        let summary = MonthSummary(may, in: even)
        check("\(count) equal parts sum to 100", summary.categories.reduce(0) { $0 + $1.percent } == 100)
    }

    var refund = AppData()
    refund.save(manual("Market", 1000, "groceries"))
    refund.save(manual("Market", 3000, "groceries", direction: .in))
    refund.save(manual("Bistro", 500, "food"))
    let r = MonthSummary(may, in: refund)
    check("big refund: spent", r.spent == -1500)
    check("big refund: running ends at spent", r.running.last == r.spent)
    check("big refund: percents sum", r.categories.reduce(0) { $0 + $1.percent } == 100)
    check("no income: no saved percent", r.savedPercent == nil)

    var only = AppData()
    only.save(manual("Market", 3000, "groceries", direction: .in))
    check("refund alone does not crash", MonthSummary(may, in: only).spent == -3000)
}

// MARK: - 10. Store

@MainActor
func storeChecks() throws {
    let files = FileManager.default
    let root = files.temporaryDirectory.appendingPathComponent("corecheck-\(UUID().uuidString)")
    defer { try? files.removeItem(at: root) }
    func folder(_ name: String) throws -> URL {
        let url = root.appendingPathComponent(name)
        try files.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    let a = try folder("a")
    let first = Store(folder: a)
    let saved = first.change { data in
        data.save(manual("Bistro", 1234, "food", share: 600))
        send("Zorblax", "Vous avez payé 2,35 € (2,49 $US) à Zorblax\nSolde EUR : 77,77 €", minute: 0, into: &data)
        send("Info", "Nouveaux tarifs dès 3,99 €", minute: 1, into: &data)
        data.calendar.setStart(Day(2026, 5, 3), of: may)
    }
    check("store: saved", saved && first.problem == nil)
    let reopened = Store(folder: a)
    check("store: reopen without problem", reopened.problem == nil)
    check("store: same data", reopened.data == first.data && reopened.data.transactions.count == 2)

    let b = try folder("damaged")
    let junk = Data("{not json".utf8)
    try junk.write(to: b.appendingPathComponent("budget.json"))
    let damaged = Store(folder: b)
    check("damaged: problem set", damaged.problem != nil)
    let names: [String] = try files.contentsOfDirectory(atPath: b.path)
    let aside = names.first { $0.hasPrefix("budget-damaged-") }
    check("damaged: kept aside", aside != nil)
    let kept = aside.flatMap { try? Data(contentsOf: b.appendingPathComponent($0)) }
    check("damaged: bytes untouched", kept == junk)

    let c = try folder("newer")
    let newerFile = c.appendingPathComponent("budget.json")
    let future = Data("{\"version\": 99}".utf8)
    try future.write(to: newerFile)
    let newer = Store(folder: c)
    check("version 99: refused on open", newer.problem != nil)
    let changedNewer = newer.change { $0.save(manual("Bistro", 100, "food")) }
    check("version 99: change refused", !changedNewer)
    check("version 99: file unchanged", (try? Data(contentsOf: newerFile)) == future)

    let d = try folder("restore")
    let target = Store(folder: d)
    target.change { $0.save(manual("Old", 500, "food")) }
    let before = target.data
    let backup = try first.backupBytes()
    try target.restore(backup)
    check("restore: equal data", target.data == first.data)
    check("restore: equal after reopen", Store(folder: d).data == first.data)
    let keptBytes = try? Data(contentsOf: d.appendingPathComponent("budget-before-restore.json"))
    let keptData = keptBytes.flatMap { try? Store.decode($0) }
    check("restore: previous data kept", keptData == before)

    let dataFile = d.appendingPathComponent("budget.json")
    let bytesBefore = try Data(contentsOf: dataFile)
    let dataBefore = target.data
    var threw = false
    do { try target.restore(Data("{\"hello\": [1, 2, 3]}".utf8)) } catch { threw = true }
    check("random JSON: throws", threw)
    check("random JSON: data unchanged", target.data == dataBefore)
    check("random JSON: file unchanged", (try? Data(contentsOf: dataFile)) == bytesBefore)
}

dayChecks()
monthChecks()
moneyChecks()
captureChecks()
repeatChecks()
matchingChecks()
learningChecks()
shareChecks()
summaryChecks()
importChecks()
do {
    try MainActor.assumeIsolated { try storeChecks() }
} catch {
    check("store checks threw: \(error)", false)
}

print("\(total) checks")
print(bad == 0 ? "ALL PASS" : "\(bad) FAILED")
exit(bad == 0 ? 0 : 1)
