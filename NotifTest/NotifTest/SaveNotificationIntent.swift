import AppIntents

/// The action that appears in Shortcuts. The automation passes it the notification.
struct SaveNotificationIntent: AppIntent {
    static let title: LocalizedStringResource = "Save Bank Notification"
    static let description = IntentDescription("Saves the title and message of a bank notification in Notif Test.")
    static let openAppWhenRun = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    // All optional, so an empty notification is recorded instead of stopping to ask for text.
    // The names say what to do, because Shortcuts shows them in an empty field.
    @Parameter(title: "choose title")
    var notificationTitle: String?

    @Parameter(title: "choose message")
    var message: String?

    // The first version of the action had only this field. Kept so shortcuts that use it still work.
    @Parameter(title: "Whole notification (optional)")
    var text: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Save title \(\.$notificationTitle) and message \(\.$message)") {
            \.$text
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        try CaptureStore.shared.add(ReceivedText(title: notificationTitle, message: message, whole: text))
        return .result()
    }
}
