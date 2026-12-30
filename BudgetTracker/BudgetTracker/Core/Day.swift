import Foundation

/// A calendar day without a time zone, so a payment stays on its day when the phone changes country.
struct Day: Hashable, Comparable {
    let year: Int, month: Int, day: Int

    private static let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c
    }()

    /// Out-of-range days are clamped to the month: 31 February becomes the 28th or 29th.
    init(_ year: Int, _ month: Int, _ day: Int) {
        let index = year * 12 + month - 1
        let y = index / 12, m = index % 12 + 1
        let first = Self.calendar.date(from: DateComponents(year: y, month: m, day: 1))!
        let length = Self.calendar.range(of: .day, in: .month, for: first)!.count
        self.year = y
        self.month = m
        self.day = min(max(day, 1), length)
    }

    init(_ date: Date, calendar: Calendar = .current) {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = calendar.timeZone
        let c = gregorian.dateComponents([.year, .month, .day], from: date)
        self.init(c.year!, c.month!, c.day!)
    }

    static var today: Day { Day(Date()) }

    private var utc: Date { Self.calendar.date(from: DateComponents(year: year, month: month, day: day))! }

    func adding(days: Int) -> Day {
        let c = Self.calendar.dateComponents([.year, .month, .day], from: Self.calendar.date(byAdding: .day, value: days, to: utc)!)
        return Day(c.year!, c.month!, c.day!)
    }

    func days(until other: Day) -> Int {
        Self.calendar.dateComponents([.day], from: utc, to: other.utc).day!
    }

    /// Noon on that day in the phone's own time zone, for date pickers and formatting.
    var date: Date {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    static func < (a: Day, b: Day) -> Bool { (a.year, a.month, a.day) < (b.year, b.month, b.day) }
}

extension Day: Codable, CustomStringConvertible {
    var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

    init?(_ text: String) {
        let p = text.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]), (1...31).contains(p[2]) else { return nil }
        self.init(p[0], p[1], p[2])
    }

    init(from decoder: Decoder) throws {
        let box = try decoder.singleValueContainer()
        guard let day = Day(try box.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: box, debugDescription: "Not a day")
        }
        self = day
    }

    func encode(to encoder: Encoder) throws {
        var box = encoder.singleValueContainer()
        try box.encode(description)
    }
}

/// A budget month, named after the calendar month it mostly covers.
struct BudgetMonth: Hashable, Comparable {
    let index: Int

    init(index: Int) { self.index = index }
    init(year: Int, month: Int) { index = year * 12 + month - 1 }

    var year: Int { index / 12 }
    var month: Int { index % 12 + 1 }
    var first: Day { Day(year, month, 1) }
    var previous: BudgetMonth { BudgetMonth(index: index - 1) }
    var next: BudgetMonth { BudgetMonth(index: index + 1) }
    var key: String { String(format: "%04d-%02d", year, month) }

    static func < (a: BudgetMonth, b: BudgetMonth) -> Bool { a.index < b.index }
}

/// When budget months start: a usual day, plus changes for single months.
struct MonthCalendar: Codable, Equatable {
    /// 1 to 28. From the 15th on, the month starts in the calendar month before: 28 means December starts on 28 November.
    var usualDay = 1
    /// Start dates changed for one month, by "2026-12".
    var changed: [String: Day] = [:]

    /// How far a start may move from the 1st. Two neighbouring months can then never cross.
    static let reach = 13

    func start(of m: BudgetMonth) -> Day {
        if let day = changed[m.key] { return day }
        let d = min(max(usualDay, 1), 28)
        return d < 15 ? Day(m.year, m.month, d) : Day(m.previous.year, m.previous.month, d)
    }

    func end(of m: BudgetMonth) -> Day { start(of: m.next).adding(days: -1) }

    func month(containing day: Day) -> BudgetMonth {
        let guess = BudgetMonth(year: day.year, month: day.month)
        if day < start(of: guess) { return guess.previous }
        if day >= start(of: guess.next) { return guess.next }
        return guess
    }

    mutating func setStart(_ day: Day, of m: BudgetMonth) {
        changed[m.key] = nil
        guard day != start(of: m) else { return }
        let offset = min(max(m.first.days(until: day), -Self.reach), Self.reach)
        changed[m.key] = m.first.adding(days: offset)
    }
}
