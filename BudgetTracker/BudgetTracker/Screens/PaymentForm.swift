import SwiftUI

/// Adds a payment, or changes one.
struct PaymentForm: View {
    enum Mode {
        case add
        case edit(Transaction)
        /// Fills in a notification the app could not read.
        case complete(SetAside, Transaction)
    }

    private enum Field { case amount, name, share }

    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let mode: Mode

    @State private var direction = Direction.out
    @State private var amount = ""
    @State private var dinars = false
    @State private var name = ""
    @State private var category = Category.uncategorised
    /// Once a person picks a category, typing the shop name no longer changes it.
    @State private var categoryPicked = false
    @State private var account = Account.cash
    @State private var date = Date()
    @State private var share = ""
    @State private var ready = false
    @State private var confirmDelete = false
    @FocusState private var focus: Field?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Direction", selection: $direction) {
                        Text("Money out").tag(Direction.out)
                        Text("Money in").tag(Direction.in)
                    }
                    .pickerStyle(.segmented)
                    HStack {
                        TextField("0", text: $amount)
                            .font(.system(size: 40, weight: .bold))
                            .keyboardType(.decimalPad)
                            .focused($focus, equals: .amount)
                            .accessibilityLabel("Amount")
                        if editing == nil {
                            Picker("Currency", selection: $dinars) {
                                Text("€").tag(false)
                                Text("DT").tag(true).accessibilityLabel("Tunisian dinars")
                            }
                            .pickerStyle(.segmented)
                            .fixedSize()
                        } else {
                            Text("€").font(.title2.bold()).foregroundStyle(.secondary)
                        }
                    }
                    if dinars { Text("\((cents ?? 0).euros) at \(store.data.dinarsPerEuro) DT for 1 €. You can change the rate in Settings.").font(.footnote).foregroundStyle(.secondary) }
                }
                Section {
                    TextField(direction == .out ? "Shop or person" : "From", text: $name)
                        .focused($focus, equals: .name)
                        .submitLabel(.done)
                    Picker("Category", selection: Binding(get: { category }, set: { category = $0; categoryPicked = true })) {
                        ForEach(categories) { Label($0.name, systemImage: $0.symbol).tag($0) }
                    }
                    .pickerStyle(.navigationLink)
                    Picker("Account", selection: $account) {
                        ForEach(Account.allCases) { Text($0.name).tag($0) }
                    }
                    DatePicker("Date", selection: $date, displayedComponents: .date)
                } footer: {
                    if let note = categoryNote { Text(note) }
                }
                if direction == .out, category.kind == .spending {
                    Section {
                        HStack {
                            Text("My share")
                            TextField("All of it", text: $share)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .focused($focus, equals: .share)
                            if !share.isEmpty { Text(dinars ? "DT" : "€").foregroundStyle(.secondary) }
                        }
                    } footer: {
                        Text(shareNote)
                    }
                }
                if let text = editing?.bankText {
                    Section("Notification") { Text(text).font(.footnote).foregroundStyle(.secondary).textSelection(.enabled) }
                }
                if case .edit = mode {
                    Button("Delete payment", role: .destructive) { confirmDelete = true }
                        .confirmationDialog("Delete this payment?", isPresented: $confirmDelete, titleVisibility: .visible) {
                            Button("Delete payment", role: .destructive) {
                                if let id = editing?.id, store.change({ $0.delete(id) }) { dismiss() }
                            }
                        }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save).disabled(!canSave) }
            }
            .onAppear(perform: fill)
            .onChange(of: direction) { if ready, !categories.contains(category) || !categoryPicked { suggest(reset: true) } }
            .onChange(of: name) { if ready, !categoryPicked { suggest(reset: false) } }
        }
    }

    // MARK: - Values

    private var editing: Transaction? {
        switch mode {
        case .add: nil
        case .edit(let t), .complete(_, let t): t
        }
    }

    private var title: String {
        switch mode {
        case .add: "Add a payment"
        case .edit: "Payment"
        case .complete: "Fill in the payment"
        }
    }

    private var categories: [Category] {
        let list = Category.choices(for: direction)
        // Keeps the current value selectable, or the picker would show nothing.
        return list.contains(category) ? list : [category] + list
    }

    private func toCents(_ text: String) -> Int? {
        guard let value = Money.typed(text) else { return nil }
        return dinars ? Money.euros(fromDinars: value, rate: store.data.dinarsPerEuro) : Money.cents(value)
    }

    private var cents: Int? { toCents(amount) }
    private var shareCents: Int? { share.isEmpty ? nil : toCents(share) }

    private var canSave: Bool {
        guard let cents, cents > 0 else { return false }
        return !sharing || share.isEmpty || shareCents != nil
    }

    private var sharing: Bool { direction == .out && category.kind == .spending }

    private var shareNote: String {
        if !share.isEmpty, shareCents == nil { return "This is not an amount." }
        if let mine = shareCents, let cents, mine < cents { return "Only \(mine.euros) counts as your spending." }
        return "If you shared this payment, type only your part."
    }

    private var categoryNote: String? {
        switch category.id {
        case Category.savings.id: direction == .out ? "Money moved to your Livret. It is not spending." : "Money taken back from your Livret. It is not income."
        case Category.withdrawal.id: "Cash in your wallet. Only the cash payments you add count as spending."
        case Category.transfer.id: "Between your own accounts. It is neither spending nor income."
        case Category.payback.id: "Settles a shared payment. It is neither spending nor income."
        case _ where direction == .in && category.kind == .spending: "A refund. It lowers your spending in this category."
        default: nil
        }
    }

    private func suggest(reset: Bool) {
        if direction == .in {
            if reset { category = .income }
        } else if let shop = Categoriser.shop(name, rules: store.data.rules) {
            category = shop
        } else if reset || !name.isEmpty {
            category = .uncategorised
        }
    }

    private func fill() {
        guard !ready else { return }
        if let t = editing {
            direction = t.direction
            amount = t.amount == 0 ? "" : text(t.amount)
            name = t.name
            category = t.category
            categoryPicked = true
            account = t.account
            date = t.day.date
            share = t.share.map(text) ?? ""
        } else {
            focus = .amount
        }
        // Changes made above must not count as the person's own.
        DispatchQueue.main.async { ready = true }
    }

    private func text(_ cents: Int) -> String {
        Money.decimal(cents).formatted(.number.grouping(.never).precision(.fractionLength(cents % 100 == 0 ? 0 : 2)))
    }

    private func save() {
        guard let cents, cents > 0 else { return }
        var t = editing ?? Transaction(day: .today, name: "", amount: 0, direction: .out, account: .cash,
                                       categoryID: category.id, source: .manual)
        let day = Day(date)
        if day != t.day { t.time = nil }
        if editing == nil {
            t.time = day == .today ? Date() : nil
            if dinars, let value = Money.typed(amount) { t.original = ForeignAmount(value, "TND") }
        }
        t.day = day
        t.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        t.amount = cents
        t.direction = direction
        t.account = account
        t.categoryID = category.id
        t.share = sharing ? shareCents : nil
        let saved = store.change {
            $0.save(t)
            if case .complete(let item, _) = mode { $0.removeSetAside(item.id) }
        }
        if saved { dismiss() }
    }
}
