import Foundation

/// Records requests instead of showing the system prompt, for previews and unit tests.
actor MockNotificationService: NotificationServiceProtocol {
    private(set) var requestCount = 0
    private let status: NotificationAuthorization

    init(status: NotificationAuthorization = .notDetermined) {
        self.status = status
    }

    func authorization() async -> NotificationAuthorization {
        status
    }

    func requestAuthorizationIfNeeded() async {
        requestCount += 1
    }
}
