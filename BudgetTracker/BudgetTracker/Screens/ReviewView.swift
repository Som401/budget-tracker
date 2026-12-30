import SwiftUI

/// Only what the app could not settle by itself.
struct ReviewView: View {
    @EnvironmentObject private var store: Store
    @State private var editing: Transaction?
    @State private var completing: SetAside?

    var body: some View {
        List {
            ForEach(store.data.toReview) { t in
                Section {
                    Button { editing = t } label: { TransactionRow(transaction: t) }.foregroundStyle(.primary)
                    if t.isHeld { duplicate(t) } else if t.direction == .in { received(t) } else { category(t) }
                } header: {
                    Text(question(t)).font(.headline).foregroundStyle(.primary).textCase(nil)
                } footer: {
                    Text(hint(t))
                }
            }
            ForEach(store.data.unclear) { item in
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        if !item.title.isEmpty { Text(item.title).fontWeight(.medium) }
                        Text(item.text).font(.footnote).foregroundStyle(.secondary).textSelection(.enabled)
                        Text(item.receivedAt.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                    }
                    Button("Yes, add it") { completing = item }
                    Button("No, ignore it") { store.change { $0.dismiss(item.id) } }
                } header: {
                    Text("Is this a payment?").font(.headline).foregroundStyle(.primary).textCase(nil)
                } footer: {
                    Text("The app could not read this notification, so it is not counted.")
                }
            }
            if store.data.reviewCount == 0 {
                ContentUnavailableView("Nothing left to review", systemImage: "checkmark.circle",
                                       description: Text("Every payment has a category."))
                    .listRowBackground(Color.clear)
            }
        }
        .navigationTitle("Review")
        .sheet(item: $editing) { PaymentForm(mode: .edit($0)) }
        .sheet(item: $completing) { PaymentForm(mode: .complete($0, store.data.draft(from: $0))) }
    }

    private func question(_ t: Transaction) -> String {
        t.isHeld ? "Is this the same payment?" : t.direction == .in ? "What is this money?" : "Which category?"
    }

    private func hint(_ t: Transaction) -> String {
        if t.isHeld { return "It is counted once until you answer." }
        if t.direction == .in { return "It is not counted until you answer. Payback is money someone owed you for a shared payment." }
        if t.bankText.map(Capture.isPersonTransfer) ?? false { return "It counts as uncategorised spending for now." }
        return "It counts as uncategorised spending for now. The app remembers your choice for this shop."
    }

    @ViewBuilder
    private func duplicate(_ t: Transaction) -> some View {
        if let other = t.duplicateOf.flatMap(store.data.transaction) {
            TransactionRow(transaction: other)
        }
        Button("Same payment") { store.change { $0.settleDuplicate(t.id, same: true) } }
        Button("Keep both") { store.change { $0.settleDuplicate(t.id, same: false) } }
    }

    @ViewBuilder
    private func received(_ t: Transaction) -> some View {
        answer(t, "Income", .income)
        answer(t, "Payback, leave it out", .payback)
        answer(t, "From my own account", .transfer)
    }

    private func answer(_ t: Transaction, _ label: String, _ category: Category) -> some View {
        Button(label) { store.change { $0.setCategory(category, of: t.id) } }
    }

    private func category(_ t: Transaction) -> some View {
        Menu {
            ForEach(Category.choices(for: .out)) { choice in
                Button(choice.name, systemImage: choice.symbol) { store.change { $0.setCategory(choice, of: t.id) } }
            }
        } label: {
            Label("Choose a category", systemImage: "tag")
        }
    }
}
