import Foundation

struct StatementLine: Equatable {
    var day: Day
    var name: String
    var amount: Int
    var direction: Direction
    /// The bank's own words, kept with the payment.
    var bankText: String
}

/// A bank statement after reading, before anything is saved.
struct Statement: Equatable {
    var account: Account
    var lines: [StatementLine] = []
    /// Lines with an amount that are not used, each with the reason. Shown before saving.
    var leftOut: [String] = []
}

enum StatementError: LocalizedError, Equatable {
    case unknownLayout, empty

    var errorDescription: String? {
        switch self {
        case .unknownLayout: "The app doesn't know this statement's layout yet. Nothing was changed."
        case .empty: "No payments were found in this file. Nothing was changed."
        }
    }
}

/// Reads the spreadsheet (CSV) exports of Revolut and SG.
/// Columns are found by their titles, so their order and the language don't matter.
enum StatementReader {
    static func read(csv bytes: Data) throws -> Statement { try read(rows: rows(in: text(bytes))) }

    static func read(rows: [[String]]) throws -> Statement {
        for (i, row) in rows.prefix(30).enumerated() {
            guard let columns = Columns(row) else { continue }
            let statement = lines(rows.dropFirst(i + 1), columns)
            if statement.lines.isEmpty && statement.leftOut.isEmpty { throw StatementError.empty }
            return statement
        }
        throw StatementError.unknownLayout
    }

    // MARK: - Columns

    private struct Columns {
        var day: Int, name: Int
        var detail, amount, debit, credit, fee, currency, state, type, product: Int?
        var isRevolut: Bool { state != nil && type != nil }

        init?(_ titles: [String]) {
            let keys = titles.map(Categoriser.key)
            func find(_ names: String...) -> Int? { names.lazy.compactMap { keys.firstIndex(of: $0) }.first }
            detail = find("detail de l ecriture", "detail")
            guard let day = find("started date", "date de debut", "date de l operation", "date operation", "date", "completed date", "date de fin", "date de comptabilisation"),
                  let name = find("description", "libelle", "libelle de l operation") ?? detail else { return nil }
            self.day = day
            self.name = name
            amount = find("amount", "montant", "montant de l operation")
            debit = find("debit")
            credit = find("credit")
            guard amount != nil || (debit != nil && credit != nil) else { return nil }
            fee = find("fee", "frais")
            currency = find("currency", "devise")
            state = find("state", "etat", "statut")
            type = find("type")
            product = find("product", "produit")
        }
    }

