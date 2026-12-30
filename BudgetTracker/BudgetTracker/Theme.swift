import SwiftUI

enum Theme {
    static let accent = adaptive(light: 0x0A6A5B, dark: 0x35C2A7)
    static let onAccent = adaptive(light: 0xFFFFFF, dark: 0x04211C)
    static let soft = adaptive(light: 0xDFEFEB, dark: 0x16362F)
    static let warning = adaptive(light: 0xAD420A, dark: 0xFF9E5E)
    static let background = Color(.systemGroupedBackground)
    static let card = Color(.secondarySystemGroupedBackground)

    private static func adaptive(light: Int, dark: Int) -> Color {
        func color(_ hex: Int) -> UIColor {
            UIColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
        }
        return Color(UIColor { $0.userInterfaceStyle == .dark ? color(dark) : color(light) })
    }
}

extension Int {
    /// Euro cents as text, in the phone's own format.
    var euros: String { Money.decimal(self).formatted(.currency(code: "EUR")) }
    var wholeEuros: String { Money.decimal(self).formatted(.currency(code: "EUR").precision(.fractionLength(0))) }
}

extension ForeignAmount {
    var text: String { decimal.formatted(.currency(code: currency)) }
}

extension Day {
    var short: String { date.formatted(.dateTime.day().month(.abbreviated)) }
    var long: String {
        self == .today ? "Today" : self == Day.today.adding(days: -1) ? "Yesterday" : date.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
    }
}

extension BudgetMonth {
    var name: String { first.date.formatted(.dateTime.month(.wide)) }
    var fullName: String { year == Day.today.year ? name : first.date.formatted(.dateTime.month(.wide).year()) }
}

extension View {
    func card() -> some View { background(Theme.card, in: .rect(cornerRadius: 20)) }
}

struct CategoryIcon: View {
    let category: Category
    var body: some View {
        Image(systemName: category.symbol)
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(Theme.accent)
            .frame(width: 36, height: 36)
            .background(Theme.soft, in: .rect(cornerRadius: 11))
            .accessibilityHidden(true)
    }
}
