import AppIntents

/// The action that appears in Shortcuts. The automation passes it the notification.
struct AddNotificationIntent: AppIntent {
    static let title: LocalizedStringResource = "Add Revolut Notification"
    static let description = IntentDescription("Reads a Revolut notification and adds the payment to Budget.")
    static let openAppWhenRun = false
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    // All optional, so an empty notification is kept for review instead of stopping to ask for text.
    @Parameter(title: "choose title")
    var notificationTitle: String?

    @Parameter(title: "choose message")
    var message: String?

    @Parameter(title: "whole notification")
    var whole: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Add to Budget: \(\.$whole)") {
            \.$notificationTitle
            \.$message
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let received = ReceivedText(title: notificationTitle, message: message, whole: whole)
        try Store.shared.changeOrThrow { Capture.add(received, at: Date(), day: .today, to: &$0) }
        return .result()
    }
}
