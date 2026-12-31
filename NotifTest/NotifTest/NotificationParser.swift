import Foundation

enum MoneyDirection: String, Codable {
    case moneyIn, moneyOut, notCounted, unknown
}

struct ParsedNotification: Equatable {
    var title: String
    var amount: Decimal?
    var currency: String?
    var direction: MoneyDirection
    /// The text to keep: balances and security codes are masked.
    var safeText: String
}

/// Reads French and English Revolut notification text.
/// Only the French card payment wording is known for certain; the rest is a best guess,
/// so anything not understood stays `.unknown` with its text visible.
enum NotificationParser {
    private static let number = #"(?:\d{1,3}(?:[ .,'’]\d{3})+(?:[.,]\d{1,2})?|\d+(?:[.,]\d{1,3})?)(?!\d)"#
    private static let currency = #"(?:€|\$ ?US|US ?\$|\$|£|¥|₺|(?:EUR|USD|GBP|TND|DT|CHF|CAD|MAD|DZD|SEK|NOK|DKK|ISK|PLN|CZK|HUF|RON|BGN|TRY|JPY|CNY|AED|SAR|QAR|EGP|AUD|NZD|SGD|HKD|THB|INR|BRL|MXN|ZAR|KRW)\b)"#

    static func parse(_ raw: String) -> ParsedNotification {
        let text = normalise(raw)
        let withoutBalance = maskBalance(text)
        let lines = withoutBalance.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let title = lines.count > 1 ? lines[0] : ""

        // Prefer the message itself; the title is only a fallback.
        let body = lines.count > 1 ? lines.dropFirst().joined(separator: " ") : withoutBalance
        let money = firstAmount(in: body) ?? firstAmount(in: title)

        guard let money else {
            return ParsedNotification(title: title, amount: nil, currency: nil,
                                      direction: .unknown, safeText: maskCodes(withoutBalance))
        }
        var direction = readDirection(lines.joined(separator: "\n"))
        if direction == .unknown, let sign = money.sign {
            direction = sign == "+" ? .moneyIn : .moneyOut
        }
        let mentionsCode = matches(#"\b(code|otp|3d secure|passcode)\b"#, fold(withoutBalance))
        return ParsedNotification(title: title, amount: money.value, currency: money.currency, direction: direction,
                                  safeText: mentionsCode ? maskCodes(withoutBalance) : withoutBalance)
    }

    // MARK: - Direction

    /// Counts money only when the words around the amount clearly say it moved.
    /// Alerts, offers and summaries are not counted. Anything else stays `.unknown`, so a real
    /// payment with new wording is visible instead of being lost.
    private static func readDirection(_ text: String) -> MoneyDirection {
        let t = fold(text).replacingOccurrences(of: "’", with: "'")
        let amount = "[+-]? ?(?:\(currency) ?\(number)|\(number) ?\(currency))"
        let of = "(?: (?:(?:la somme|un virement|un paiement|un remboursement) )?de| d'un montant de| a (?:payment|transfer|refund) of| of)? ?"
        let start = "(?:^|\\n)[^a-z0-9\\n]*"
        let you = "(?:you(?:'ve| have)? |\(start))"

        // Declined payments and money requests.
        if matches(#"\brefusee?\b|declined|echoue|\bfailed\b|rejetee?\b|vous demande|avez demande|\brequest(?:s|ed|ing)\b"#, t) {
            return .notCounted
        }
        // Spending summaries use the same verbs as payments: "Vous avez dépensé 300 € ce mois-ci".
        if matches(#"\b(?:ce mois|cette semaine|cette annee|le mois dernier|la semaine derniere|(?:de|sur) votre budget|(?:this|last) (?:month|week|year)|of your budget)\b"#, t) {
            return .notCounted
        }
        if matches("(?:avez recu|vous a (?:envoye|paye|vire|transfere|rembourse)|(?:avez ete|a ete) (?:rembourse|credite)e?|avez ajoute)\(of)\(amount)", t)
            || matches("(?:sent you|paid you|\(you)received|\(you)added|refunded(?: you)?|\(start)refund)\(of)\(amount)", t)
            || matches("\(amount) (?:recus? de|received from|(?:a|ont) ete (?:ajoute|credite|rembourse)e?s?\\b)", t) {
            return .moneyIn
        }
        if matches("(?:avez (?:paye|envoye|depense|retire|vire|transfere)|a ete debitee?)\(of)\(amount)", t)
            || matches("\(you)(?:paid|spent|sent|withdrew)\(of)\(amount)", t) {
            return .moneyOut
        }
        // Low balance alerts, invitations, rewards still to earn, offers.
        if matches(#"\binvite|parrain|\bgagne(?:z|r|rez)\b|\brecev(?:ez|oir|rez)\b|\bearn\b|\brefer\b|jusqu'a|\bup to\b|\boffres?\b|\boffer\b|\bbudget\b|en dessous|inferieur|\bmoins de\b|\bbelow\b|\blow balance\b|solde (?:est )?(?:faible|bas)|\bunder\b"#, t) {
            return .notCounted
        }
        return .unknown
    }

    // MARK: - Amount

    private static func firstAmount(in text: String) -> (value: Decimal, currency: String, sign: String?)? {
        let pattern = "(?<![\\w.,])([+-])? ?(?:(\(currency)) ?(\(number))|(\(number)) ?(\(currency)))"
        guard let g = groups(pattern, text) else { return nil }
        guard let digits = g[3] ?? g[4], let symbol = g[2] ?? g[5] else { return nil }
        let code = currencyCode(symbol)
        guard let value = decimal(digits, currency: code) else { return nil }
        return (value, code, g[1])
    }

    static func decimal(_ digits: String, currency: String) -> Decimal? {
        var s = digits.filter { !" '’".contains($0) }
        if let last = s.lastIndex(where: { $0 == "," || $0 == "." }) {
            let decimals = s.distance(from: last, to: s.endIndex) - 1
            let separators = s.filter { $0 == "," || $0 == "." }.count
            // Three digits after one separator means thousands, except for dinars (millimes).
            let isDecimal = decimals < 3 || (currency == "TND" && separators == 1)
            let whole = s[..<last].filter(\.isNumber)
            let rest = s[s.index(after: last)...]
            s = isDecimal ? "\(whole).\(rest)" : "\(whole)\(rest)"
        }
        return Decimal(string: s, locale: Locale(identifier: "en_US_POSIX"))
    }

    private static func currencyCode(_ symbol: String) -> String {
        if symbol.contains("$") { return "USD" }
        switch symbol {
        case "€": return "EUR"
        case "£": return "GBP"
        case "¥": return "JPY"
        case "₺": return "TRY"
        case "DT", "dt": return "TND"
        default: return symbol.uppercased()
        }
    }

    // MARK: - Privacy

    private static func maskBalance(_ text: String) -> String {
        let pattern = "((?:solde|balance)(?: [a-z]{3})?(?: disponible)? ?(?::|est de|is) ?)-?(?:\(currency) ?\(number)|\(number)(?: ?\(currency))?)"
        return replace(pattern, in: text, with: "$1•••")
    }

    /// Hides any run of 4 to 8 digits, also when split as "123 456" or "123-456".
    private static func maskCodes(_ text: String) -> String {
        replace(#"(?<![\d.,])(?:\d{3}[ -]\d{3}|\d{4,8})(?![\d.,]*\d)(?! ?[€$£])"#, in: text, with: "••••")
    }

    // MARK: - Text helpers

    private static func normalise(_ s: String) -> String {
        var out = s.precomposedStringWithCanonicalMapping
        for space in ["\u{00A0}", "\u{202F}", "\u{2009}"] { out = out.replacingOccurrences(of: space, with: " ") }
        for mark in ["\u{200E}", "\u{200F}", "\u{2068}", "\u{2069}"] { out = out.replacingOccurrences(of: mark, with: "") }
        return out.replacingOccurrences(of: "\u{2212}", with: "-").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func fold(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
    }

    private static func matches(_ pattern: String, _ text: String) -> Bool { groups(pattern, text) != nil }

    private static func groups(_ pattern: String, _ text: String) -> [String?]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<m.numberOfRanges).map { i in Range(m.range(at: i), in: text).map { String(text[$0]) } }
    }

    private static func replace(_ pattern: String, in text: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return text }
        return regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: template)
    }
}
