import SwiftUI

struct ActivityFilter: Equatable {
    var account: Account?
    var category: Category?
    var text = ""

    func includes(_ t: Transaction) -> Bool {
        (account == nil || t.account == account) && (category == nil || t.category == category)
            && (text.isEmpty || t.name.localizedStandardContains(text) || t.category.name.localizedStandardContains(text))
    }
}

struct ActivityView: View {
    @EnvironmentObject private var store: Store
    @Binding var month: BudgetMonth
    @Binding var filter: ActivityFilter
    @State private var editing: Transaction?

    var body: some View {
        let summary = MonthSummary(month, in: store.data)
        let list = summary.transactions.filter(filter.includes).sorted(by: AppData.newestFirst)
        let days = Dictionary(grouping: list, by: \.day).sorted { $0.key > $1.key }
        NavigationStack {
            List {
                Section { filters }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                ForEach(days, id: \.key) { day, items in
                    Section {
                        ForEach(items) { t in
                            Button { editing = t } label: { TransactionRow(transaction: t) }.foregroundStyle(.primary)
                        }
                    } header: {
                        HStack {
                            Text(day.long)
                            Spacer()
                            let spent = items.reduce(0) { $0 + $1.spending }
                            if spent != 0 { Text(spent.euros).monospacedDigit() }
                        }
                        .textCase(nil)
                    }
                }
                if list.isEmpty {
                    ContentUnavailableView("No payments", systemImage: "tray",
                                           description: Text(filter == ActivityFilter() ? "Nothing in \(month.name) yet." : "Nothing matches in \(month.name)."))
                        .listRowBackground(Color.clear)
                }
            }
            .navigationTitle("Activity")
            .searchable(text: $filter.text, prompt: "Shop or category")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Previous month", systemImage: "chevron.left") { month = month.previous }
                    Text(month.fullName).font(.subheadline.weight(.semibold))
                    Button("Next month", systemImage: "chevron.right") { month = month.next }
                        .disabled(month >= store.data.calendar.month(containing: .today))
                }
            }
            .onAppear {
                #if DEBUG
                if Demo.screen == "edit" { editing = list.first { $0.share != nil } }
                #endif
            }
            .sheet(item: $editing) { PaymentForm(mode: .edit($0)) }
        }
    }

    private var filters: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                if let category = filter.category {
                    chip(category.name, on: true, symbol: "xmark") { filter.category = nil }
                }
                chip("All", on: filter.account == nil) { filter.account = nil }
                ForEach(Account.allCases) { account in
                    chip(account.name, on: filter.account == account) { filter.account = account }
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private func chip(_ name: String, on: Bool, symbol: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(name)
                if let symbol { Image(systemName: symbol).font(.caption.bold()) }
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 14)
            .frame(minHeight: 40)
            .foregroundStyle(on ? Theme.onAccent : Color.primary)
            .background(on ? Theme.accent : Theme.card, in: .capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct TransactionRow: View {
    let transaction: Transaction

    var body: some View {
        let t = transaction
        HStack(spacing: 12) {
            CategoryIcon(category: t.category)
            VStack(alignment: .leading, spacing: 2) {
                Text(t.name.isEmpty ? t.category.name : t.name).fontWeight(.medium).lineLimit(1)
                Text(detail).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text((t.direction == .in ? "+" : "") + (t.category.kind == .neutral ? t.amount : t.counted).euros)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(t.direction == .in ? Theme.accent : t.category.kind == .neutral ? .secondary : .primary)
                if t.category.kind != .neutral, t.counted != t.amount {
                    Text("of \(t.amount.euros)").font(.footnote).foregroundStyle(.secondary)
                }
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        let t = transaction
        var parts = [t.account.name]
        if let original = t.original { parts.append(original.text) }
        if t.isHeld { parts.append("maybe a duplicate") }
        else if t.needsReview { parts.append("to review") }
        else if t.category.kind == .neutral { parts.append("not spending") }
        else if t.share != nil { parts.append("my share") }
        return parts.joined(separator: ", ")
    }
}
