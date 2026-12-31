import SwiftUI
import UniformTypeIdentifiers

/// Chooses a statement file, shows what it would change, then saves it.
struct ImportView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var backup: Backup
    @Environment(\.dismiss) private var dismiss
    let onDone: (Day) -> Void

    @State private var statement: Statement?
    @State private var showPicker = false
    @State private var problem: String?
    @State private var undoing: ImportRecord?

    var body: some View {
        NavigationStack {
            Group {
                if let statement { check(statement) } else { start }
            }
            .navigationTitle(statement == nil ? "Import a statement" : "Check before saving")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .fileImporter(isPresented: $showPicker, allowedContentTypes: [.commaSeparatedText, .plainText, .tabSeparatedText], onCompletion: read)
            .alert("This file can't be imported", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button("OK") {}
            } message: { Text(problem ?? "") }
            .onAppear {
                #if DEBUG
                if Demo.screen == "import" { statement = try? StatementReader.read(csv: Demo.statement) }
                #endif
            }
        }
    }

    // MARK: - Start

    private var start: some View {
        List {
            Section {
                Button { showPicker = true } label: { Label("Choose a file", systemImage: "doc.badge.plus") }
            } footer: {
                Text("A CSV statement from Revolut or SG. It is read on this iPhone and never uploaded. You check everything before it is saved.")
            }
            if let imports = store.data.imports, !imports.isEmpty {
                Section {
                    ForEach(imports) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(item.account.name), \(item.first.short) to \(item.last.short)")
                                Text("\(item.added) added, \(item.matched) matched").font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Undo") { undoing = item }
                        }
                    }
                } header: { Text("Earlier imports") }
            }
        }
        .confirmationDialog("Remove the \(undoing?.added ?? 0) payments this import added?",
                            isPresented: Binding(get: { undoing != nil }, set: { if !$0 { undoing = nil } }), titleVisibility: .visible) {
            Button("Undo this import", role: .destructive) {
                if let id = undoing?.id { store.change { $0.undoImport(id) } }
            }
        } message: { Text("Payments you typed or captured stay.") }
    }

    private func read(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            statement = try StatementReader.read(csv: Data(contentsOf: url))
        } catch { problem = error.localizedDescription }
    }

    // MARK: - Check

    private func check(_ statement: Statement) -> some View {
        var copy = store.data
        let report = copy.add(statement, at: Date())
        let out = statement.lines.filter { $0.direction == .out }.reduce(0) { $0 + $1.amount }
        let `in` = statement.lines.filter { $0.direction == .in }.reduce(0) { $0 + $1.amount }
        return List {
            Section {
                Picker("Account", selection: Binding(get: { statement.account }, set: { self.statement?.account = $0 })) {
                    Text("Revolut").tag(Account.revolut)
                    Text("SG").tag(Account.sg)
                }
                if let first = statement.lines.map(\.day).min(), let last = statement.lines.map(\.day).max() {
                    LabeledContent("Dates", value: "\(first.short) to \(last.short)")
                }
                LabeledContent("Total out", value: out.euros)
                LabeledContent("Total in", value: `in`.euros)
            } footer: { Text("Compare both totals with your statement before you save.") }
            Section {
                LabeledContent("New", value: "\(report.added.count)")
                LabeledContent("Matched with payments you already had", value: "\(report.matched.count)")
                LabeledContent("Already imported", value: "\(report.alreadySaved)")
                LabeledContent("To review afterwards", value: "\(report.toReview)")
            }
            if !statement.leftOut.isEmpty {
                Section {
                    ForEach(Array(statement.leftOut.enumerated()), id: \.offset) { Text($0.element).font(.footnote) }
                } header: {
                    Label("\(statement.leftOut.count) left out", systemImage: "exclamationmark.triangle").foregroundStyle(Theme.warning)
                }
            }
            if !report.added.isEmpty {
                Section("New payments") {
                    ForEach(report.added.sorted(by: AppData.newestFirst)) { TransactionRow(transaction: $0) }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button { save(statement, report) } label: {
                Text(report.added.isEmpty && report.matched.isEmpty ? "Nothing new, close" : "Save \(report.added.count + report.matched.count) payments")
                    .fontWeight(.semibold)
                    .foregroundStyle(Theme.onAccent)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Theme.accent, in: .capsule)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 8)
        }
    }

    private func save(_ statement: Statement, _ report: ImportReport) {
        if report.added.isEmpty && report.matched.isEmpty { return dismiss() }
        guard store.change({ $0.add(statement, at: Date()) }) else { return }
        backup.runIfNeeded(store)
        if let last = statement.lines.map(\.day).max() { onDone(last) }
        dismiss()
    }
}
