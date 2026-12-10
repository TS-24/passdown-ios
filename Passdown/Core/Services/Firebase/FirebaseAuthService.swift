import FirebaseAuth
import Foundation
import OSLog

/// Email and password sign-in, confirmed by the verification link Firebase emails for free.
// Auth is documented as thread-safe but not marked Sendable.
struct FirebaseAuthService: AuthServiceProtocol, @unchecked Sendable {
    let auth: Auth
    let campuses: FirebaseCampusService
    let profiles: FirebaseProfileService

    func signIn(email: String, password: String) async throws -> SignInResult {
        do {
            // Checked first so no Firebase account is ever created for a non-campus address.
            guard try await campuses.campusID(forEmail: email) != nil else { throw AuthError.domainNotAllowed }
            let user = try await createAccountOrSignIn(email: email, password: password)
            return try await result(for: user, sendingVerificationEmail: true)
        } catch {
            throw Self.mapped(error)
        }
    }

    func resendVerificationEmail() async throws {
        guard let user = auth.currentUser else { throw FirebaseServiceError.notSignedIn }
        do {
            try await user.sendEmailVerification()
        } catch {
            throw Self.mapped(error)
        }
    }

    func sendPasswordReset(email: String) async throws {
        do {
            try await auth.sendPasswordReset(withEmail: email)
        } catch let error as NSError where error.domain == AuthErrorDomain && error.code == AuthErrorCode.userNotFound.rawValue {
            // Reported as sent, the same as for a real account.
            Logger.auth.info("Password reset asked for an email with no account")
        } catch {
            throw Self.mapped(error)
        }
    }

    func checkEmailVerification() async throws -> SignInResult {
        guard let user = auth.currentUser else { throw FirebaseServiceError.notSignedIn }
        do {
            try await user.reload()
            return try await result(for: user, sendingVerificationEmail: false)
        } catch {
            throw Self.mapped(error)
        }
    }

    func currentSession() async -> AuthSession? {
        guard let user = auth.currentUser, user.isEmailVerified else { return nil }
        return AuthSession(userID: UUID(firebaseUID: user.uid), email: user.email)
    }

    func signOut() async throws {
        try auth.signOut()
    }

    /// Sign-up still reports an existing email even with email enumeration protection on.
    private func createAccountOrSignIn(email: String, password: String) async throws -> User {
        do {
            return try await auth.createUser(withEmail: email, password: password).user
        } catch let error as NSError where error.domain == AuthErrorDomain && error.code == AuthErrorCode.emailAlreadyInUse.rawValue {
            return try await auth.signIn(withEmail: email, password: password).user
        }
    }

    private func result(for user: User, sendingVerificationEmail: Bool) async throws -> SignInResult {
        guard user.isEmailVerified else {
            if sendingVerificationEmail { try await user.sendEmailVerification() }
            return .needsEmailVerification
        }
        // The security rules read email_verified from the ID token, which predates the confirmation.
        _ = try await user.getIDTokenResult(forcingRefresh: true)
        return .signedIn(try await profiles.profile(uid: user.uid))
    }

    private static func mapped(_ error: Error) -> Error {
        let nsError = error as NSError
        guard nsError.domain == AuthErrorDomain else { return error }
        switch AuthErrorCode(rawValue: nsError.code) {
        case .wrongPassword, .invalidCredential: return AuthError.wrongPassword
        case .tooManyRequests: return AuthError.tooManyAttempts
        case .networkError: return AuthError.network
        default:
            Logger.auth.error("Unhandled Firebase auth error \(nsError.code, privacy: .public)")
            return AuthError.unknown
        }
    }
}
