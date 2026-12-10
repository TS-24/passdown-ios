import Foundation

/// In-memory auth for previews and unit tests.
actor MockAuthService: AuthServiceProtocol {
    private(set) var signInEmails: [String] = []
    private(set) var resendCount = 0
    private(set) var passwordResetEmails: [String] = []
    private let passwordResetError: AuthError?
    private var signInResult: Result<SignInResult, AuthError>
    private var checkResult: Result<SignInResult, AuthError>
    private var session: AuthSession?

    init(
        session: AuthSession? = nil,
        signInResult: Result<SignInResult, AuthError> = .success(.needsEmailVerification),
        checkResult: Result<SignInResult, AuthError> = .success(.signedIn(nil)),
        passwordResetError: AuthError? = nil
    ) {
        self.session = session
        self.signInResult = signInResult
        self.checkResult = checkResult
        self.passwordResetError = passwordResetError
    }

    func signIn(email: String, password: String) async throws -> SignInResult {
        signInEmails.append(email)
        return try signInResult.get()
    }

    func resendVerificationEmail() async throws {
        resendCount += 1
    }

    func sendPasswordReset(email: String) async throws {
        if let passwordResetError { throw passwordResetError }
        passwordResetEmails.append(email)
    }

    func checkEmailVerification() async throws -> SignInResult {
        try checkResult.get()
    }

    func currentSession() async -> AuthSession? {
        session
    }

    func signOut() async throws {
        session = nil
    }
}
