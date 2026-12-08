import Foundation

struct AuthSession: Sendable, Equatable {
    let userID: UUID
    let email: String?
}

enum AuthError: LocalizedError, Equatable {
    case invalidCode, expiredCode, domainNotAllowed, network, unknown

    /// Normalizes any thrown error into one the sign-up screens know how to show.
    init(_ error: Error) {
        switch error {
        case let authError as AuthError: self = authError
        case is URLError: self = .network
        default: self = .unknown
        }
    }

    var errorDescription: String? {
        switch self {
        case .invalidCode: String(localized: "That code didn't match. Check the email and try again.")
        case .expiredCode: String(localized: "That code expired. Send a new one to keep going.")
        case .domainNotAllowed: String(localized: "Use your school email, the one ending in .edu. Passdown is open to verified students.")
        case .network: String(localized: "You're offline. Check your connection and try again.")
        case .unknown: String(localized: "Something went wrong. Please try again.")
        }
    }
}

protocol AuthServiceProtocol: Sendable {
    func sendEmailCode(to email: String) async throws
    /// Verifies the code and returns the user's profile, or nil when they still need to set one up.
    func verifyEmailCode(email: String, code: String) async throws -> Profile?
    func currentSession() async -> AuthSession?
    func signOut() async throws
}
