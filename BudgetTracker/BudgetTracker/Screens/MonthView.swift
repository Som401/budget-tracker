import Charts
import SwiftUI

struct MonthView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var backup: Backup
    @Binding var month: BudgetMonth
    let openCategory: (Category) -> Void

    @State private var picked: Int?
    @State private var showDates = false
    @State private var showSettings = false
    @State private var showReview = false
    @State private var showImport = false

    var body: some View {
        let summary = MonthSummary(month, in: store.data)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header(summary)
                    chart(summary)
                    totals(summary)
                    notices
                    categories(summary)
                    if let cash = store.data.cashLeft {
                        HStack {
                            Text("Cash left from withdrawals")
                            Spacer()
                            Text(cash.euros).fontWeight(.semibold).monospacedDigit()
                        }
                        .padding(16)
                        .card()
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .defaultScrollAnchor(startAnchor)
            .background(Theme.background)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Import a statement", systemImage: "square.and.arrow.down") { showImport = true }
                    Button("Settings", systemImage: "gearshape") { showSettings = true }
                }
            }
            .navigationTitle(month.fullName)
            .navigationDestination(isPresented: $showReview) { ReviewView() }
            .sheet(isPresented: $showDates) { DatesView(month: month) }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $showImport) {
                ImportView { month = store.data.calendar.month(containing: $0) }
            }
            .onAppear {
                #if DEBUG
                if Demo.screen == "settings" { showSettings = true }
                if Demo.screen == "import" { showImport = true }
                if Demo.screen == "review" { showReview = true }
                #endif
            }
        }
    }

    private var startAnchor: UnitPoint {
        #if DEBUG
        if Demo.screen == "categories" { return .bottom }
        #endif
        return .top
    }

    // MARK: - Total

    /// The last day with something to show: today in the current month, otherwise the month's end.
    private func lastIndex(_ s: MonthSummary) -> Int {
        max(0, min(s.running.count - 1, s.start.days(until: .today)))
    }

    private func header(_ s: MonthSummary) -> some View {
        let last = lastIndex(s)
        let index = min(picked ?? last, last)
        let current = Day.today >= s.start && Day.today <= s.end
        return VStack(alignment: .leading, spacing: 4) {
            Button { showDates = true } label: {
                HStack(spacing: 5) {
                    Text("\(s.start.short) to \(s.end.short)")
                    Image(systemName: "chevron.down").font(.caption.weight(.bold))
                }
                .foregroundStyle(Color.secondary)
                .frame(minHeight: 44)
            }
            .accessibilityHint("Changes when this budget month starts")
            Text(picked != nil ? "Spent by \(s.start.adding(days: index).short)" : current ? "Spent so far" : "Spent")
                .foregroundStyle(.secondary)
            HStack {
                Text((picked == nil ? s.spent : s.running[index]).euros)
                    .font(.system(size: 46, weight: .bold))
                    .monospacedDigit()
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Spacer()
                arrow("chevron.left", "Previous month") { month = month.previous }
                let isLatest = month >= store.data.calendar.month(containing: .today)
                arrow("chevron.right", "Next month") { month = month.next }
                    .disabled(isLatest)
                    .opacity(isLatest ? 0.35 : 1)
            }
            if let note = comparison(s, index: index, current: current) {
                Text(note).foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
    }

    private func arrow(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button {
            picked = nil
            action()
        } label: {
            Image(systemName: symbol).fontWeight(.semibold).frame(width: 44, height: 44).background(Theme.card, in: .circle)
        }
        .foregroundStyle(.primary)
        .accessibilityLabel(label)
    }

    private func comparison(_ s: MonthSummary, index: Int, current: Bool) -> String? {
        let before = MonthSummary(month.previous, in: store.data)
        guard before.transactions.contains(where: { $0.spending != 0 }) else { return nil }
        let partial = current || picked != nil
        let then = partial ? before.running[min(index, before.running.count - 1)] : before.spent
        let gap = (partial ? s.running[index] : s.spent) - then
        let point = partial ? " at this point" : ""
        if gap == 0 { return "Same as \(month.previous.name)\(point)" }
        return "\(abs(gap).wholeEuros) \(gap < 0 ? "less" : "more") than \(month.previous.name)\(point)"
    }

    // MARK: - Chart

    @ViewBuilder
    private func chart(_ s: MonthSummary) -> some View {
        let before = MonthSummary(month.previous, in: store.data)
        let hasBefore = before.running.contains { $0 != 0 }
        if s.running.contains(where: { $0 != 0 }) || hasBefore {
            let last = lastIndex(s), index = min(picked ?? last, last)
            VStack(alignment: .leading, spacing: 8) {
                Chart {
                    if hasBefore {
                        ForEach(Array(before.running.prefix(s.running.count).enumerated()), id: \.offset) { day, value in
                            LineMark(x: .value("Day", day), y: .value("Spent", Double(value) / 100), series: .value("Month", "before"))
                                .foregroundStyle(Color.secondary.opacity(0.5))
                        }
                    }
                    ForEach(Array(s.running.prefix(last + 1).enumerated()), id: \.offset) { day, value in
                        AreaMark(x: .value("Day", day), y: .value("Spent", Double(value) / 100))
                            .foregroundStyle(Theme.accent.opacity(0.1))
                        LineMark(x: .value("Day", day), y: .value("Spent", Double(value) / 100), series: .value("Month", "now"))
                            .foregroundStyle(Theme.accent)
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    }
                    if picked != nil { RuleMark(x: .value("Day", index)).foregroundStyle(Color.secondary.opacity(0.5)) }
                    PointMark(x: .value("Day", index), y: .value("Spent", Double(s.running[index]) / 100))
                        .foregroundStyle(Theme.accent)
                        .symbolSize(90)
                }
                .chartXScale(domain: 0...max(1, s.running.count - 1))
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .chartXSelection(value: Binding(get: { picked }, set: { picked = $0.map { min(max($0, 0), last) } }))
                .frame(height: 96)
                .accessibilityLabel("Spending added up through \(month.name): \(s.spent.euros)")
                HStack(spacing: 14) {
                    legend(month.name, Theme.accent)
                    if hasBefore { legend(month.previous.name, Color.secondary.opacity(0.5)) }
                    Spacer()
                    Text("Slide to see any day")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        }
    }

    private func legend(_ name: String, _ color: Color) -> some View {
        HStack(spacing: 6) {
            Capsule().fill(color).frame(width: 14, height: 3)
            Text(name)
        }
    }

    // MARK: - Cards

    private func totals(_ s: MonthSummary) -> some View {
        HStack(spacing: 12) {
            box("Income", s.income.euros)
            box(s.savedPercent.map { "Saved, \($0)%" } ?? "Saved", s.income == 0 ? "–" : s.saved.euros)
        }
    }

    private func box(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            Text(value).font(.title3.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .card()
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var notices: some View {
        let count = store.data.reviewCount
        if count > 0 {
            Button { showReview = true } label: {
                HStack {
                    Text("Payments to review").fontWeight(.semibold)
                    Spacer()
                    Text("\(count)")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, 8)
                        .frame(minWidth: 24, minHeight: 24)
                        .background(Theme.accent, in: .capsule)
                    Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(.secondary)
                }
                .padding(16)
                .card()
            }
            .foregroundStyle(.primary)
        }
        if !store.data.transactions.isEmpty, backup.isLate || backup.problem != nil {
            Button { showSettings = true } label: {
                Label(backup.folderName == nil ? "Choose where to keep your backup" : "Your last backup is not up to date",
                      systemImage: "exclamationmark.triangle")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.warning)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .card()
            }
        }
    }

    private func categories(_ s: MonthSummary) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Where it went").font(.title2.bold())
            if s.categories.isEmpty {
                Text("No spending in \(month.name) yet. Tap + to add a payment.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .card()
            } else {
                VStack(spacing: 0) {
                    ForEach(s.categories) { total in
                        if total.id != s.categories.first?.id { Divider().padding(.leading, 64) }
                        Button { openCategory(total.category) } label: { CategoryRow(total: total) }
                            .foregroundStyle(.primary)
                    }
                }
                .card()
            }
        }
    }
}

private struct CategoryRow: View {
    let total: CategoryTotal

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(category: total.category)
            VStack(spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text(total.category.name).fontWeight(.medium).multilineTextAlignment(.leading)
                    Spacer()
                    Text(total.amount.euros).fontWeight(.semibold).monospacedDigit()
                }
                HStack(spacing: 12) {
                    GeometryReader { space in
                        Capsule().fill(Color(.systemFill))
                        Capsule().fill(Theme.accent).frame(width: max(4, space.size.width * total.fraction))
                    }
                    .frame(height: 8)
                    Text(total.percent == 0 && total.amount > 0 ? "<1%" : "\(total.percent)%")
                        .font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.secondary)
                        .frame(minWidth: 42, alignment: .trailing)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(total.category.name), \(total.amount.euros), \(total.percent) percent")
    }
}

/// Moves the start of one budget month.
struct DatesView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let month: BudgetMonth

    var body: some View {
        let calendar = store.data.calendar
        NavigationStack {
            Form {
                Section {
                    Stepper {
                        LabeledContent("Starts", value: calendar.start(of: month).short)
                    } onIncrement: { move(1) } onDecrement: { move(-1) }
                    LabeledContent("Ends", value: calendar.end(of: month).short)
                } footer: {
                    Text("Only \(month.name) changes. The month before then ends one day earlier or later. You can set the usual start day in Settings.")
                }
                if calendar.changed[month.key] != nil {
                    Button("Use the usual start day") { store.change { $0.calendar.changed[month.key] = nil } }
                }
            }
            .navigationTitle("\(month.name) dates")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
        }
        .presentationDetents([.medium])
    }

    private func move(_ days: Int) {
        store.change { $0.calendar.setStart($0.calendar.start(of: month).adding(days: days), of: month) }
    }
}
