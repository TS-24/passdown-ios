import Foundation

struct AuthSession: Sendable, Equatable {
    let userID: UUID
    let email: String?
}

enum SignInResult: Sendable, Equatable {
    /// The account exists but its email isn't confirmed yet. A verification link is on its way.
    case needsEmailVerification
    /// Signed in with a confirmed email. Nil means profile setup comes next.
    case signedIn(Profile?)
}

enum AuthError: LocalizedError, Equatable {
    case wrongPassword, notVerifiedYet, tooManyAttempts, domainNotAllowed, network, unknown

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
        case .wrongPassword: String(localized: "That password doesn't match this email. Try again.")
        case .notVerifiedYet: String(localized: "We haven't seen you confirm yet. Tap the link in the email, then try again.")
        case .tooManyAttempts: String(localized: "Too many tries. Wait a few minutes and try again.")
        case .domainNotAllowed: String(localized: "Use your school email, the one ending in .edu. Joined with a student's invite? Check your email and password.")
        case .network: String(localized: "You're offline. Check your connection and try again.")
        case .unknown: String(localized: "Something went wrong. Please try again.")
        }
    }
}

protocol AuthServiceProtocol: Sendable {
    /// Signs in with a school email, or creates the account when the email is new. A new or
    /// unconfirmed account is sent a verification link.
    func signIn(email: String, password: String) async throws -> SignInResult
    func resendVerificationEmail() async throws
    /// Emails a reset link when the address has an account, and finishes the same way when it
    /// doesn't, so the sign-in screen never reveals which emails have accounts.
    func sendPasswordReset(email: String) async throws
    /// Whether the signed-in student has tapped the link yet.
    func checkEmailVerification() async throws -> SignInResult
    /// Nil until the email is confirmed, so an unconfirmed account starts over at Welcome.
    func currentSession() async -> AuthSession?
    func signOut() async throws
}
