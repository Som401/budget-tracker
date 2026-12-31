import Foundation

/// Turns a Revolut notification into a transaction, or sets it aside.
enum Capture {
    enum Result: Equatable { case added(UUID), setAside(SetAside.Reason) }

    /// Shortcuts sometimes runs an automation twice. The balance is part of the text, so two real
    /// payments differ; without a balance, an identical text is only suspicious.
    private static let repeatWindow: TimeInterval = 10 * 60

    @discardableResult
    static func add(_ received: ReceivedText, at now: Date, day: Day, to data: inout AppData) -> Result {
        let raw = received.combined
        let parsed = NotificationParser.parse(raw)
        let mark = fingerprint(raw)

        func setAside(_ reason: SetAside.Reason, cents: Int? = nil) -> Result {
            data.setAside.insert(SetAside(receivedAt: now, title: parsed.title,
                                          text: raw.isEmpty ? received.emptyReport : parsed.safeText,
                                          amount: cents, reason: reason, fingerprint: mark), at: 0)
            trimSetAside(&data)
            return .setAside(reason)
        }

        let recent = { (time: Date?) in time.map { abs(now.timeIntervalSince($0)) < repeatWindow } ?? false }
        let twin = raw.isEmpty ? nil : data.transactions.first { $0.fingerprint == mark && recent($0.time) }
        let hasBalance = parsed.safeText.contains("•••")
        if twin != nil && hasBalance { return setAside(.repeated) }
        if !raw.isEmpty, data.setAside.contains(where: { $0.reason != .repeated && $0.fingerprint == mark && recent($0.receivedAt) }) {
            return setAside(.repeated)
        }

        let direction: Direction
        switch parsed.direction {
        case .moneyIn: direction = .in
        case .moneyOut: direction = .out
        case .notCounted: return setAside(.notMoney)
        case .unknown: return setAside(.unclear, cents: euros(parsed)?.cents)
        }
        guard let money = euros(parsed), money.cents > 0 else { return setAside(.unclear) }

        let name = name(parsed)
        let choice = category(name: name, text: parsed.safeText, direction: direction, rules: data.rules)
        var new = Transaction(day: day, time: now, name: name, amount: money.cents, direction: direction,
                              account: .revolut, categoryID: choice.category.id, original: money.original,
                              source: .notification, needsReview: !choice.sure, bankText: parsed.safeText, fingerprint: mark)
        // The same payment may already have been typed by hand, or notified a moment ago.
        new.duplicateOf = twin?.id ?? data.transactions.first {
            $0.source == .manual && $0.account == .revolut && !$0.confirmed && !$0.isHeld
                && $0.direction == direction && $0.amount == money.cents && abs($0.day.days(until: day)) <= 1
                && !hasTwin($0.id, in: data)
        }?.id
        data.transactions.append(new)
        return .added(new.id)
    }

    /// A typed payment that already absorbed or matched one notification can't match a second.
    private static func hasTwin(_ id: UUID, in data: AppData) -> Bool {
        data.transactions.contains { $0.duplicateOf == id }
    }

    // MARK: - Reading

    /// Only the euro amount counts. A payment abroad shows both: "2,35 € (2,49 $US)" or "12,500 TND (3,70 €)".
    /// The other amount is only kept as a detail. Without any euro amount the answer is nil.
    static func euros(_ parsed: ParsedNotification) -> (cents: Int, original: ForeignAmount?)? {
        guard let amount = parsed.amount, let currency = parsed.currency else { return nil }
        guard currency == "EUR" else {
            return euroAmount(in: parsed.safeText).map { (Money.cents($0), ForeignAmount(amount, currency)) }
        }
        var other: ForeignAmount?
        if let range = parsed.safeText.range(of: #"\([^()]*\d[^()]*\)"#, options: .regularExpression) {
            let inside = NotificationParser.parse(String(parsed.safeText[range].dropFirst().dropLast()))
            if let a = inside.amount, let c = inside.currency, c != "EUR" { other = ForeignAmount(a, c) }
        }
        return (Money.cents(amount), other)
    }

    /// The first euro amount that is not a fee. The balance is already masked in this text.
    private static func euroAmount(in text: String) -> Decimal? {
        let number = #"(\d{1,3}(?:[ .,]\d{3})*(?:[.,]\d{1,2})?|\d+(?:[.,]\d{1,2})?)"#
        let pattern = "(?<![\\d.,])(?:€ ?\(number)(?![\\d.,]*\\d)|\(number) ?(?:€|EUR\\b))"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return nil }
        for m in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let all = Range(m.range, in: text), let r = Range(m.range(at: 1), in: text) ?? Range(m.range(at: 2), in: text) else { continue }
            let before = Categoriser.key(String(text[..<all.lowerBound].suffix(20)))
            if before.range(of: #"\b(?:frais|fees?|commission)(?: de| of)?$"#, options: .regularExpression) != nil { continue }
            return NotificationParser.decimal(String(text[r]), currency: "EUR")
        }
        return nil
    }

    private static func name(_ parsed: ParsedNotification) -> String {
        let generic = ["", "revolut", "paiement", "payment", "transfer", "transfert", "virement"]
        if !generic.contains(Categoriser.key(parsed.title)) { return parsed.title }
        let text = parsed.safeText.replacingOccurrences(of: "\n", with: " ")
        let pattern = #"(?:€|\)|\d) (?:à|chez|de|at|to|from|par) (.+?)(?= ?[.!]? ?(?:Solde|Balance|EUR balance)|[.!]?$)"#
        if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
           let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let r = Range(m.range(at: 1), in: text) { return String(text[r]) }
        return parsed.title.isEmpty ? "Revolut" : parsed.title
    }

    private static func category(name: String, text: String, direction: Direction,
                                 rules: [String: String]) -> (category: Category, sure: Bool) {
        let t = Categoriser.key(text)
        func says(_ pattern: String) -> Bool { t.range(of: "\\b(?:\(pattern))", options: .regularExpression) != nil }

        // Money sent to or received from a person can be anything, so it is always asked.
        let person = isPersonTransfer(text)
        let shop = person ? nil : Categoriser.shop(name, rules: rules)
        if direction == .out {
            if says("retire|withdrew|withdrawal|distributeur") { return (.withdrawal, true) }
            return shop.map { ($0, true) } ?? (.uncategorised, false)
        }
        if says("ajoute|added|recharge|top up") { return (.transfer, true) }
        // A shop refund lowers spending in the shop's category.
        if says("rembours|refund"), let shop, shop.kind == .spending { return (shop, true) }
        return (.unsortedIn, false)
    }

    static func isPersonTransfer(_ text: String) -> Bool {
        Categoriser.key(text).range(of: #"\b(?:envoye|sent|transfere|transferred|vire|virement|vir\b|transfer\b|vous a rembourse|paid you)"#, options: .regularExpression) != nil
    }

    /// Keeps everything unclear, and the latest 100 of the rest.
    private static func trimSetAside(_ data: inout AppData) {
        var kept = 0
        data.setAside.removeAll { item in
            if item.reason == .unclear { return false }
            kept += 1
            return kept > 100
        }
    }

    static func fingerprint(_ text: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100000001b3 }
        return String(hash, radix: 16)
    }
}
