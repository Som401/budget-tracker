import Combine
import Foundation

enum StoreError: LocalizedError {
    case unreadable(String), newer, notABackup

    var errorDescription: String? {
        switch self {
        case .unreadable(let why): "Your saved data can't be read right now, so nothing was changed. \(why)"
        case .newer: "This file comes from a newer version of the app. Update the app first."
        case .notABackup: "This file is not a backup from this app."
        }
    }
}

/// Keeps everything in one file on the phone.
@MainActor
final class Store: ObservableObject {
    @Published private(set) var data = AppData()
    @Published var problem: String?
    /// Goes up with each saved change, so a backup knows whether it is behind.
    @Published private(set) var changes = 0

    private let folder: URL
    private var loaded = false
    private var file: URL { folder.appendingPathComponent("budget.json") }

    init(folder: URL) {
        self.folder = folder
        do { try load() } catch { problem = error.localizedDescription }
    }

    /// Reads the file. Until this has worked nothing can be saved, so a file that is only
    /// locked for a moment is never overwritten with an empty one.
    func load() throws {
        guard !loaded else { return }
        guard FileManager.default.fileExists(atPath: file.path) else { loaded = true; return }
        let bytes: Data
        do { bytes = try Data(contentsOf: file) } catch { throw StoreError.unreadable(error.localizedDescription) }
        do { data = try Self.decode(bytes) } catch StoreError.newer { throw StoreError.newer } catch {
            // Damaged: keep it aside for repair, then start empty so a backup can be restored.
            let aside = folder.appendingPathComponent("budget-damaged-\(Int(Date().timeIntervalSince1970)).json")
            do { try FileManager.default.moveItem(at: file, to: aside) } catch { throw StoreError.unreadable(error.localizedDescription) }
            problem = "The data file was damaged. It was kept aside. Restore your latest backup in Settings."
        }
        loaded = true
    }

    /// Makes a change and saves it. If saving fails, the change is not kept and the error is passed on.
    @discardableResult
    func changeOrThrow<T>(_ work: (inout AppData) -> T) throws -> T {
        try load()
        var new = data
        let result = work(&new)
        if new != data {
            try write(new, to: file)
            data = new
            changes += 1
        }
        return result
    }

    /// The same for screens: an error is shown instead. Returns whether it was saved.
    @discardableResult
    func change(_ work: (inout AppData) -> Void) -> Bool {
        do { try changeOrThrow(work); return true } catch { problem = error.localizedDescription; return false }
    }

    // MARK: - Backup

    func backupBytes() throws -> Data {
        try load()
        return try Self.encode(data)
    }

    /// Replaces everything with the backup. What was there before is kept in a file next to it.
    func restore(_ bytes: Data) throws {
        let new = try Self.decode(bytes)
        try load()
        try write(data, to: folder.appendingPathComponent("budget-before-restore.json"))
        try write(new, to: file)
        data = new
        problem = nil
        changes += 1
    }

    static func decode(_ bytes: Data) throws -> AppData {
        struct Header: Decodable { var version: Int }
        let decoder = JSONDecoder()
        guard let header = try? decoder.decode(Header.self, from: bytes) else { throw StoreError.notABackup }
        guard header.version <= AppData.currentVersion else { throw StoreError.newer }
        do { return try decoder.decode(AppData.self, from: bytes) } catch { throw StoreError.notABackup }
    }

    static func encode(_ data: AppData) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(data)
    }

    private func write(_ data: AppData, to url: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        #if os(iOS)
        // Stays writable while the phone is locked, so notifications can be saved then.
        try Self.encode(data).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try Self.encode(data).write(to: url, options: .atomic)
        #endif
    }
}
