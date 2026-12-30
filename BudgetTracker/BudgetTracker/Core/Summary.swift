import Foundation

struct CategoryTotal: Identifiable, Equatable {
    let category: Category
    let amount: Int
    /// Whole percentages that add up to 100.
    let percent: Int
    /// Exact share of spending, 0 to 1, for the bar.
    let fraction: Double
    var id: String { category.id }
}

struct MonthSummary {
    let month: BudgetMonth
    let start: Day, end: Day
    let transactions: [Transaction]
    let spent: Int, income: Int
    let movedToSavings: Int
    let categories: [CategoryTotal]
    /// Spending added up day by day, from the first day to the last.
    let running: [Int]

    var saved: Int { income - spent }
    var savedPercent: Int? { income > 0 ? Int((Double(saved) / Double(income) * 100).rounded()) : nil }

    init(_ month: BudgetMonth, in data: AppData) {
        self.month = month
        let start = data.calendar.start(of: month), end = data.calendar.end(of: month)
        self.start = start
        self.end = end
        let list = data.transactions.filter { $0.day >= start && $0.day <= end }
        transactions = list
        spent = list.reduce(0) { $0 + $1.spending }
        income = list.reduce(0) { $0 + $1.income }
        movedToSavings = list.reduce(0) { $0 + $1.saved }

        var sums: [Category: Int] = [:], daily = [Int](repeating: 0, count: start.days(until: end) + 1)
        for t in list where t.spending != 0 {
            sums[t.category, default: 0] += t.spending
            daily[start.days(until: t.day)] += t.spending
        }
        categories = Self.rank(sums)
        var total = 0
        running = daily.map { total += $0; return total }
    }

    /// Largest first. The rounding remainder goes to the categories closest to the next percent.
    static func rank(_ sums: [Category: Int]) -> [CategoryTotal] {
        let used = sums.filter { $0.value != 0 }.sorted { ($1.value, $0.key.name) < ($0.value, $1.key.name) }
        let whole = used.reduce(0) { $0 + max($1.value, 0) }
        guard whole > 0 else { return used.map { CategoryTotal(category: $0.key, amount: $0.value, percent: 0, fraction: 0) } }
        let parts = used.map { max($0.value, 0) * 100 }
        var percents = parts.map { $0 / whole }
        let left = 100 - percents.reduce(0, +)
        for i in parts.indices.sorted(by: { (parts[$1] % whole, $0) < (parts[$0] % whole, $1) }).prefix(left) { percents[i] += 1 }
        return used.indices.map {
            CategoryTotal(category: used[$0].key, amount: used[$0].value, percent: percents[$0],
                          fraction: Double(parts[$0]) / Double(whole) / 100)
        }
    }
}
