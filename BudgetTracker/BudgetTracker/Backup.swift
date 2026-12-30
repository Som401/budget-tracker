import Combine
import Foundation

/// Writes backup files to a folder outside the app, so they survive if the app is deleted.
@MainActor
final class Backup: ObservableObject {
    static let shared = Backup()

    @Published private(set) var folderName: String?
    @Published private(set) var lastBackup: Date?
    @Published private(set) var problem: String?

    private let defaults = UserDefaults.standard
    private static let kept = 10

    private init() {
        folderName = defaults.string(forKey: "backupFolderName")
        lastBackup = defaults.object(forKey: "backupDate") as? Date
        problem = defaults.string(forKey: "backupProblem")
    }

    var isLate: Bool { lastBackup.map { Date().timeIntervalSince($0) > 7 * 86_400 } ?? true }

    func choose(_ folder: URL, for store: Store) {
        do {
            let access = folder.startAccessingSecurityScopedResource()
            defer { if access { folder.stopAccessingSecurityScopedResource() } }
            defaults.set(try folder.bookmarkData(), forKey: "backupFolder")
            defaults.set(folder.lastPathComponent, forKey: "backupFolderName")
            folderName = folder.lastPathComponent
        } catch {
            fail(error)
            return
        }
        run(store)
    }

    /// Called when the app closes. The mark survives a restart, so a change is never forgotten.
    func runIfNeeded(_ store: Store) {
        guard folderName != nil, let bytes = try? store.backupBytes() else { return }
        if defaults.string(forKey: "backupMark") != mark(bytes) || problem != nil { run(store) }
    }

    func run(_ store: Store) {
        do {
            guard let bookmark = defaults.data(forKey: "backupFolder") else { return }
            let bytes = try store.backupBytes()
            var stale = false
            let folder = try URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &stale)
            let access = folder.startAccessingSecurityScopedResource()
            defer { if access { folder.stopAccessingSecurityScopedResource() } }
            if stale { defaults.set(try folder.bookmarkData(), forKey: "backupFolder") }

            // One file a day: a second backup on the same day replaces the first.
            try bytes.write(to: folder.appendingPathComponent("budget-backup-\(Day.today).json"), options: .atomic)
            removeOld(in: folder)

            lastBackup = Date()
            problem = nil
            defaults.set(lastBackup, forKey: "backupDate")
            defaults.set(mark(bytes), forKey: "backupMark")
            defaults.removeObject(forKey: "backupProblem")
        } catch { fail(error) }
    }

    private func removeOld(in folder: URL) {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let ours = files.filter { file in
            let name = file.deletingPathExtension().lastPathComponent
            return file.pathExtension == "json" && name.hasPrefix("budget-backup-") && Day(String(name.dropFirst(14))) != nil
        }
        for old in ours.sorted(by: { $0.lastPathComponent > $1.lastPathComponent }).dropFirst(Self.kept) {
            try? FileManager.default.removeItem(at: old)
        }
    }

    private func mark(_ bytes: Data) -> String { Capture.fingerprint(String(decoding: bytes, as: UTF8.self)) }

    private func fail(_ error: Error) {
        problem = error.localizedDescription
        defaults.set(problem, forKey: "backupProblem")
    }
}
