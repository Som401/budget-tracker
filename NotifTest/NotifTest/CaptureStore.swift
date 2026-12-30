import Combine
import Foundation

struct CapturedNotification: Identifiable, Codable {
    var id = UUID()
    var receivedAt = Date()
    var title: String
    var amount: Decimal?
    var currency: String?
    var direction: MoneyDirection
    var text: String
    var isSample = false
}

/// Keeps the captures in one file inside the app. Nothing leaves the phone.
@MainActor
final class CaptureStore: ObservableObject {
    static let shared = CaptureStore()

    @Published private(set) var items: [CapturedNotification] = []
    @Published private(set) var problem: String?

    private var fileURL: URL { URL.documentsDirectory.appending(path: "captures.json") }

    private init() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return }
        do {
            items = try JSONDecoder().decode([CapturedNotification].self, from: Data(contentsOf: fileURL))
        } catch {
            // Keep the unreadable file instead of overwriting it with the next capture.
            let aside = URL.documentsDirectory.appending(path: "captures-unreadable-\(UUID().uuidString).json")
            try? FileManager.default.moveItem(at: fileURL, to: aside)
            problem = "Saved captures could not be read: \(error.localizedDescription)"
        }
    }

    func add(_ received: ReceivedText, isSample: Bool = false) throws {
        let parsed = NotificationParser.parse(received.combined)
        let text = parsed.safeText.isEmpty ? received.emptyReport : parsed.safeText
        try save([CapturedNotification(title: parsed.title, amount: parsed.amount, currency: parsed.currency,
                                       direction: parsed.direction, text: text, isSample: isSample)] + items)
    }

    func delete(at offsets: IndexSet) {
        let removed = Set(offsets.map { items[$0].id })
        attempt { try save(items.filter { !removed.contains($0.id) }) }
    }

    func deleteAll() {
        attempt {
            try save([])
            let folder = URL.documentsDirectory
            for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
            where file.lastPathComponent.hasPrefix("captures-unreadable-") {
                try FileManager.default.removeItem(at: file)
            }
        }
    }

    func addSamples() {
        attempt {
            try add(ReceivedText(title: "Google", message: "⚒️ Vous avez payé 2,35 € (2,49 $US) à Google\nSolde EUR : 100,00 €"), isSample: true)
            try add(ReceivedText(title: "Alex", message: "Alex vous a envoyé 1,00 €"), isSample: true)
        }
    }

    private func attempt(_ work: () throws -> Void) {
        do { try work(); problem = nil } catch { problem = error.localizedDescription }
    }

    private func save(_ new: [CapturedNotification]) throws {
        // Must stay writable while the phone is locked, once it has been unlocked after a restart.
        try JSONEncoder().encode(new).write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        items = new
    }
}
