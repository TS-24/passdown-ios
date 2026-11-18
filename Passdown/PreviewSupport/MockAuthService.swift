import Foundation

/// In-memory auth for previews and unit tests.
actor MockAuthService: AuthServiceProtocol {
    private(set) var sentCodes: [String] = []
    private var sendError: AuthError?
    private var verifyResult: Result<Profile?, AuthError>
    private var session: AuthSession?

    init(session: AuthSession? = nil, verifyResult: Result<Profile?, AuthError> = .success(nil), sendError: AuthError? = nil) {
        self.session = session
        self.verifyResult = verifyResult
        self.sendError = sendError
    }

    func setVerifyResult(_ result: Result<Profile?, AuthError>) {
        verifyResult = result
    }

    func sendEmailCode(to email: String) async throws {
        if let sendError { throw sendError }
        sentCodes.append(email)
    }

    func verifyEmailCode(email: String, code: String) async throws -> Profile? {
        try verifyResult.get()
    }

    func currentSession() async -> AuthSession? {
        session
    }

    func signOut() async throws {
        session = nil
    }
}