    private static func lines(_ rows: ArraySlice<[String]>, _ c: Columns) -> Statement {
        var out = Statement(account: c.isRevolut ? .revolut : .sg)
        for row in rows {
            func cell(_ i: Int?) -> String { i.flatMap { $0 < row.count ? row[$0].trimmingCharacters(in: .whitespacesAndNewlines) : nil } ?? "" }
            if row.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) { continue }
            let title = cell(c.name), shown = [cell(c.day), title, cell(c.amount ?? c.debit)].filter { !$0.isEmpty }.joined(separator: ", ")
            func leaveOut(_ why: String) { out.leftOut.append("\(shown): \(why)") }

            guard let day = day(cell(c.day)) else { leaveOut("the date could not be read"); continue }
            var cents: Int?
            if c.amount != nil { cents = signedCents(cell(c.amount)) } else {
                let debit = signedCents(cell(c.debit)), credit = signedCents(cell(c.credit))
                if debit != nil || credit != nil { cents = abs(credit ?? 0) - abs(debit ?? 0) }
            }
            guard let cents else { leaveOut("the amount could not be read"); continue }

            let currency = cell(c.currency).uppercased()
            if !["", "EUR", "€", "EURO", "EUROS"].contains(currency) { leaveOut("not in euros"); continue }
            let state = Categoriser.key(cell(c.state))
            if !state.isEmpty, !state.hasPrefix("complete"), !state.hasPrefix("termine") { leaveOut("not completed"); continue }
            let product = Categoriser.key(cell(c.product))
            if !product.isEmpty, !["current", "courant", "compte courant", "actuel"].contains(product) { leaveOut("not on the current account"); continue }

            let detail = cell(c.detail), words = [cell(c.type), title, detail == title ? "" : detail].filter { !$0.isEmpty }.joined(separator: " · ")
            let isSG = out.account == .sg
            if cents != 0 {
                out.lines.append(StatementLine(day: isSG ? cardDay(detail + " " + title, near: day) : day,
                                               name: isSG ? sgName(detail.isEmpty ? title : detail) : title,
                                               amount: abs(cents), direction: cents < 0 ? .out : .in, bankText: words))
            }
            if let fee = signedCents(cell(c.fee)), fee != 0 {
                // Revolut takes the fee on top of the amount.
                out.lines.append(StatementLine(day: day, name: "Fee, \(title)", amount: abs(fee), direction: .out, bankText: "Bank fee · \(words)"))
            }
        }
        return out
    }

    // MARK: - SG wording

    /// "CARTE X1234 05/11 CARREFOUR": the real purchase day is in the text, a few days before the booking.
    private static func cardDay(_ text: String, near booked: Day) -> Day {
        guard let g = groups(#"\bCARTE X?\d{4} (\d{2})/(\d{2})\b"#, text), let d = Int(g[0]), let m = Int(g[1]),
              (1...12).contains(m), (1...31).contains(d) else { return booked }
        let day = Day(m > booked.month ? booked.year - 1 : booked.year, m, d)
        return (0...45).contains(day.days(until: booked)) ? day : booked
    }

    private static func sgName(_ text: String) -> String {
        let flat = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if let g = groups(#"\bCARTE X?\d{4} \d{2}/\d{2} (?:RETRAIT DAB )?(.+)$"#, flat) { return g[0] }
        if let g = groups(#"^(?:VIR|VIREMENT)\b.*?\b(?:POUR|DE): ?(.+?)(?= (?:\d{2} \d{2} |REF|MOTIF|DATE|ID|CHEZ|BQ)\b.*$|$)"#, flat) { return g[0] }
        if let g = groups(#"^PRELEVEMENT\b.*?\bDE: ?(.+?)(?= (?:ID|MOTIF|REF|MANDAT)\b.*$|$)"#, flat) { return g[0] }
        return flat
    }

    private static func groups(_ pattern: String, _ text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<m.numberOfRanges).map { i in Range(m.range(at: i), in: text).map { String(text[$0]) } ?? "" }
    }

    // MARK: - Values

    /// "2026-11-05 14:32:10", "05/11/2026" or "05.11.26".
    static func day(_ text: String) -> Day? {
        let first = text.split(whereSeparator: { $0 == " " || $0 == "T" }).first.map(String.init) ?? ""
        let p = first.split(whereSeparator: { "-/.".contains($0) }).map(String.init)
        let n = p.compactMap { Int($0) }
        guard p.count == 3, n.count == 3 else { return nil }
        let (y, m, d) = p[0].count == 4 ? (n[0], n[1], n[2]) : (n[2] < 100 ? 2000 + n[2] : n[2], n[1], n[0])
        guard (2000...2100).contains(y), (1...12).contains(m), (1...31).contains(d) else { return nil }
        let day = Day(y, m, d)
        return day.day == d ? day : nil
    }

    static func signedCents(_ text: String) -> Int? {
        var s = text.replacingOccurrences(of: "\u{2212}", with: "-")
        s = s.filter { !$0.isWhitespace && $0 != "€" && $0 != "'" && $0 != "’" }
        if s.uppercased().hasSuffix("EUR") { s = String(s.dropLast(3)) }
        var negative = false
        if let sign = s.first, "+-".contains(sign) { negative = sign == "-"; s.removeFirst() }
        guard let first = s.first, let last = s.last, "0123456789".contains(first), "0123456789".contains(last),
              s.allSatisfy({ "0123456789.,".contains($0) }),
              let value = NotificationParser.decimal(s, currency: "EUR") else { return nil }
        return Money.cents(value) * (negative ? -1 : 1)
    }

    // MARK: - File

    static func text(_ bytes: Data) -> String {
        let text = String(data: bytes, encoding: .utf8) ?? String(data: bytes, encoding: .windowsCP1252) ?? ""
        return text.replacingOccurrences(of: "\u{FEFF}", with: "")
            .replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    }

    static func rows(in text: String) -> [[String]] {
        let sample = text.split(separator: "\n").prefix(30).joined(separator: "\n")
        let separator: Character = [";", ",", "\t"].max { a, b in
            sample.filter { $0 == a }.count < sample.filter { $0 == b }.count
        }!
        var rows: [[String]] = [], row: [String] = [], cell = "", quoted = false, justClosed = false
        for c in text {
            if quoted {
                if c == "\"" { quoted = false; justClosed = true } else { cell.append(c) }
                continue
            }
            if c == "\"" {
                if justClosed { cell.append(c) }  // "" inside quotes is one quote
                quoted = true
            } else if c == separator || c == "\n" {
                row.append(cell)
                cell = ""
                if c == "\n" { rows.append(row); row = [] }
            } else { cell.append(c) }
            justClosed = false
        }
        if !cell.isEmpty || !row.isEmpty { row.append(cell); rows.append(row) }
        // SG writes some cells as ="0001234" so that spreadsheets keep the zeros.
        return rows.map { $0.map { $0.hasPrefix("=") ? String($0.dropFirst()) : $0 } }
    }
}
