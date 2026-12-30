import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    private enum Picking { case folder, restore }

    @EnvironmentObject private var store: Store
    @EnvironmentObject private var backup: Backup
    @Environment(\.dismiss) private var dismiss
    @State private var picking = Picking.folder
    @State private var showPicker = false
    @State private var toRestore: Data?
    @State private var message: String?
    @State private var rate = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button(backup.folderName == nil ? "Choose a backup folder" : "Change the backup folder") { pick(.folder) }
                    if let folder = backup.folderName {
                        LabeledContent("Folder", value: folder)
                        LabeledContent("Last backup", value: backup.lastBackup?.formatted(date: .abbreviated, time: .shortened) ?? "None yet")
                        Button("Back up now") { backup.run(store) }
                    }
                    if let problem = backup.problem {
                        Label("The last backup failed. \(problem)", systemImage: "exclamationmark.triangle").foregroundStyle(Theme.warning)
                    }
                    Button("Restore from a backup") { pick(.restore) }
                } header: {
                    Text("Backup")
                } footer: {
                    Text("Choose a folder in iCloud Drive, so the file survives if the app is deleted. The app then saves a copy each time you leave it after a change, and keeps the last 10 days. The file is not protected by a password.")
                }
                Section {
                    Picker("Months start on day", selection: Binding(get: { store.data.calendar.usualDay }, set: { day in store.change { $0.calendar.usualDay = day } })) {
                        ForEach(1...28, id: \.self) { Text("\($0)").tag($0) }
                    }
                } header: {
                    Text("Budget month")
                } footer: {
                    Text("From day 15 on, the month starts in the calendar month before: with 28, December starts on 28 November. To move a single month, tap its dates on the Month screen.")
                }
                Section {
                    HStack {
                        Text("Dinars for 1 €")
                        TextField("3.40", text: $rate)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .onChange(of: rate) { saveRate() }
                    }
                } footer: {
                    Text("Used for new payments you type in dinars.")
                }
                Section {
                    NavigationLink("Ignored notifications") { IgnoredView() }
                } footer: {
                    Text("Alerts, offers and repeats. Look here if a payment is missing.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .onAppear { rate = store.data.dinarsPerEuro }
            .fileImporter(isPresented: $showPicker, allowedContentTypes: picking == .folder ? [.folder] : [.json], onCompletion: picked)
            .confirmationDialog("Replace everything in the app with this backup?",
                                isPresented: Binding(get: { toRestore != nil }, set: { if !$0 { toRestore = nil } }), titleVisibility: .visible) {
                Button("Replace everything", role: .destructive) { restore() }
            }
            .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) { Button("OK") {} }
        }
    }

    private func pick(_ what: Picking) {
        picking = what
        showPicker = true
    }

    private func picked(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            if picking == .folder { return backup.choose(url, for: store) }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let bytes = try Data(contentsOf: url)
            _ = try Store.decode(bytes)
            // The file picker must be gone before the question can appear.
            DispatchQueue.main.async { toRestore = bytes }
        } catch { message = error.localizedDescription }
    }

    private func restore() {
        guard let bytes = toRestore else { return }
        do {
            try store.restore(bytes)
            rate = store.data.dinarsPerEuro
            message = "Restored \(store.data.transactions.count) payments."
        } catch { message = error.localizedDescription }
    }

    private func saveRate() {
        guard let value = Money.typed(rate), value > 0, rate != store.data.dinarsPerEuro else { return }
        store.change { $0.dinarsPerEuro = rate }
    }
}

private struct IgnoredView: View {
    @EnvironmentObject private var store: Store
    @State private var completing: SetAside?

    var body: some View {
        let items = store.data.setAside.filter { $0.reason != .unclear }
        List(items) { item in
            VStack(alignment: .leading, spacing: 4) {
                if !item.title.isEmpty { Text(item.title).fontWeight(.medium) }
                Text(item.text).font(.footnote).foregroundStyle(.secondary)
                Text((item.reason == .repeated ? "Repeat, " : "") + item.receivedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption).foregroundStyle(.secondary)
            }
            .swipeActions { Button("Add as payment") { completing = item }.tint(Theme.accent) }
        }
        .overlay { if items.isEmpty { ContentUnavailableView("Nothing ignored", systemImage: "bell.slash") } }
        .navigationTitle("Ignored notifications")
        .sheet(item: $completing) { PaymentForm(mode: .complete($0, store.data.draft(from: $0))) }
    }
}
