import AppIntents

/// The action that appears in Shortcuts. The automation passes it the notification.
struct SaveNotificationIntent: AppIntent {
    static let title: LocalizedStringResource = "Save Bank Notification"
    static let description = IntentDescription("Saves the text of a bank notification in Notif Test.")
    static let openAppWhenRun = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    // Optional, so an empty notification is recorded instead of stopping to ask for text.
    @Parameter(title: "Notification")
    var text: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Save \(\.$text) in Notif Test")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        try CaptureStore.shared.add(text ?? "")
        return .result()
    }
}
