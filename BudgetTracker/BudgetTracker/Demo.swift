#if DEBUG
import Foundation

/// Invented payments for screenshots. Used only when the app is started with "-demo", in a separate folder.
@MainActor
enum Demo {
    static var on: Bool { ProcessInfo.processInfo.arguments.contains("-demo") }
    static var screen: String { UserDefaults.standard.string(forKey: "screen") ?? "" }

    static func store() -> Store? {
        guard on else { return nil }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("demo-\(UUID().uuidString)")
        let store = Store(folder: folder)
        store.change { fill(&$0) }
        return store
    }

    static func open(tab: inout RootView.Tab, adding: inout Bool) {
        if screen == "activity" || screen == "edit" { tab = .activity }
        if screen == "add" { adding = true }
    }

    private static func fill(_ data: inout AppData) {
        let month = data.calendar.month(containing: .today)
        for (m, scale) in [(month.previous, 110), (month, 100)] {
            let start = data.calendar.start(of: m)
            func add(_ offset: Int, _ name: String, _ euros: Int, _ category: String, _ account: Account = .revolut,
                     _ direction: Direction = .out, share: Int? = nil) {
                let day = start.adding(days: offset)
                guard day <= .today else { return }
                data.save(Transaction(day: day, name: name, amount: euros * scale, direction: direction, account: account,
                                      categoryID: category, share: share.map { $0 * scale }, source: .manual))
            }
            add(0, "Rent", 620, "housing", .sg)
            add(0, "Salary", 2300, "income", .sg, .in)
            add(1, "Carrefour", 90, "groceries", share: 30)
            add(2, "Livret", 300, "savings", .sg)
            add(3, "ATM", 60, "withdrawal")
            add(4, "Cafe des Arts", 14, "food", .cash)
            add(6, "Lidl", 42, "groceries")
            add(9, "SNCF", 58, "travel")
            add(12, "Free Mobile", 20, "bills", .sg)
            add(15, "Decathlon", 55, "shopping")
            add(19, "Netflix", 14, "subs")
            add(23, "Restaurant Le Port", 37, "food")
        }
        let now = Date(), texts = [
            ("Google", "⚒️ Vous avez payé 2,35 € (2,49 $US) à Google\nSolde EUR : 100,00 €"),
            ("Sample Shop", "Vous avez payé 18,20 € à Sample Shop\nSolde EUR : 81,80 €"),
            ("Alex", "Alex vous a envoyé 10,00 €"),
            ("Revolut", "Nouveau mouvement de 4,00 €"),
            ("Budget", "Il vous reste moins de 30 € sur votre budget"),
        ]
        for (title, message) in texts {
            Capture.add(ReceivedText(title: title, message: message), at: now, day: .today, to: &data)
        }
    }
}
#endif
