import Foundation

/// What the shortcut passed to the action.
struct ReceivedText {
    var title: String?
    var message: String?
    var whole: String?

    /// The title and message when either has text, otherwise the whole notification.
    var combined: String {
        let parts = [title, message].compactMap(Self.clean)
        return parts.isEmpty ? Self.clean(whole) ?? "" : parts.joined(separator: "\n")
    }

    /// Shown when nothing arrived, to tell an empty field from an empty notification.
    var emptyReport: String {
        "No text arrived. Title: \(Self.state(title)). Message: \(Self.state(message)). Whole notification: \(Self.state(whole)). This is normal if you pressed play in Shortcuts."
    }

    private static func clean(_ s: String?) -> String? {
        guard let s = s?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        return s
    }

    private static func state(_ s: String?) -> String { s == nil ? "nothing passed" : "passed but empty" }
}
