import SwiftUI

struct ContentView: View {
    @ObservedObject var store: CaptureStore
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            List {
                if let problem = store.problem {
                    Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                }
                if store.items.isEmpty {
                    ContentUnavailableView("Nothing captured yet", systemImage: "bell.badge",
                        description: Text("In Shortcuts, create a Notification automation for Revolut and add the action “Save Bank Notification”."))
                } else {
                    Section("Captured") {
                        ForEach(store.items) { CaptureRow(item: $0) }
                            .onDelete { store.delete(at: $0) }
                    }
                }
            }
            .navigationTitle("Notif Test")
            .toolbar {
                Menu {
                    Button("Add 2 samples", systemImage: "plus") { store.addSamples() }
                    Button("Delete everything", systemImage: "trash", role: .destructive) { confirmDelete = true }
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
            }
            .confirmationDialog("Delete all captured notifications?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete everything", role: .destructive) { store.deleteAll() }
            }
        }
    }
}

struct CaptureRow: View {
    let item: CapturedNotification

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.title.isEmpty ? "No title" : item.title).font(.headline)
                Spacer()
                Text(amountText).font(.headline.monospacedDigit()).foregroundStyle(color)
            }
            Label(directionText, systemImage: icon).font(.subheadline).foregroundStyle(color)
            Text(item.text).font(.footnote).foregroundStyle(.secondary).textSelection(.enabled)
            Text(item.receivedAt.formatted(date: .abbreviated, time: .standard) + (item.isSample ? " · Sample" : ""))
                .font(.caption2).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private var amountText: String {
        guard let amount = item.amount, let currency = item.currency else { return "No amount" }
        let sign = item.direction == .moneyIn ? "+" : item.direction == .moneyOut ? "−" : ""
        return sign + amount.formatted(.currency(code: currency))
    }

    private var directionText: String {
        switch item.direction {
        case .moneyIn: "Money in"
        case .moneyOut: "Money out"
        case .notCounted: "No money moved"
        case .unknown: "Not understood yet"
        }
    }

    private var icon: String {
        switch item.direction {
        case .moneyIn: "arrow.down.circle.fill"
        case .moneyOut: "arrow.up.circle.fill"
        case .notCounted: "minus.circle"
        case .unknown: "questionmark.circle"
        }
    }

    private var color: Color {
        switch item.direction {
        case .moneyIn: .green
        case .moneyOut: .primary
        case .notCounted: .secondary
        case .unknown: .orange
        }
    }
}
