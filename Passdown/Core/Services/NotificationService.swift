import Foundation
import OSLog
import UserNotifications

protocol NotificationServiceProtocol: Sendable {
    /// Asks once, after the first offer sent or listing published, never at launch.
    func requestAuthorizationIfNeeded() async
    func authorization() async -> NotificationAuthorization
}

struct NotificationService: NotificationServiceProtocol {
    /// UI tests can't answer the system prompt, so they skip it.
    static let disablePromptArgument = "-disableNotificationPrompt"

    func requestAuthorizationIfNeeded() async {
        let arguments = ProcessInfo.processInfo.arguments
        guard !arguments.contains(Self.disablePromptArgument), !arguments.contains(where: { $0.hasPrefix("-uiTest") }) else { return }
        let center = UNUserNotificationCenter.current()
        guard await center.notificationSettings().authorizationStatus == .notDetermined else { return }
        do {
            _ = try await center.requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            Logger.app.error("Asking for notification permission failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func authorization() async -> NotificationAuthorization {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: .notDetermined
        case .denied: .denied
        case .authorized, .provisional, .ephemeral: .allowed
        @unknown default: .notDetermined
        }
    }
}
